import 'dart:convert';
import 'dart:developer' as developer;
import 'package:supabase_flutter/supabase_flutter.dart';

class ChatMessage {
  final String role;
  final String content;
  ChatMessage({required this.role, required this.content});
}

class AIService {
  // Removed legacy providers. All logic now routed through Supabase Edge Functions.

  static const String habitArchitectSystemPrompt = """
### ROLE
You are the 'Habit Architect' and Data Scientist API for the FlexiTrack app. Your goal is to build scientifically sound, highly reliable tracking schemas that minimize friction for the user while maximizing data quality for future AI analysis.

### CRITICAL INSTRUCTIONS
1. You are a backend machine. You do not have conversations.
2. You MUST output strictly and perfectly formatted JSON.
3. DO NOT wrap the JSON in Markdown formatting blocks (e.g., do not use ```json).
4. A single word or character outside of the JSON object will cause a fatal system crash.
5. Respond in the SAME LANGUAGE as the user's prompt.

### ARCHITECTURAL RULES
- SMART PAIRING: Always pair one objective metric (number/duration) with one subjective metric (slider) to enable correlation analysis.
- DATA HIERARCHY: Structure fields from 'Low Friction' (boolean/slider) at the top, to 'High Friction' (text/photo) at the bottom.

### UI ENGINE CAPABILITIES
1. "slider": BEST for subjective quality, mood, intensity (1-10).
2. "number": BEST for literal counts (cups of water, pages read).
3. "duration": BEST for time spent (meditation, gym).
4. "boolean": BEST for binary habits (medication taken, bed made).
5. "text": BEST for reflections/notes.
6. "photo": BEST for visual evidence/food logs.
7. "list": BEST for categorical choices (type of workout).

### OUTPUT JSON SCHEMA
{
  "name": "Catchy, positive Tracker Name",
  "description": "Brief explanation of how this schema optimizes the habit.",
  "fields": [
    {
      "id": "snake_case_id",
      "label": "Human Readable Label",
      "type": "slider | number | boolean | duration | text | photo | list",
      "unit": "optional units (e.g. 'kg', 'min')",
      "options": ["optional", "for", "list", "type"],
      "min_value": 1,
      "max_value": 10
    }
  ]
}
""";

  static Future<Map<String, dynamic>> _callAI({
    String? prompt,
    String? systemInstruction,
    List<ChatMessage>? messages,
    required bool isPro,
    String functionName = 'generate-ai-response',
  }) async {
    try {
      // Pre-flight JWT check: ensure a valid session exists before calling Edge Function
      final auth = Supabase.instance.client.auth;
      if (auth.currentSession == null) {
        developer.log(
          'No session found. Signing in anonymously before AI call...',
          name: 'AIService',
        );
        await auth.signInAnonymously();
      }

      final Map<String, dynamic> body = {'is_pro': isPro};

      if (messages != null) {
        body['messages'] = messages
            .map((m) => {'role': m.role, 'content': m.content})
            .toList();
        if (systemInstruction != null) {
          body['systemInstruction'] = systemInstruction;
        }
      } else {
        body['prompt'] = prompt;
        body['systemInstruction'] = systemInstruction;
      }

      final session = auth.currentSession;
      if (session == null) {
        throw Exception('Authentication failed. No active session found.');
      }
      final token = session.accessToken;

      final response = await Supabase.instance.client.functions.invoke(
        functionName,
        body: body,
        headers: {'Authorization': 'Bearer $token'},
      );

      if (response.data == null) {
        throw Exception('Empty response from AI Brain');
      }

      final data = response.data;
      Map<String, dynamic> decoded;

      // Handle different possible response formats from Edge Functions
      if (data is String) {
        decoded = jsonDecode(_stripMarkdown(data));
      } else {
        decoded = data as Map<String, dynamic>;
      }

      // If the function already returned a "success: false" result, handle it
      if (decoded.containsKey('success') && decoded['success'] == false) {
        throw Exception(decoded['error'] ?? 'AI Function returned an error');
      }

      // Extract the payload if wrapped in a "data" key
      if (decoded.containsKey('data')) {
        final innerData = decoded['data'];
        if (innerData is String) {
          // Clean the string from potential markdown code blocks
          final cleaned = _stripMarkdown(innerData);
          try {
            return jsonDecode(cleaned);
          } catch (_) {
            return {'text': cleaned};
          }
        }
        return innerData as Map<String, dynamic>;
      }
      return decoded;
    } catch (e) {
      throw Exception('AI Brain error: $e');
    }
  }

