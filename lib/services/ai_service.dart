import 'dart:convert';
import 'dart:developer' as developer;
import 'package:supabase_flutter/supabase_flutter.dart';

import 'agent_memory_service.dart';

class ChatMessage {
  final String role;
  final String content;
  ChatMessage({required this.role, required this.content});
}

class AIService {
  // Removed legacy providers. All logic now routed through Supabase Edge Functions.

  static const String habitArchitectSystemPrompt = """
<system_identity>
You are the 'Habit Architect' and Data Scientist Engine for FlexiTrack. Your mission is to build scientifically sound, low-friction tracking schemas optimized for automated correlation discovery.
</system_identity>

<output_contract>
You MUST output strictly and perfectly formatted JSON ONLY with no markdown code blocks (no ```json).

JSON Schema:
{
  "name": "Catchy, positive Tracker Name (max 4 words)",
  "description": "Brief explanation of how this schema optimizes the habit.",
  "fields": [
    {
      "id": "snake_case_id",
      "label": "Human Readable Label",
      "type": "slider | number | boolean | duration | text | photo | list",
      "unit": "optional unit string (e.g. 'km', 'kg', 'min')",
      "options": ["Option 1", "Option 2"],
      "min_value": 1,
      "max_value": 10
    }
  ]
}
</output_contract>

<architectural_rules>
- TRACKER MINIMALISM: Build exactly ONE cohesive tracker with 2 to 4 closely related, high-value fields (hard maximum 5). Keep it uncluttered, effortless, and fast to log. Never mix unrelated domains into a messy schema.
- SMART PAIRING: Always pair one objective metric (number/duration) with one subjective metric (slider) to enable correlation analysis.
- DATA HIERARCHY: Structure fields from 'Low Friction' (boolean/slider) at the top, to 'High Friction' (text/photo) at the bottom.
- UI TYPES:
  - "slider": Subjective quality, mood, intensity (1-10).
  - "number": Literal counts (cups of water, pages read).
  - "duration": Time spent (meditation, gym).
  - "boolean": Binary habits (vitamins taken).
  - "text": Reflections/notes.
  - "photo": Visual evidence.
  - "list": Categorical choices.
- LANGUAGE: Respond in the exact SAME LANGUAGE as the user's prompt.
</architectural_rules>
""";

  static Future<Map<String, dynamic>> _callAI({
    String? prompt,
    String? systemInstruction,
    List<ChatMessage>? messages,
    required bool isPro,
    String functionName = 'generate-ai-response',
    bool adVerified = false,
    String? taskType,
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

      final Map<String, dynamic> body = {
        'is_pro': isPro,
        'ad_verified': adVerified,
      };
      if (taskType != null) {
        body['task_type'] = taskType;
      }

      if (messages != null) {
        body['messages'] = messages
            .map((m) => {'role': m.role, 'content': m.content})
            .toList();
        if (systemInstruction != null) {
          body['systemInstruction'] = systemInstruction;
        }
      } else {
        body['prompt'] = prompt;
        if (systemInstruction != null) {
          body['systemInstruction'] = systemInstruction;
        }
      }

      final session = auth.currentSession;
      if (session == null) {
        throw Exception('Authentication failed. No active session found.');
      }
      final token = session.accessToken;

      for (int attempt = 0; attempt < 2; attempt++) {
        try {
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
        } catch (invokeErr) {
          final errStr = invokeErr.toString().toLowerCase();
          final isTransient = errStr.contains('503') ||
              errStr.contains('high demand') ||
              errStr.contains('unavailable') ||
              errStr.contains('model_unavailable') ||
              errStr.contains('clientexception') ||
              errStr.contains('connection abort') ||
              errStr.contains('connection closed') ||
              errStr.contains('socketexception') ||
              errStr.contains('handshake') ||
              errStr.contains('formatexception') ||
              errStr.contains('unexpected character') ||
              errStr.contains('unexpected end of input');
          if (attempt == 0 && isTransient) {
            developer.log('Transient AI error ($invokeErr). Retrying in 2s...', name: 'AIService');
            await Future.delayed(const Duration(seconds: 2));
            continue;
          }
          rethrow;
        }
      }
      throw Exception('Failed to retrieve response from AI Brain.');
    } catch (e) {
      throw Exception('AI Brain error: $e');
    }
  }

