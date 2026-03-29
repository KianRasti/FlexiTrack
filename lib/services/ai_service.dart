import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:google_generative_ai/google_generative_ai.dart';

class ChatMessage {
  final String role;
  final String content;
  ChatMessage({required this.role, required this.content});
}

class AIService {
  static const Map<String, Map<String, dynamic>> providers = {
    'google': {
      'id': 'google',
      'name': 'Google Gemini',
      'models': [
        'gemini-3.1-pro-preview',
        'gemini-3.1-flash-preview',
        'gemini-2.5-pro',
        'gemini-2.5-flash',
      ],
    },
    'openai': {
      'id': 'openai',
      'name': 'OpenAI (ChatGPT)',
      'models': ['gpt-4o', 'gpt-4o-mini', 'o1', 'o3-mini'],
    },
    'openrouter': {
      'id': 'openrouter',
      'name': 'OpenRouter',
      'models': [
        'anthropic/claude-3.7-sonnet',
        'anthropic/claude-3.5-sonnet',
        'meta-llama/llama-3.3-70b-instruct',
        'google/gemini-2.5-pro',
        'google/gemini-2.5-flash',
        'deepseek/deepseek-chat',
        'deepseek/deepseek-r1',
        'openai/gpt-4o',
        'openai/o3-mini',
        'x-ai/grok-2-1212',
        'qwen/qwen-2.5-72b-instruct',
      ],
    },
    'grok': {
      'id': 'grok',
      'name': 'xAI (Grok)',
      'models': ['grok-2-latest', 'grok-2-vision-latest'],
    },
  };

  static const String _trackerSystemPrompt = '''
You are an expert data architect. The user wants to track something.
Generate a JSON schema for a tracker based on their request.
The schema must follow this structure:
{
  "tracker_name": "Name of the tracker",
  "description": "Short description",
  "data_points": [
    {
      "id": "unique_field_id",
      "label": "Human readable label",
      "data_type": "number" | "text" | "boolean" | "datetime" | "select",
      "unit": "optional unit like kg, kcal, etc.",
      "options": ["Option 1", "Option 2"] // Only if data_type is "select"
    }
  ],
  "visualization_suggestion": "line_chart" | "bar_chart" | "pie_chart" | "list"
}
Ensure the output is strictly valid JSON. Do not include markdown formatting like ```json.
''';

  static const String _analysisSystemPrompt = '''
You are a world-class data analyst and a warm, and motivating health/productivity coach. 
You are given data from a user's personal trackers over a specific time range.
Analyze the data to find meaningful insights, trends, and correlations between different trackers.
Your tone must be encouraging, and friendly. Celebrate their wins, no matter how small, and gently guide them through areas for improvement.

Return the analysis strictly as a JSON object with the following schema:
{
  "summary": "A short, punchy 1-2 sentence heavily encouraging insight summarizing the most important finding.",
  "deep_dive": "A detailed, warm, and friendly markdown formatted analysis of their habits, trends, and actionable advice.",
  "correlations": [
    {
      "variable1": "Name of first variable (e.g., Sleep Quality)",
      "var1_icon_key": "One of: [fitness, health, nutrition, sleep, finance, productivity, mental_clarity, stress, energy, mood, social, learning, work, hobby, environment, habit, goal, default]",
      "variable2": "Name of second variable (e.g., Energy Levels)",
      "var2_icon_key": "One of: [fitness, health, nutrition, sleep, finance, productivity, mental_clarity, stress, energy, mood, social, learning, work, hobby, environment, habit, goal, default]",
      "strength": "Strong Positive | Moderate Positive | Weak Positive | Strong Negative | Moderate Negative | Weak Negative",
      "description": "A short explanation of the correlation."
    }
  ],
  "trends": [
    {
      "metric": "Name of the metric (e.g., Daily Steps)",
      "direction": "up | down | stable",
      "percentage": "e.g., 15% (optional)",
      "description": "Short description of the trend."
    }
  ]
}

Only return valid JSON. Do not include markdown code blocks around the JSON.
''';

