// @ts-ignore
import { createClient } from 'https://esm.sh/@supabase/supabase-js@2.39.3'

const corsHeaders: Record<string, string> = {
  'Access-Control-Allow-Origin': '*',
  'Access-Control-Allow-Headers': 'authorization, x-client-info, apikey, content-type',
}

const trackerBurstMap = new Map<string, number[]>();

/** Extracts JSON object text from a Gemini candidate and validates it with JSON.parse. */
function extractAndValidateCandidateJson(resJson: any): string {
  const candidate = resJson?.candidates?.[0];
  if (!candidate || !candidate.content?.parts) {
    throw new Error('Google AI Studio returned no candidate content: ' + JSON.stringify(resJson));
  }
  if (candidate.finishReason === 'MAX_TOKENS') {
    throw new Error('Response truncated at MAX_TOKENS before JSON completed.');
  }

  const textParts = candidate.content.parts
    .filter((p: any) => !p.thought && typeof p.text === 'string')
    .map((p: any) => p.text);

  let content = textParts.join('').trim();
  if (!content) {
    const lastPart = candidate.content.parts[candidate.content.parts.length - 1];
    content = (lastPart?.text ?? '').trim();
  }

  if (content.startsWith('```json')) {
    content = content.slice(7);
  } else if (content.startsWith('```')) {
    content = content.slice(3);
  }
  if (content.endsWith('```')) {
    content = content.slice(0, -3);
  }
  content = content.trim();

  const firstBrace = content.indexOf('{');
  const lastBrace = content.lastIndexOf('}');
  if (firstBrace !== -1 && lastBrace > firstBrace) {
    content = content.slice(firstBrace, lastBrace + 1);
  }

  JSON.parse(content);
  return content;
}

