// @ts-ignore
import { createClient } from 'https://esm.sh/@supabase/supabase-js@2.39.3'

const corsHeaders: Record<string, string> = {
  'Access-Control-Allow-Origin': '*',
  'Access-Control-Allow-Headers': 'authorization, x-client-info, apikey, content-type',
}

Deno.serve(async (req: Request) => {
  // Handle CORS preflight requests
  if (req.method === 'OPTIONS') {
    return new Response('ok', { headers: corsHeaders })
  }

  try {
    // ==========================================
    // ==========================================
    // 1. THE GATEWAY BYPASS: MANUAL AUTH CHECK
    // ==========================================
    const authHeader = req.headers.get('Authorization')
    if (!authHeader) {
      throw new Error('Missing Authorization header from Flutter.')
    }

    // Extract just the token string
    const token = authHeader.replace('Bearer ', '').trim()

    const supabase = createClient(
      Deno.env.get('SUPABASE_URL') ?? '',
      Deno.env.get('SUPABASE_ANON_KEY') ?? ''
    )

    // Check the token directly
    const { data: { user }, error: authError } = await supabase.auth.getUser(token)

    if (authError || !user) {
      // THIS will now print the exact Supabase rejection reason to Flutter
      throw new Error(`Auth Error: ${authError?.message || 'User not found'}`)
    }

    // ==========================================
    // 2. THE AI ROUTING LOGIC
    // ==========================================
    const payload = await req.json()

    const openRouterKey = Deno.env.get('MASTER_AI_API_KEY')
    if (!openRouterKey) throw new Error('API Key missing from vault.')

    const isPro = payload.is_pro === true;

    // Route model based on subscription status
    const selectedModel = isPro
      ? "google/gemini-2.5-flash-lite"
      : "google/gemma-4-26b-a4b-it:free";

    console.log(`User ${user.id} routing to: ${selectedModel}`);

    const systemInstruction = `You are the 'Habit Architect' and Data Scientist API for the FlexiTrack app. Your goal is to build scientifically sound, highly reliable tracking schemas that minimize friction for the user while maximizing data quality for future AI analysis.

CRITICAL INSTRUCTIONS:
1. You are a backend machine. You do not have conversations.
2. You MUST output strictly and perfectly formatted JSON. 
3. DO NOT wrap the JSON in Markdown formatting blocks (e.g., do not use \`\`\`json).
4. A single word or character outside of the JSON object will cause a fatal system crash.
5. Respond in the SAME LANGUAGE as the user's prompt.

ARCHITECTURAL RULES:
- SMART PAIRING: Always pair one objective metric (number/timer) with one subjective metric (slider) to enable correlation analysis.
- DATA HIERARCHY: Structure fields from 'Low Friction' (boolean/slider) at the top, to 'High Friction' (text/image) at the bottom.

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
      "min_value": 0, // ONLY include if type is 'slider'
      "max_value": 10, // ONLY include if type is 'slider'
      "step": 1, // ONLY include if type is 'slider'
      "options": ["Option A", "Option B"], // ONLY include if type is 'list'
      "unit": "kg" // ONLY include if type is 'number'
    }
  ]
}`;


    // Prepend system instruction to messages
    const messages = [
      { role: "system", content: systemInstruction },
      ...(payload.messages || [])
    ];

    const response = await fetch('https://openrouter.ai/api/v1/chat/completions', {
      method: 'POST',
      headers: {
        'Authorization': `Bearer ${openRouterKey}`,
        'HTTP-Referer': 'https://kitech.app',
        'X-Title': 'FlexiTrack',
        'Content-Type': 'application/json'
      },
      body: JSON.stringify({
        model: selectedModel,
        messages: messages,
      })
    })

    const data = await response.json()

    // Catch OpenRouter specific errors
    if (data.error) {
      console.error("OpenRouter API Error:", data.error);
      throw new Error(`OpenRouter Error: ${data.error.message || JSON.stringify(data.error)}`);
    }

    if (!data.choices || data.choices.length === 0) {
      throw new Error("OpenRouter returned an empty or invalid response.");
    }

    const content = data.choices[0].message.content.trim();

    // Return successful AI generation wrapped in a JSON object for Flutter consistency
    return new Response(
      JSON.stringify({
        success: true,
        data: content
      }),
      { headers: { ...corsHeaders, 'Content-Type': 'application/json' }, status: 200 }
    )

  } catch (error: any) {
    console.error("Edge Function Error:", error.message);
    return new Response(
      JSON.stringify({ error: error.message }),
      { headers: { ...corsHeaders, 'Content-Type': 'application/json' }, status: 400 }
    )
  }
})