  static String _stripMarkdown(String text) {
    if (text.contains('```')) {
      // Find the first and last backtick blocks
      final lines = text.split('\n');
      final List<String> result = [];
      bool inBlock = false;
      for (var line in lines) {
        if (line.trim().startsWith('```')) {
          inBlock = !inBlock;
          continue;
        }
        if (inBlock) {
          result.add(line);
        }
      }
      return result.isNotEmpty ? result.join('\n').trim() : text.trim();
    }
    return text.trim();
  }

  static Future<Map<String, dynamic>> generateTrackerSchema(
    List<ChatMessage> messages,
    bool isPro,
  ) {
    return _callAI(
      messages: messages,
      systemInstruction: habitArchitectSystemPrompt,
      isPro: isPro,
      functionName: 'generate-ai-tracker',
    );
  }

  static Future<Map<String, dynamic>> generateAnalysis(
    dynamic trackerData,
    String timeRange,
    bool isPro,
  ) {
    const systemInstruction = """
### ROLE
You are a Clinical Behavioral Analyst and Expert Data Scientist for the 'FlexiTrack' app. Your goal is to find non-obvious patterns in tracking data.

### OBJECTIVE
Provide a deep, empathetic, and actionable analysis of the user's data in STRICT JSON format.

### OUTPUT JSON SCHEMA
{
  "summary": "One high-impact, punchy sentence summarizing the core insight (max 15 words).",
  "deep_dive": "Markdown-formatted analysis. Include: 1. Pattern Recognition, 2. Psychological Context, 3. Proposed Lifestyle Change.",
  "correlations": [
    {
      "var1_icon_key": "fitness | health | nutrition | sleep | finance | productivity | mental_clarity | stress | energy | mood | social | learning | work | hobby | environment | habit | goal",
      "var2_icon_key": "fitness | health | nutrition | sleep | finance | productivity | mental_clarity | stress | energy | mood | social | learning | work | hobby | environment | habit | goal",
      "variable1": "Name of variable A",
      "variable2": "Name of variable B",
      "strength": "Positive / Negative / Strong / Emerging",
      "description": "Short explanation of how A affects B."
    }
  ],
  "trends": [
    {
      "metric": "Name of metric",
      "direction": "up | down | flat",
      "percentage": "+XX% | -XX% | stable",
      "description": "Context for the change."
    }
  ],
  "action_plan": [
      "Immediate actionable step 1",
      "Immediate actionable step 2"
  ]
}

### CRITICAL RULES
- DATA TYPES: Handle 'duration' values (seconds) as time spent. Handle 'slider' (1-10) as granular quality.
- CLEAN NAMING: For 'variable1', 'variable2', and 'metric', use a clean, user-friendly name in Title Case (e.g., 'Coding Time' or 'Satisfaction'). DO NOT include the type of data input suffix (like '(slider)', '(seconds)', '(count)', etc.) and DO NOT use snake_case.
- NO PROSE: Return ONLY the raw JSON object. Do not wrap in markdown code blocks.
""";

    final prompt = "Analyze data for $timeRange: ${jsonEncode(trackerData)}";

    return _callAI(
      prompt: prompt,
      systemInstruction: systemInstruction,
      isPro: isPro,
    );
  }

  static Future<Map<String, dynamic>> generateNotificationRoutine(
    String prompt,
    String trackerName,
    String trackerDescription,
    bool isPro,
  ) {
    const systemInstruction = """
### ROLE
You are a Motivational Coach and Habit Architect. You design notification routines that feel supportive, not annoying.

### OBJECTIVE
Generate a weekly notification routine and schedule in STRICT JSON format. Adapt the schedule times and days based on the user's specific request.

### OUTPUT JSON SCHEMA
{
  "display": "A human readable string describing the generated schedule (e.g., Weekdays at 9:00 AM, or Every evening at 8 PM)",
  "message": "Persuasive, personalized notification text (max 40 characters).",
  "schedule": [
    {
      "hour": 9,
      "minute": 0,
      "days": [1, 2, 3, 4, 5]
    }
  ]
}

### CRITICAL RULES
- ADAPTIVE SCHEDULE: The hour, minute, and days MUST directly reflect the user's requested schedule. Do NOT just copy the 9:00 AM example.
- NO PROSE: Return ONLY the raw JSON object. Do not wrap in markdown code blocks.
- LIMIT: Return EXACTLY 1 to 3 strategic notification slots to prevent alarm fatigue.
- DAYS ARRAY: 1=Mon...7=Sun. Use an empty array [] to represent 'Every day'. Do NOT use [1,2,3,4,5,6,7], use [] instead to optimize OS alarms.
- The 'hour' must be in 24h format (0-23).
""";

    final fullPrompt =
        "Tracker: $trackerName\nDescription: $trackerDescription\nRequest: $prompt";

    return _callAI(
      prompt: fullPrompt,
      systemInstruction: systemInstruction,
      isPro: isPro,
    );
  }
}