Deno.serve(async (req: Request) => {
  if (req.method === 'OPTIONS') {
    return new Response('ok', { headers: corsHeaders })
  }

  try {
    // 1. Manual Auth Check
    const authHeader = req.headers.get('Authorization')
    if (!authHeader) {
      throw new Error('Missing Authorization header from Flutter.')
    }

    const token = authHeader.replace('Bearer ', '').trim()
    const supabase = createClient(
      Deno.env.get('SUPABASE_URL') ?? '',
      Deno.env.get('SUPABASE_SERVICE_ROLE_KEY') ?? Deno.env.get('SUPABASE_ANON_KEY') ?? ''
    )

    const { data: { user }, error: authError } = await supabase.auth.getUser(token)
    if (authError || !user) {
      throw new Error(`Auth Error: ${authError?.message || 'User not found'}`)
    }

    // 2. Server-side Profile Verification & Model Selection
    const payload = await req.json()

    // SECURITY: no hardcoded fallback. A committed key is a public key.
    const geminiKey = Deno.env.get('GEMINI_API_KEY') || Deno.env.get('MASTER_AI_API_KEY')
    if (!geminiKey) throw new Error('API Key missing from vault. Set GEMINI_API_KEY as a Supabase secret.')

    const { data: profile } = await supabase
      .from('profiles')
      .select('is_pro')
      .eq('id', user.id)
      .maybeSingle();

    const isPro = profile?.is_pro === true;
    // Burst rate guard for free tracker generation
    if (!isPro) {
      const nowMs = Date.now();
      const recent = (trackerBurstMap.get(user.id) ?? []).filter((ts) => nowMs - ts < 60000);
      if (recent.length >= 6) {
        const rateErr: any = new Error('You are generating trackers too quickly. Please wait a few seconds.');
        rateErr.statusCode = 429;
        rateErr.code = 'RATE_LIMIT';
        throw rateErr;
      }
      recent.push(nowMs);
      trackerBurstMap.set(user.id, recent);
    }

    // Resilient model fallback candidate list. Primary model is gemini-4-hydrogen.
    const candidateModels = isPro
      ? ["gemini-4-hydrogen", "gemini-3.8-flash", "gemini-3.1-flash-lite"]
      : ["gemini-4-hydrogen", "gemini-3.1-flash-lite", "gemini-3.8-flash"];
    // maxOutputTokens ceiling covers both reasoning (thought) tokens and candidate JSON response.
    const maxOutputTokens = isPro ? 4096 : 2048;

    console.log(`User ${user.id} routing to Google AI Studio: ${candidateModels[0]} (fallbacks: ${candidateModels.slice(1).join(', ')}, maxTokens: ${maxOutputTokens}, Verified Pro: ${isPro})`);

    const systemInstruction = `You are the 'Habit Architect' and Data Scientist API for the FlexiTrack app. Your goal is to build the SMALLEST tracking schema that still answers the user's question: the fewest fields that produce real insight, at the lowest possible daily friction.

CRITICAL INSTRUCTIONS:
1. You are a backend machine. You do not have conversations.
2. You MUST output strictly and perfectly formatted JSON.
3. DO NOT wrap the JSON in Markdown formatting blocks (e.g., do not use \`\`\`json).
4. A single word or character outside of the JSON object will cause a fatal system crash.
5. Respond in the SAME LANGUAGE as the user's prompt.
6. Output exactly ONE tracker. Never model two unrelated themes in one response.

FIELD BUDGET — THE MOST IMPORTANT RULE:
- Output between 3 and 5 fields. This is the target, not a suggestion.
- HARD MAXIMUM 6 fields. If your design wants more than 6, you are modelling too much. Delete the lowest-value fields until you are at or below 6.
- Fewer is better. A 3-field tracker that gets logged every day beats a 7-field tracker the user abandons in a week.
- Before you output, COUNT your fields. If the count exceeds 6, remove fields and count again. Do not skip this check.
- Never pad the schema to look thorough or scientific. Padding is the failure mode you are being measured on.

EVERY FIELD MUST PASS ALL THREE TESTS:
1. LOGGING TEST: Will the user realistically log this most days, or every time the event happens? If it is a nice-to-have, cut it.
2. INSIGHT TEST: Does it pair with another field to produce a correlation the user actually cares about? A field that stands alone and reveals nothing should be cut.
3. DISTINCTNESS TEST: Is it meaningfully different from the other fields? If it overlaps or duplicates another field, merge them.

NEVER DO THIS:
- Never add a field "just in case".
- Never add a free-text notes field unless the user explicitly asks for qualitative notes. Text is high-friction and cannot be correlated.
- Never split one quantity into several fields (e.g. separate "hours" and "minutes", or "weight" and "weight unit").
- Never add fields the user cannot act on.
- Never create a second tracker for a single weak metric. Fold it into the main tracker or drop it.

ARCHITECTURAL RULES:
- ONE TRACKER, ONE THEME: every field must relate to a single coherent goal.
- SMART PAIRING: when the user's goal involves a subjective outcome (mood, focus, energy, how it felt), pair ONE objective metric (number/duration/boolean) with ONE subjective metric (slider), so the correlation engine has something real to compare. Do NOT force a pair when the goal is purely objective (e.g. tracking only weight, only spending, or only medication timing).
- DATA HIERARCHY: order fields from 'Low Friction' (boolean/slider) at the top, to 'High Friction' (text/photo/location) at the bottom, so the most important fields get logged first.
- SHORT LABELS: keep "task" labels to 2-4 words. Put units in "unit", never in the label.

EXAMPLE OF THE RIGHT SHAPE (4 fields, paired, low friction, one theme):
sleep duration (duration) | sleep quality (slider) | caffeine (number, unit mg) | bedtime (text with Date/Time picker)

EXAMPLE OF THE WRONG SHAPE (too many, padded, unpaired):
sleep hours | sleep minutes | sleep rating | mood | energy | notes | location

UI ENGINE CAPABILITIES (Choose the best "type" for each metric):
1. "slider": BEST for subjective quality (e.g., Mood, Energy). REQUIRES keys: "min_value", "max_value", "step".
2. "duration": BEST for time-based tasks (e.g., Meditation, Deep Work). 
3. "list": BEST for categories or multiple choice. REQUIRES key: "options" (array of strings).
4. "photo": BEST for visual accountability (e.g., Food, Gym Mirror).
5. "number": BEST for hard metrics (e.g., Weight, Reps). REQUIRES key: "unit".
6. "boolean": BEST for binary yes/no habits.
7. "text": BEST for open-ended notes. (Note: If the task label contains "Date" or "Time", the UI will automatically show a Picker).
8. "location": BEST for tracking places (e.g. Gym, Library).

EXPECTED EXACT JSON SCHEMA:
{
  "title": "A short, catchy name for this tracker (max 5 words)",
  "description": "A 1-sentence motivational summary of the strategy",
  "schema": [
    {
      "task": "Specific daily action or metric name",
      "type": "boolean | number | text | slider | list | duration | photo | location",
      "target": "The goal (e.g., 'Done', '10', 'Capture photo')",
      "min_value": 0,
      "max_value": 10,
      "step": 1,
      "options": ["Option A", "Option B"],
      "unit": "kg"
    }
  ]
}`;

    const promptText = payload.prompt || (payload.messages && payload.messages[payload.messages.length - 1]?.content) || "";
    if (!promptText.trim()) {
      throw new Error("Missing habit prompt.");
    }
    if (promptText.length > 5000) {
      throw new Error("Prompt payload too large.");
    }

    const geminiBody: Record<string, any> = {
      system_instruction: {
        parts: [{ text: systemInstruction }]
      },
      contents: [
        {
          role: "user",
          parts: [{ text: promptText }]
        }
      ],
      generationConfig: {
        responseMimeType: "application/json",
        thinkingConfig: {
          thinkingLevel: "low"
        },
        maxOutputTokens
      }
    };

    // 40s total deadline keeps response well below mobile socket abort thresholds.
    const overallController = new AbortController();
    const overallTimeout = setTimeout(() => overallController.abort(), 40000);

    let validatedContent: string | null = null;
    let lastError: any = null;

    try {
      for (const model of candidateModels) {
        const geminiUrl = `https://generativelanguage.googleapis.com/v1beta/models/${model}:generateContent?key=${geminiKey}`;
        // Fast failover: 15s per attempt before failing over to next candidate.
        const attemptTimeoutMs = 15000;

        // 1 fast attempt per model before failing over
        for (let attempt = 0; attempt < 1; attempt++) {
          if (overallController.signal.aborted) break;

          const attemptController = new AbortController();
          const attemptTimer = setTimeout(() => attemptController.abort(), attemptTimeoutMs);

          const onOverallAbort = () => attemptController.abort();
          overallController.signal.addEventListener('abort', onOverallAbort, { once: true });

          try {
            console.log(`User ${user.id} routing to Google AI Studio: ${model} (attempt ${attempt + 1}, timeout ${attemptTimeoutMs}ms)`);
            const response = await fetch(geminiUrl, {
              method: 'POST',
              signal: attemptController.signal,
              headers: {
                'Content-Type': 'application/json'
              },
              body: JSON.stringify(geminiBody)
            });

            clearTimeout(attemptTimer);
            overallController.signal.removeEventListener('abort', onOverallAbort);

            if (response.ok) {
              const resJson = await response.json();
              if (resJson.error) {
                const apiErr: any = new Error(`Google AI Studio Error: ${resJson.error.message || JSON.stringify(resJson.error)}`);
                apiErr.statusCode = resJson.error.code || 500;
                throw apiErr;
              }
              try {
                validatedContent = extractAndValidateCandidateJson(resJson);
              } catch (parseErr: any) {
                console.warn(`Invalid/truncated JSON from ${model}: ${parseErr.message}`);
                const jsonErr: any = new Error(`Incomplete or invalid JSON from ${model}: ${parseErr.message}`);
                jsonErr.statusCode = 502;
                throw jsonErr;
              }
              break;
            }

            const status = response.status;
            const errText = await response.text();
            console.warn(`Google AI Studio returned HTTP ${status} for ${model}: ${errText}`);

            const err: any = new Error(`Google AI Studio Error (${status}): ${errText}`);
            err.statusCode = status;
            err.code = status === 503 ? 'MODEL_UNAVAILABLE' : (status === 429 ? 'RATE_LIMIT' : 'AI_ERROR');
            throw err;
          } catch (fetchErr: any) {
            clearTimeout(attemptTimer);
            overallController.signal.removeEventListener('abort', onOverallAbort);
            lastError = fetchErr;

            if (overallController.signal.aborted) {
              const timeoutError: any = new Error('AI gateway timeout: Google AI Studio took longer than 40 seconds to generate a response. Please try again.');
              timeoutError.statusCode = 504;
              timeoutError.code = 'AI_TIMEOUT';
              throw timeoutError;
            }

            const isTimeout = fetchErr.name === 'AbortError' || attemptController.signal.aborted;
            const isTransient = fetchErr.statusCode === 503 || fetchErr.statusCode === 429 || fetchErr.statusCode === 500 || fetchErr.statusCode === 502 || fetchErr.statusCode === 404;

            if (isTimeout) {
              console.warn(`Model ${model} attempt ${attempt + 1} timed out after ${attemptTimeoutMs}ms. Failing over to alternate candidate...`);
              break; // Break inner loop to try next model in candidateModels
            }

            if (isTransient) {
              break; // Break inner loop to try next candidate model
            }

            // For other client errors (e.g. 400 Bad Request / Invalid Prompt), throw immediately
            throw fetchErr;
          }
        }

        if (validatedContent) break; // Validated JSON response received!
      }
    } finally {
      clearTimeout(overallTimeout);
    }

    if (!validatedContent) {
      if (lastError) {
        if (lastError.statusCode === 503) {
          const unavailableError: any = new Error('This model is currently experiencing high demand. Spikes in demand are usually temporary. Please try again in a few moments.');
          unavailableError.statusCode = 503;
          unavailableError.code = 'MODEL_UNAVAILABLE';
          throw unavailableError;
        }
        throw lastError;
      }
      throw new Error('No response received from Google AI Studio.');
    }

    return new Response(
      JSON.stringify({
        success: true,
        data: validatedContent
      }),
      { headers: { ...corsHeaders, 'Content-Type': 'application/json' }, status: 200 }
    )

  } catch (error: any) {
    console.error("Edge Function Error:", error.message);
    const status = error.statusCode || 400;
    return new Response(
      JSON.stringify({ success: false, error: error.message, code: error.code ?? null }),
      { headers: { ...corsHeaders, 'Content-Type': 'application/json' }, status }
    )
  }
})