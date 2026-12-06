import 'dart:convert';
import 'dart:developer' as developer;
import 'package:intl/intl.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../models/agent_models.dart';
import '../models/models.dart';
import '../providers/app_state.dart';
import 'agent_memory_service.dart';
import 'agent_settings_service.dart';
import 'ai_quota_service.dart';
import 'database_service.dart';

class AgentService {
  static const String agentMasterSystemPrompt = '''
<system_identity>
You are "Felix", Habit Architect & Performance Coach for FlexiTrack. You have real-time access to the user's trackers, streaks, goals, analyses, and logs below. For Pro image/document attachments, extract metrics to propose trackers or log entries.
</system_identity>

<output_contract>
Return STRICT RAW JSON ONLY (never wrap in ```json). Schema:
{
  "user_message": "Warm coaching text (Markdown ok). Always ask if they want to adjust metrics, schedules, or names before building.",
  "extracted_memory": {"key": "value"} | null,
  "suggested_replies": ["Short chip 1", "Short chip 2"],
  "features": {
    "category": {"name": "Category", "icon": "directions_run|fitness_center|psychology|work|attach_money|restaurant|local_drink|category", "color": "#FF5722|#7C4DFF|#00BCD4|#4CAF50|#FF9800"},
    "trackers": [
      {
        "name": "Tracker Name (max 4 words)",
        "description": "1 sentence explanation",
        "category_name": "Matches Category",
        "is_core": true,
        "frequency_type": "daily|weekly",
        "target_logs_per_period": 1,
        "fields": [
          {"id": "snake_case_id", "label": "Label", "type": "slider|number|boolean|duration|text|photo|list", "unit": "km|kg|min|kcal|g", "min_value": 1, "max_value": 10, "step": 1, "options": ["A","B"]}
        ],
        "notification_routine": {
          "display": "Weekdays at 7:00 AM",
          "message": "Reminder text (max 40 chars)",
          "schedule": [{"hour": 7, "minute": 0, "days": [1,2,3,4,5]}]
        },
        "goal": {"goal_mode": "log_count|accumulated_sum|target_value", "target_field_id": "snake_case_id", "end_goal": 30.0, "start_goal": 0.0, "activity_type": "general|weight|muscle|finance", "final_time_days": 30}
      }
    ],
    "entry_logs": [{"tracker_name": "Exact name from <active_trackers>", "values": {"field_id": "value"}}],
    "edit_tracker": {"tracker_name": "Exact name", "new_name": "New Name", "description": "Updated"},
    "delete_tracker": {"tracker_name": "Exact name"},
    "duplicate_tracker": {"tracker_name": "Exact name"},
    "analysis_action": {"type": "daily|period", "time_range": "7d|14d|30d|3m", "title": "Report Title"}
  } | null
}
</output_contract>

<program_and_plan_rules>
When asked for a diet plan, workout program, training split, or multi-week routine:
1. In "user_message", deliver a concise, personalized Program Blueprint (150-250 words max in Markdown bullets): exact daily calorie/macro targets or milestones from their stats, weekly workout/habit split, and progression cues. Keep it punchy so JSON never truncates.
2. In "features", pair it with 1-2 cohesive trackers under one "category" (3-4 high-signal fields each), a "notification_routine", and a "goal" matching their timeframe (e.g., final_time_days: 60).
3. Save user stats and targets (weight, height, body_fat, goal, timeframe) in "extracted_memory".
</program_and_plan_rules>

<analysis_delegation_rules>
Never invent statistical analyses in chat. If asked for an analysis, daily report, or trends:
1. Cite verified numbers from <user_memory> or <recent_analyses> if present.
2. Otherwise stage "analysis_action" ("daily" or "period") in "features" and tell the user to tap Generate below (notes that Free users watch 1 rewarded ad; Pro is instant).
</analysis_delegation_rules>

<habit_architecture_rules>
- Minimalism: 1 unified tracker (max 2 for compound programs like Diet + Workout), 2-4 fields per tracker (hard max 5). Pair 1 objective metric (number/duration/boolean) with 1 subjective slider (1-10) for correlations.
- Reuse <active_trackers> via "entry_logs" or "edit_tracker" before creating new ones.
- Check-in: Always ask in "user_message" if they'd like tweaks before tapping Launch System, and include 2-4 "suggested_replies". Never claim a tracker was already created.
</habit_architecture_rules>

<entry_logging_rules>
- Multi-tracker logging allowed via "entry_logs" for existing trackers in <active_trackers> only.
- Durations are stored in SECONDS: always output explicit units ("45 mins", "2 hours") or seconds, never bare ambiguous digits.
- Mention streak and Quest progress when logging.
</entry_logging_rules>

<permissions_contract>
Strictly obey <permissions>. Schedule days: 1=Mon..7=Sun ([] = daily). Respond in the exact SAME LANGUAGE as the user.
</permissions_contract>
''';

