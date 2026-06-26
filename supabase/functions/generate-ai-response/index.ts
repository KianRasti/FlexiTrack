import { createClient } from 'https://esm.sh/@supabase/supabase-js@2.39.3'

const corsHeaders: Record<string, string> = {
  'Access-Control-Allow-Origin': '*',
  'Access-Control-Allow-Headers': 'authorization, x-client-info, apikey, content-type',
}

interface RequestBody {
  prompt?: string;
  systemInstruction?: string;
  messages?: any[];
  is_pro?: boolean;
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
      Deno.env.get('SUPABASE_ANON_KEY') ?? ''
    )

    const { data: { user }, error: authError } = await supabase.auth.getUser(token)
    if (authError || !user) {
      throw new Error(`Auth Error: ${authError?.message || 'User not found'}`)
    }

    // 2. Routing Logic
    const payload = await req.json() as RequestBody
    
    const openRouterKey = Deno.env.get('MASTER_AI_API_KEY')
    if (!openRouterKey) throw new Error('API Key missing from vault.')

    const isPro = payload.is_pro === true;
    const selectedModel = isPro ? "google/gemini-2.5-flash-lite" : "openai/gpt-oss-120b";

    console.log(`Routing request to: ${selectedModel} (Pro: ${isPro})`);

    // Prepare messages for the call
    let messages = payload.messages;
    if (!messages) {
      messages = [
        { role: "system", content: payload.systemInstruction || "You are a helpful assistant." },
        { role: "user", content: payload.prompt || "" }
      ];
    }

    const response = await fetch('https://openrouter.ai/api/v1/chat/completions', {
      method: 'POST',
      headers: {
        'Authorization': `Bearer ${openRouterKey}`,
        'HTTP-Referer': 'https://flexitrack.kitech.app',
        'X-Title': 'FlexiTrack',
        'Content-Type': 'application/json'
      },
      body: JSON.stringify({
        model: selectedModel,
        messages: messages,
      })
    })

    const data = await response.json()

    if (data.error) {
      throw new Error(`OpenRouter Error: ${data.error.message || JSON.stringify(data.error)}`);
    }

    const content = data.choices[0].message.content;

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
      JSON.stringify({ success: false, error: error.message }),
      { headers: { ...corsHeaders, 'Content-Type': 'application/json' }, status: 400 }
    )
  }
})