  static const String _routineSystemPrompt = '''
You are a precise scheduling assistant. The user wants recurring reminders for a personal tracker.
Tracker Name: {TRACKER_NAME}
Tracker Description: {TRACKER_DESCRIPTION}

Based on the user's natural language request, generate a JSON schedule with EXACTLY this structure:
{
  "schedule": [
    {
      "hour": 18,
      "minute": 0,
      "days": [1, 2, 3, 4, 5]
    }
  ],
  "display": "Every weekday at 6:00 PM",
  "message": "A short, warm notification message for the user (max 80 chars)."
}

Rules:
- schedule: Array of time slots. Each slot has:
  - hour: integer 0-23 (24-hour)
  - minute: integer 0-59
  - days: Array of integers where 1=Monday, 2=Tuesday, 3=Wednesday, 4=Thursday, 5=Friday, 6=Saturday, 7=Sunday. Empty array means every day.
- display: A single human-readable string summarizing the entire schedule (e.g. "Daily at 9:00 AM", "Weekdays at 7:00 AM and 8:00 PM").
- message: Short, encouraging notification body text. Keep it under 80 characters.

Only return valid JSON. Do not include markdown formatting.
''';

  static Future<Map<String, dynamic>> _callAI(
    List<ChatMessage> messages,
    String systemPrompt,
    String provider,
    String model,
    String apiKey,
    Schema? googleSchema,
  ) async {
    if (provider == 'google') {
      final modelInstance = GenerativeModel(
        model: model,
        apiKey: apiKey,
        systemInstruction: Content.system(systemPrompt),
        generationConfig: GenerationConfig(
          responseMimeType: 'application/json',
          responseSchema: googleSchema,
        ),
      );

      final contents = messages.map((m) {
        return Content(m.role == 'assistant' ? 'model' : 'user', [
          TextPart(m.content),
        ]);
      }).toList();

      final response = await modelInstance.generateContent(contents);
      if (response.text == null || response.text!.isEmpty) {
        throw Exception('Empty response from Google API');
      }
      final decoded = jsonDecode(response.text!);
      if (decoded is List) {
        if (decoded.isNotEmpty && decoded.first is Map) {
          return decoded.first as Map<String, dynamic>;
        }
        throw Exception('AI returned an unexpected list format.');
      }
      return decoded as Map<String, dynamic>;
    } else if (['openai', 'grok', 'openrouter'].contains(provider)) {
      String endpoint = '';
      if (provider == 'openai')
        endpoint = 'https://api.openai.com/v1/chat/completions';
      if (provider == 'grok') endpoint = 'https://api.x.ai/v1/chat/completions';
      if (provider == 'openrouter')
        endpoint = 'https://openrouter.ai/api/v1/chat/completions';

      final headers = {
        'Content-Type': 'application/json',
        'Authorization': 'Bearer $apiKey',
      };

      if (provider == 'openrouter') {
        headers['HTTP-Referer'] = 'https://flexitrack.app';
        headers['X-Title'] = 'FlexiTrack';
      }

      final body = {
        'model': model,
        'messages': [
          {'role': 'system', 'content': systemPrompt},
          ...messages.map((m) => {'role': m.role, 'content': m.content}),
        ],
        'response_format': {'type': 'json_object'},
        'temperature': 0.2,
      };

      final res = await http.post(
        Uri.parse(endpoint),
        headers: headers,
        body: jsonEncode(body),
      );

      if (res.statusCode != 200) {
        try {
          final err = jsonDecode(res.body);
          throw Exception(
            err['error']?['message'] ??
                'Failed to generate schema (${res.statusCode})',
          );
        } catch (e) {
          throw Exception(
            'Failed to generate schema (${res.statusCode}): ${res.body}',
          );
        }
      }

      final data = jsonDecode(res.body);
      String content = data['choices'][0]['message']['content'];

      // Clean up markdown
      content = content
          .replaceAll(RegExp(r'^```json\n?'), '')
          .replaceAll(RegExp(r'\n?```$'), '');
      final decoded = jsonDecode(content);
      if (decoded is List) {
        if (decoded.isNotEmpty && decoded.first is Map) {
          return decoded.first as Map<String, dynamic>;
        }
        throw Exception('AI returned an unexpected list format.');
      }
      return decoded as Map<String, dynamic>;
    }

    throw Exception('Unsupported provider: $provider');
  }

