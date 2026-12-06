import { createClient } from 'https://esm.sh/@supabase/supabase-js@2.39.3'

const corsHeaders: Record<string, string> = {
  'Access-Control-Allow-Origin': '*',
  'Access-Control-Allow-Headers': 'authorization, x-client-info, apikey, content-type',
}

interface MessageAttachment {
  mime_type: string;
  data: string; // base64 string
}

interface MessageItem {
  role: string;
  content: string;
  attachments?: MessageAttachment[];
}

interface RequestBody {
  prompt?: string;
  systemInstruction?: string;
  messages?: MessageItem[];
  is_pro?: boolean;
  ad_bonus_messages?: number;
  ad_verified?: boolean;
  task_type?: string;
}

/** Extracts JSON object text from a Gemini candidate and validates it with JSON.parse. */
function extractAndValidateCandidateJson(resJson: any): string {
  const candidate = resJson?.candidates?.[0];
  if (!candidate || !candidate.content?.parts) {
    throw new Error('Google AI Studio returned no candidate content: ' + JSON.stringify(resJson));
  }
  if (candidate.finishReason === 'MAX_TOKENS') {
    throw new Error('Response truncated at MAX_TOKENS before JSON completed.');
  }

  // Join ALL non-thought text parts to ensure multi-part chunked JSON responses are complete
  const textParts = candidate.content.parts
    .filter((p: any) => !p.thought && typeof p.text === 'string')
    .map((p: any) => p.text);

  let content = textParts.join('').trim();
  if (!content) {
    const lastPart = candidate.content.parts[candidate.content.parts.length - 1];
    content = (lastPart?.text ?? '').trim();
  }

  // Strip markdown code fences if wrapped in ```json ... ```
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

  // Validate parseability before returning HTTP 200 to the client
  JSON.parse(content);
  return content;
}