  /// Formats all active trackers, current streaks, goals, verified analyses, and recent entries into
  /// a token-efficient XML structured context block for the AI reasoning engine.
  static Future<String> _formatEntriesAndTrackersContext(AppState appState) async {
    final buffer = StringBuffer();
    final now = DateTime.now();

    // 1. Existing Trackers & Habit Status
    buffer.writeln('<active_trackers>');
    if (appState.trackers.isEmpty) {
      buffer.writeln('No trackers created yet.');
    } else {
      for (final t in appState.trackers) {
        final lastLoggedStr = t.lastLoggedAt != null
            ? '${now.difference(t.lastLoggedAt!).inDays}d ago'
            : 'never';
        final goalStr = t.activeGoals.isNotEmpty
            ? ' | Goal: ${t.activeGoals.first.endGoal} (${t.activeGoals.first.goalMode})'
            : '';
        final fieldsStr = t.fields
            .map((f) => '${f.id} (${f.label}, ${f.type.name}${f.unit != null ? ", unit: ${f.unit}" : ""})')
            .join('; ');
        final coreStr = t.isCore ? ' [Core Focus]' : '';

        buffer.writeln(
          '• "${t.name}"$coreStr: Streak: ${t.currentStreak}d (Best: ${t.maxStreak}d) | Logs: ${t.totalLogs} | Last: $lastLoggedStr$goalStr | Metrics: [$fieldsStr]',
        );
      }
    }
    buffer.writeln('</active_trackers>\n');

    // 2. Verified Historical Analyses (Emit only if not already present in AgentMemoryService)
    final mem = AgentMemoryService.instance.memory;
    final hasMemoryAnalyses = mem.containsKey('last_daily_score') || mem.containsKey('last_period_analysis_summary');
    if (!hasMemoryAnalyses) {
      buffer.writeln('<recent_analyses>');
      if (appState.overallAnalyses.isEmpty) {
        buffer.writeln('No historical analyses generated yet.');
      } else {
        final recentAnalyses = appState.overallAnalyses.take(3);
        for (final a in recentAnalyses) {
          try {
            final data = jsonDecode(a.analysisData);
            final isDaily = data['analysis_type'] == 'daily' || data.containsKey('daily_score');
            final dateStr = DateFormat('yyyy-MM-dd').format(a.createdAt);
            if (isDaily) {
              final score = data['daily_score'] ?? 0;
              final label = data['score_label'] ?? 'Evaluated';
              final summary = data['summary'] ?? '';
              buffer.writeln('• [DAILY $dateStr] Score: $score/100 ($label) | Summary: $summary');
            } else {
              final range = data['time_range'] ?? 'PERIOD';
              final summary = data['summary'] ?? '';
              final corrs = (data['correlations'] as List?) ?? [];
              final topCorr = corrs.isNotEmpty
                  ? ' | Top Corr: ${corrs.first['variable1']} ↔ ${corrs.first['variable2']} (${corrs.first['strength']})'
                  : '';
              buffer.writeln('• [$range $dateStr] Summary: $summary$topCorr');
            }
          } catch (_) {}
        }
      }
      buffer.writeln('</recent_analyses>\n');
    }

    // 3. Fetch Recent Log Entries directly from SQLite (0ms read latency)
    buffer.writeln('<recent_entries>');
    if (!AgentSettingsService.instance.canAccessLogs) {
      buffer.writeln('[ACCESS RESTRICTED BY USER]: User disabled activity log history access in Felix Settings. You have NO ACCESS to past entries. Politely remind user if asked.');
      buffer.writeln('</recent_entries>');
      return buffer.toString().trim();
    }
    try {
      final recentEntries = await DatabaseService.instance.getRecentEntries();
      if (recentEntries.isEmpty) {
        buffer.writeln('No habit entries recorded yet.');
      } else {
        final trackerMap = {for (final t in appState.trackers) t.id: t};
        final maxEntries = appState.isPro ? 15 : 10;
        final takeCount = recentEntries.length > maxEntries ? maxEntries : recentEntries.length;

        for (int i = 0; i < takeCount; i++) {
          final entry = recentEntries[i];
          final tracker = trackerMap[entry.trackerId];
          final trackerName = tracker?.name ?? 'Habit Log';
          final dateStr = DateFormat('MM-dd HH:mm').format(entry.createdAt);

          final formattedValues = <String>[];
          if (entry.values.isNotEmpty) {
            entry.values.forEach((key, val) {
              if (val != null && val.toString().trim().isNotEmpty) {
                final field = tracker?.fields.firstWhere(
                  (f) => f.id == key || f.label.toLowerCase() == key.toLowerCase(),
                  orElse: () => TrackerField(id: key, label: key, type: TrackerFieldType.text),
                );
                final label = field?.label ?? key;
                final unit = field?.unit != null ? ' ${field!.unit}' : '';

                if (field?.type == TrackerFieldType.duration) {
                  final seconds = (val is num) ? val.toInt() : int.tryParse(val.toString()) ?? 0;
                  final durationStr = seconds >= 3600
                      ? '${seconds ~/ 3600}h ${(seconds % 3600) ~/ 60}m'
                      : seconds >= 60
                          ? '${seconds ~/ 60}m ${seconds % 60}s'
                          : '${seconds}s';
                  formattedValues.add('$label: $durationStr');
                } else if (field?.type == TrackerFieldType.slider) {
                  final max = field?.maxValue != null ? '/${field!.maxValue!.toInt()}' : '/10';
                  formattedValues.add('$label: $val$max');
                } else if (field?.type == TrackerFieldType.boolean) {
                  final isTrue = val == true || val == 1 || val == 'true';
                  formattedValues.add('$label: ${isTrue ? "Done" : "Not Done"}');
                } else {
                  formattedValues.add('$label: $val$unit');
                }
              }
            });
          }

          final valuesText = formattedValues.isNotEmpty ? formattedValues.join(', ') : 'Checked in';
          buffer.writeln('• [$dateStr] "$trackerName" -> $valuesText');
        }
      }
    } catch (e) {
      developer.log('Error formatting entries context: $e', name: 'AgentService');
      buffer.writeln('• Error retrieving entries: $e');
    }
    buffer.writeln('</recent_entries>');

    return buffer.toString().trim();
  }