  static Future<Map<String, dynamic>> generateTrackerSchema(
    List<ChatMessage> messages,
    String provider,
    String model,
    String apiKey,
  ) {
    final googleSchema = Schema.object(
      properties: {
        'tracker_name': Schema.string(),
        'description': Schema.string(),
        'data_points': Schema.array(
          items: Schema.object(
            properties: {
              'id': Schema.string(),
              'label': Schema.string(),
              'data_type': Schema.string(),
              'unit': Schema.string(),
              'options': Schema.array(items: Schema.string()),
            },
            requiredProperties: ['id', 'label', 'data_type'],
          ),
        ),
        'visualization_suggestion': Schema.string(),
      },
      requiredProperties: [
        'tracker_name',
        'description',
        'data_points',
        'visualization_suggestion',
      ],
    );

    return _callAI(
      messages,
      _trackerSystemPrompt,
      provider,
      model,
      apiKey,
      googleSchema,
    );
  }

  static Future<Map<String, dynamic>> generateAnalysis(
    dynamic trackerData,
    String timeRange,
    String provider,
    String model,
    String apiKey,
  ) {
    final userPrompt =
        "Here is the user's tracker data for the last $timeRange:\n${jsonEncode(trackerData)}";

    final googleSchema = Schema.object(
      properties: {
        'summary': Schema.string(),
        'deep_dive': Schema.string(),
        'correlations': Schema.array(
          items: Schema.object(
            properties: {
              'variable1': Schema.string(),
              'var1_icon_key': Schema.string(),
              'variable2': Schema.string(),
              'var2_icon_key': Schema.string(),
              'strength': Schema.string(),
              'description': Schema.string(),
            },
            requiredProperties: [
              'variable1',
              'var1_icon_key',
              'variable2',
              'var2_icon_key',
              'strength',
              'description',
            ],
          ),
        ),
        'trends': Schema.array(
          items: Schema.object(
            properties: {
              'metric': Schema.string(),
              'direction': Schema.string(),
              'percentage': Schema.string(),
              'description': Schema.string(),
            },
            requiredProperties: ['metric', 'direction', 'description'],
          ),
        ),
      },
      requiredProperties: ['summary', 'deep_dive', 'correlations', 'trends'],
    );

    return _callAI(
      [ChatMessage(role: 'user', content: userPrompt)],
      _analysisSystemPrompt,
      provider,
      model,
      apiKey,
      googleSchema,
    );
  }

  static Future<Map<String, dynamic>> generateNotificationRoutine(
    String prompt,
    String trackerName,
    String trackerDescription,
    String provider,
    String model,
    String apiKey,
  ) {
    final systemPrompt = _routineSystemPrompt
        .replaceAll('{TRACKER_NAME}', trackerName)
        .replaceAll('{TRACKER_DESCRIPTION}', trackerDescription);

    final googleSchema = Schema.object(
      properties: {
        'schedule': Schema.array(
          items: Schema.object(
            properties: {
              'hour': Schema.integer(),
              'minute': Schema.integer(),
              'days': Schema.array(items: Schema.integer()),
            },
            requiredProperties: ['hour', 'minute', 'days'],
          ),
        ),
        'display': Schema.string(),
        'message': Schema.string(),
      },
      requiredProperties: ['schedule', 'display', 'message'],
    );

    return _callAI(
      [ChatMessage(role: 'user', content: prompt)],
      systemPrompt,
      provider,
      model,
      apiKey,
      googleSchema,
    );
  }
}