Deno.serve(async (req: Request) => {
  if (req.method === 'OPTIONS') {
    return new Response('ok', { headers: corsHeaders })
  }

  try {
    // 1. Manual Auth Check (Bypass Gateway JWT check)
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

    // 2. Server-side Profile & Quota Verification
    const payload = await req.json() as RequestBody
    
    // SECURITY: no hardcoded fallback. A committed key is a public key.
    const geminiKey = Deno.env.get('GEMINI_API_KEY') || Deno.env.get('MASTER_AI_API_KEY')
    if (!geminiKey) throw new Error('API Key missing from vault. Set GEMINI_API_KEY as a Supabase secret.')

    // Validate prompt size to prevent payload flood
    if (payload.prompt && payload.prompt.length > 20000) {
      throw new Error('Prompt payload too large.');
    }

    // Query profile with authenticated user context
    const { data: profile } = await supabase
      .from('profiles')
      .select('is_pro, free_analyses_used')
      .eq('id', user.id)
      .maybeSingle();

    // SECURITY: trust ONLY the server-side profile. Honouring payload.is_pro let any
    // client claim Pro and thereby bypass the free-tier quota below entirely.
    const isPro = profile?.is_pro === true;

    // Quota guard: Apply monthly 5-report limit only to standalone free reports not unlocked by rewarded ad or notification routines
    const isChatMessage = Array.isArray(payload.messages) && payload.messages.length > 0;
    const isRoutineTask = payload.task_type === 'notification_routine';
    const isAdVerified = payload.ad_verified === true;
    if (!isPro && !isChatMessage && !isRoutineTask && !isAdVerified) {
      const freeUsed = profile?.free_analyses_used ?? 0;
      if (freeUsed >= 5) {
        const e: any = new Error('Monthly free AI report limit reached (5/5). Upgrade to Pro for unlimited insights.');
        e.code = 'MONTHLY_REPORT_LIMIT';
        throw e;
      }
      // Increment usage count
      await supabase
        .from('profiles')
        .update({ free_analyses_used: freeUsed + 1 })
        .eq('id', user.id);
    }

    // ==================== LAYERS 1-3: AUTHORITATIVE CHAT QUOTA ====================
    // Enforced here with the service role, so it CANNOT be reset by clearing app
    // data, reinstalling, or calling this endpoint directly. The client-side
    // AiQuotaService remains a display/feedback layer only.
    if (!isPro && isChatMessage) {
      const FREE_BURST_PER_MIN = 6;
      const FREE_DAILY_LIMIT = 12;
      const FREE_MONTHLY_LIMIT = 60;
      const adBonus = Math.min(Math.max(Math.floor(Number(payload.ad_bonus_messages) || 0), 0), 300);

      const now = new Date();
      const dayKey = now.toISOString().slice(0, 10);
      const monthKey = now.toISOString().slice(0, 7);

      const { data: usage } = await supabase
        .from('ai_chat_usage')
        .select('day, msgs_today, month, msgs_month, window_start, window_count')
        .eq('user_id', user.id)
        .maybeSingle();

      const msgsToday = usage?.day === dayKey ? (usage?.msgs_today ?? 0) : 0;
      const msgsMonth = usage?.month === monthKey ? (usage?.msgs_month ?? 0) : 0;

      const winStartMs = usage?.window_start ? new Date(usage.window_start).getTime() : 0;
      const inWindow = winStartMs > 0 && (now.getTime() - winStartMs) < 60000;
      const winCount = inWindow ? (usage?.window_count ?? 0) : 0;
      const winStart = inWindow ? usage!.window_start : now.toISOString();

      if (winCount >= FREE_BURST_PER_MIN) {
        const e: any = new Error('You are sending messages too quickly. Please wait a few seconds.');
        e.code = 'RATE_LIMIT';
        throw e;
      }
      if (msgsToday >= FREE_DAILY_LIMIT + adBonus) {
        const e: any = new Error('You have used all 12 free messages today. Watch a video for 10 more, or upgrade to Pro for unlimited chat.');
        e.code = 'DAILY_LIMIT';
        throw e;
      }
      if (msgsMonth >= FREE_MONTHLY_LIMIT + adBonus) {
        const e: any = new Error('You have used all 60 free messages this month. Upgrade to Pro for unlimited chat.');
        e.code = 'MONTHLY_LIMIT';
        throw e;
      }

      await supabase.from('ai_chat_usage').upsert({
        user_id: user.id,
        day: dayKey,
        msgs_today: msgsToday + 1,
        month: monthKey,
        msgs_month: msgsMonth + 1,
        window_start: winStart,
        window_count: winCount + 1,
        updated_at: now.toISOString(),
      }, { onConflict: 'user_id' });
    }

    // Resilient model fallback candidate list. Primary model is gemini-4-hydrogen;
    // fallback models fulfill the request seamlessly if primary hits high demand or times out.
    const candidateModels = isPro
      ? ["gemini-4-hydrogen", "gemini-3.8-flash", "gemini-3.1-flash-lite"]
      : ["gemini-4-hydrogen", "gemini-3.1-flash-lite", "gemini-3.8-flash"];
    // maxOutputTokens ceiling covers both reasoning (thought) tokens and candidate JSON response.
    const maxOutputTokens = isPro ? 8192 : 4096;
    console.log(`User ${user.id} routing to Google AI Studio: ${candidateModels[0]} (fallbacks: ${candidateModels.slice(1).join(', ')}, maxTokens: ${maxOutputTokens}, Verified Pro: ${isPro})`);

    // 3. Prepare Gemini conversation contents and system instruction
    let systemText = payload.systemInstruction || '';
    const rawMessages = payload.messages || [];
    const nonSystemMessages: Array<MessageItem> = [];

    for (const m of rawMessages) {
      if (m.role === 'system') {
        systemText = systemText ? `${systemText}\n\n${m.content}` : m.content;
      } else {
        nonSystemMessages.push(m);
      }
    }

    const contents: Array<{ role: 'user' | 'model'; parts: Array<Record<string, any>> }> = [];

    for (const m of nonSystemMessages) {
      const role = (m.role === 'assistant' || m.role === 'model') ? 'model' : 'user';
      const text = (m.content || '').trim();
      const messageParts: Array<Record<string, any>> = [];

      if (text) {
        messageParts.push({ text });
      }

      // Pro-only multimodal vision attachments
      if (Array.isArray(m.attachments) && m.attachments.length > 0) {
        if (!isPro) {
          console.warn(`User ${user.id} attempted to pass ${m.attachments.length} attachment(s) without active Pro tier.`);
        } else {
          for (const att of m.attachments) {
            if (att && att.data) {
              const rawMime = att.mime_type || (att as any).mimeType || 'image/jpeg';
              const cleanData = typeof att.data === 'string'
                ? att.data.replace(/^data:[^;]+;base64,/, '').trim()
                : '';
              if (cleanData) {
                console.log(`User ${user.id} attached inline image (${rawMime}, ${cleanData.length} chars base64)`);
                messageParts.push({
                  inlineData: {
                    mimeType: rawMime,
                    data: cleanData
                  }
                });
              }
            }
          }
        }
      }

      if (messageParts.length === 0) continue;

      if (contents.length > 0 && contents[contents.length - 1].role === role) {
        contents[contents.length - 1].parts.push(...messageParts);
      } else {
        contents.push({ role, parts: messageParts });
      }
    }

    // If no conversational contents yet, use prompt
    if (contents.length === 0 && payload.prompt) {
      contents.push({ role: 'user', parts: [{ text: payload.prompt }] });
    }

    // Gemini requires the first message to be from 'user'
    if (contents.length > 0 && contents[0].role === 'model') {
      contents.unshift({ role: 'user', parts: [{ text: 'Hello' }] });
    }

    if (contents.length === 0) {
      throw new Error('No prompt or messages provided.');
    }

    // 4. Native Google AI Studio Call with Thinking Config: "low", Retries & Fallback
    const geminiBody: Record<string, any> = {
      contents,
      generationConfig: {
        responseMimeType: "application/json",
        thinkingConfig: {
          thinkingLevel: "low"
        },
        maxOutputTokens
      }
    };

    if (systemText.trim()) {
      geminiBody.system_instruction = {
        parts: [{ text: systemText.trim() }]
      };
    }

    // 42s total deadline keeps response well below mobile OS/NAT socket abort thresholds.
    const overallController = new AbortController();
    const overallTimeout = setTimeout(() => overallController.abort(), 42000);

    let validatedContent: string | null = null;
    let lastError: any = null;

    try {
      for (const model of candidateModels) {
        const geminiUrl = `https://generativelanguage.googleapis.com/v1beta/models/${model}:generateContent?key=${geminiKey}`;
        // Fast failover: 15s per attempt so slow/overloaded models fail over immediately.
        const attemptTimeoutMs = 15000;

        // 1 fast attempt per model before failing over to next candidate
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
              const timeoutError: any = new Error('AI gateway timeout: Google AI Studio took longer than 42 seconds to generate a response. Please try again.');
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