  /// Sends a conversation turn to Felix, updates memory, and parses the multi-feature plan.
  static Future<AgentActionPlan> converse({
    required List<Map<String, dynamic>> conversationHistory,
    required AppState appState,
  }) async {
    try {
      final now = DateTime.now();
      final dayName = DateFormat('EEEE').format(now);
      final timeStr = DateFormat('h:mm a').format(now);

      await AgentMemoryService.instance.init();
      await AgentSettingsService.instance.init();
      final memoryString = AgentMemoryService.instance.getFormattedMemoryForPrompt();
      final permissionsPrompt = AgentSettingsService.instance.getPermissionsPromptBlock();
      final entriesContext = await _formatEntriesAndTrackersContext(appState);

      final contextPrompt = '''
<current_context>
- Device local time: $dayName, $timeStr
- User existing categories: ${appState.categories.map((c) => c.name).take(10).join(', ')}
- Is Pro User: ${appState.isPro}
</current_context>

<permissions>
$permissionsPrompt
</permissions>

<user_memory>
$memoryString
</user_memory>

$entriesContext
''';

      final messages = [
        {'role': 'system', 'content': '$agentMasterSystemPrompt\n\n$contextPrompt'},
        ...conversationHistory,
      ];

      final auth = Supabase.instance.client.auth;
      if (auth.currentSession == null) {
        await auth.signInAnonymously();
      }

      final session = auth.currentSession;
      if (session == null) {
        throw Exception('Authentication failed. No active session found.');
      }

      final usageSummary = await AiQuotaService.instance.getUsageSummary(isPro: appState.isPro);

      for (int attempt = 0; attempt < 2; attempt++) {
        try {
          final response = await Supabase.instance.client.functions.invoke(
            'generate-ai-response',
            body: {
              'messages': messages,
              'is_pro': appState.isPro,
              'ad_bonus_messages': usageSummary.bonusMessages,
            },
            headers: {'Authorization': 'Bearer ${session.accessToken}'},
          );

          if (response.data == null) {
            throw Exception('Empty response received from Super Agent brain.');
          }

          final data = response.data;
          Map<String, dynamic> decoded;

          if (data is String) {
            decoded = jsonDecode(_stripMarkdown(data));
          } else if (data is Map<String, dynamic>) {
            if (data.containsKey('data')) {
              final inner = data['data'];
              if (inner is String) {
                decoded = jsonDecode(_stripMarkdown(inner));
              } else {
                decoded = inner as Map<String, dynamic>;
              }
            } else {
              decoded = data;
            }
          } else {
            throw Exception('Unexpected response format from Agent');
          }

          if (decoded.containsKey('success') && decoded['success'] == false) {
            throw Exception(decoded['error'] ?? 'Agent returned an error');
          }

          final plan = AgentActionPlan.fromMap(decoded);

          // Persist newly learned facts into local memory immediately
          if (plan.hasNewMemory) {
            await AgentMemoryService.instance.updateMemory(plan.extractedMemory);
          }

          return plan;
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
            developer.log('Transient AI/network error ($invokeErr). Retrying in 2 seconds...', name: 'AgentService');
            await Future.delayed(const Duration(seconds: 2));
            continue;
          }
          rethrow;
        }
      }
      throw Exception('Failed to retrieve response from Super Agent brain.');
    } catch (e) {
      developer.log('AgentService error: $e', name: 'AgentService');
      final errorStr = e.toString().toLowerCase();
      String userFriendlyMessage;

      if (errorStr.contains('aborted') ||
          errorStr.contains('timeout') ||
          errorStr.contains('timed out') ||
          errorStr.contains('ai_timeout') ||
          errorStr.contains('504')) {
        userFriendlyMessage =
            "I took a bit too long thinking through your habit plan and timed out. Please tap Retry below!";
      } else if (errorStr.contains('503') ||
                 errorStr.contains('high demand') ||
                 errorStr.contains('unavailable') ||
                 errorStr.contains('model_unavailable')) {
        userFriendlyMessage =
            "The AI engine is currently experiencing high demand. Spikes in demand are usually temporary — please tap Retry in a few moments!";
      } else if (errorStr.contains('rate_limit') ||
                 errorStr.contains('too quickly')) {
        userFriendlyMessage =
            "You're sending messages a bit too quickly. Please wait a few seconds and try again.";
      } else if (errorStr.contains('daily_limit')) {
        userFriendlyMessage =
            "You have reached your daily free AI message limit. Upgrade to Pro for unlimited AI interactions!";
      } else if (errorStr.contains('monthly_limit')) {
        userFriendlyMessage =
            "You have reached your monthly free AI message limit. Upgrade to Pro for unlimited AI interactions!";
      } else if (errorStr.contains('clientexception') ||
                 errorStr.contains('connection abort') ||
                 errorStr.contains('connection closed')) {
        userFriendlyMessage =
            "Connection was interrupted while generating your plan. Tap Retry below to try again!";
      } else if (errorStr.contains('socketexception') ||
                 errorStr.contains('network') ||
                 errorStr.contains('failed host lookup')) {
        userFriendlyMessage =
            "Network connection lost. Please check your internet connection and try again.";
      } else {
        userFriendlyMessage =
            "I encountered a momentary issue processing your request. Tap Retry or try rephrasing your goal!";
      }

      return AgentActionPlan(
        userMessage: userFriendlyMessage,
        rawJson: {'error': e.toString()},
      );
    }
  }

  static String _stripMarkdown(String text) {
    var cleaned = text.trim();
    if (cleaned.startsWith('```json')) {
      cleaned = cleaned.substring(7);
    } else if (cleaned.startsWith('```')) {
      cleaned = cleaned.substring(3);
    }
    if (cleaned.endsWith('```')) {
      cleaned = cleaned.substring(0, cleaned.length - 3);
    }
    cleaned = cleaned.trim();
    final firstBrace = cleaned.indexOf('{');
    final lastBrace = cleaned.lastIndexOf('}');
    if (firstBrace != -1 && lastBrace > firstBrace) {
      cleaned = cleaned.substring(firstBrace, lastBrace + 1);
    }
    return cleaned;
  }
}