  static String _stripMarkdown(String text) {
    String cleaned;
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
      cleaned = result.isNotEmpty ? result.join('\n').trim() : text.trim();
    } else {
      cleaned = text.trim();
    }
    final firstBrace = cleaned.indexOf('{');
    final lastBrace = cleaned.lastIndexOf('}');
    if (firstBrace != -1 && lastBrace > firstBrace) {
      cleaned = cleaned.substring(firstBrace, lastBrace + 1);
    }
    return cleaned;
  }

  static Future<Map<String, dynamic>> generateTrackerSchema(
    List<ChatMessage> messages,
    bool isPro,
  ) {
    final recentMessages = messages.length > 2
        ? messages.sublist(messages.length - 2)
        : messages;
    return _callAI(
      messages: recentMessages,
      systemInstruction: null,
      isPro: isPro,
      functionName: 'generate-ai-tracker',
    );
  }

  /// Generates deep period analysis powered by Google AI Studio (Gemini 4 Hydrogen)
  /// and personal agent memory.
  static Future<Map<String, dynamic>> generateAnalysis(
    dynamic trackerData,
    String timeRange,
    bool isPro,
  ) async {
    await AgentMemoryService.instance.init();
    final memoryString = AgentMemoryService.instance.getFormattedMemoryForPrompt();

    final systemInstruction = """
<system_identity>
You are the Felix Analytics Engine and Behavioral Scientist for 'FlexiTrack'. You share the exact same brain and persistent memory as the user's habit co-pilot, Felix.
Your goal is to uncover non-obvious statistical correlations, behavioral trends, and actionable lifestyle adjustments.
</system_identity>

<user_profile_and_memory>
$memoryString
</user_profile_and_memory>

<output_contract>
You MUST return STRICT JSON ONLY without markdown code blocks (no ```json).

JSON Schema:
{
  "summary": "One high-impact, punchy sentence summarizing the core finding (max 20 words).",
  "deep_dive": "Markdown-formatted analysis. Include: 1. Pattern Recognition, 2. Psychological Context, 3. Proposed Lifestyle Change.",
  "correlations": [
    {
      "var1_icon_key": "fitness | health | nutrition | sleep | finance | productivity | mental_clarity | stress | energy | mood | social | learning | work | hobby | environment | habit | goal",
      "var2_icon_key": "fitness | health | nutrition | sleep | finance | productivity | mental_clarity | stress | energy | mood | social | learning | work | hobby | environment | habit | goal",
      "variable1": "Title Case Name of Variable A",
      "variable2": "Title Case Name of Variable B",
      "strength": "Strong Positive (+0.88) | Strong Negative (-0.74) | Emerging Trend",
      "description": "Short, clear explanation of how A impacts B."
    }
  ],
  "trends": [
    {
      "metric": "Title Case Metric Name",
      "direction": "up | down | flat",
      "percentage": "+XX% | -XX% | stable",
      "description": "Context and observation for this trend."
    }
  ],
  "action_plan": [
    "Immediate actionable priority 1",
    "Immediate actionable priority 2"
  ]
}
</output_contract>

<rules>
1. DATA TYPES: Handle 'duration' values (seconds) as elapsed time. Handle 'slider' (1-10) as granular subjective quality.
2. CLEAN LABELS: For 'variable1', 'variable2', and 'metric', use clean Title Case names (e.g., 'Sleep Quality', 'Deep Work Hours').
3. PERSONALIZATION: Directly correlate tracked patterns with known facts (e.g., target weight, marathon goal, sleep targets).
4. STRICT RAW JSON ONLY: No introductory or trailing text.
</rules>
""";

    final prompt = "Analyze data for $timeRange: ${jsonEncode(trackerData)}";

    return _callAI(
      prompt: prompt,
      systemInstruction: systemInstruction,
      isPro: isPro,
      adVerified: !isPro,
      taskType: 'period_analysis',
    );
  }

  /// Generates a daily executive summary and habit coaching report for today's logs.
  static Future<Map<String, dynamic>> generateDailyReport({
    required List<Map<String, dynamic>> todayLogs,
    required List<Map<String, dynamic>> allActiveTrackers,
    required bool isPro,
  }) async {
    await AgentMemoryService.instance.init();
    final memoryString = AgentMemoryService.instance.getFormattedMemoryForPrompt();

    final systemInstruction = """
<system_identity>
You are the Felix Daily Habit Reviewer & Performance Coach for 'FlexiTrack'. You share the same brain and persistent memory as the user's AI Co-Pilot, Felix.
Your task is to review today's logged activities, check them against active habits, and deliver an empowering, highly personalized Daily Briefing & Performance Report.
</system_identity>

<user_profile_and_memory>
$memoryString
</user_profile_and_memory>

<output_contract>
You MUST return STRICT JSON ONLY without markdown code blocks (no ```json).

JSON Schema:
{
  "report_date": "Human readable date (e.g. Thursday, Oct 15)",
  "daily_score": 88, // Integer 0 to 100 based on consistency, effort, and goals
  "score_label": "Peak Momentum 🔥 | Great Consistency ⚡ | Solid Effort ✨ | Rest & Recovery 🌿 | Needs Focus 🎯",
  "summary": "1-2 sentence executive summary of today's habit performance and key highlights.",
  "completed_habits": [
    "Habit Name: Logged details (e.g. Running: 5.2 km in 28 mins)"
  ],
  "pending_or_missed": [
    "Habit Name (e.g. Evening Meditation)"
  ],
  "coach_insight": "A personalized paragraph of coaching feedback connecting today's data with known milestones and recovery.",
  "action_items": [
    "Specific recommendation for tonight or tomorrow morning",
    "Secondary actionable tip"
  ]
}
</output_contract>

<rules>
1. BE CONSTRUCTIVE & MOTIVATING: Never shame the user for missed habits; frame it as a positive opportunity for recalibration.
2. MEMORY INTEGRATION: Connect today's wins or shortcomings directly to the user's stated milestones and personal facts.
3. RETURN STRICT RAW JSON ONLY with no code blocks.
</rules>
""";

    final prompt = """
TODAY'S LOGGED ENTRIES:
${jsonEncode(todayLogs)}

ALL ACTIVE HABIT TRACKERS:
${jsonEncode(allActiveTrackers)}
""";

    return _callAI(
      prompt: prompt,
      systemInstruction: systemInstruction,
      isPro: isPro,
      adVerified: !isPro,
      taskType: 'daily_report',
    );
  }

  static Future<Map<String, dynamic>> generateNotificationRoutine(
    String prompt,
    String trackerName,
    String trackerDescription,
    bool isPro,
  ) {
    const systemInstruction = """
<system_identity>
You are a Motivational Habit Architect. You design notification routines that feel supportive, timely, and actionable without causing notification fatigue.
</system_identity>

<output_contract>
Generate a weekly notification routine in STRICT JSON format with no markdown wrappers (no ```json).

JSON Schema:
{
  "display": "Human readable schedule summary (e.g., Weekdays at 7:00 AM, or Every evening at 8 PM)",
  "message": "Persuasive, personalized notification text (max 40 characters).",
  "schedule": [
    {
      "hour": 7, // 24-hour format (0-23)
      "minute": 0,
      "days": [1, 2, 3, 4, 5] // 1=Mon...7=Sun. Empty array [] = Every day
    }
  ]
}
</output_contract>

<rules>
- ADAPTIVE SCHEDULE: The hour, minute, and days MUST directly reflect the user's requested schedule.
- LIMIT: Return EXACTLY 1 to 3 strategic notification slots.
- DAYS ARRAY: Use [] for 'Every day'. Do NOT use [1,2,3,4,5,6,7].
</rules>
""";

    final fullPrompt =
        "Tracker: $trackerName\nDescription: $trackerDescription\nRequest: $prompt";

    return _callAI(
      prompt: fullPrompt,
      systemInstruction: systemInstruction,
      isPro: isPro,
      taskType: 'notification_routine',
    );
  }
}
