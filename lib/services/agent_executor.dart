import 'dart:convert';
import 'dart:developer' as developer;
import '../models/agent_models.dart';
import '../models/models.dart';
import '../providers/app_state.dart';
import 'agent_settings_service.dart';
import 'database_service.dart';
import 'notification_service.dart';

class AgentExecutionResult {
  final bool success;
  final List<Tracker> createdTrackers;
  final List<Tracker> loggedTrackers;
  final List<TrackerAchievement> unlockedAchievements;
  final Category? category;
  final int scheduledAlarmsCount;
  final bool goalSet;
  final bool questAdvanced;
  final String? questMessage;
  final String? errorMessage;

  AgentExecutionResult({
    required this.success,
    this.createdTrackers = const [],
    this.loggedTrackers = const [],
    this.unlockedAchievements = const [],
    this.category,
    this.scheduledAlarmsCount = 0,
    this.goalSet = false,
    this.questAdvanced = false,
    this.questMessage,
    this.errorMessage,
  });

  Tracker? get createdTracker => createdTrackers.isNotEmpty ? createdTrackers.first : null;
  Tracker? get loggedTracker => loggedTrackers.isNotEmpty ? loggedTrackers.first : null;
}

class AgentExecutor {
  /// Intelligently parses natural-language strings ("2 hours", "90 mins", "1h 30m", "45s", "02:00:00")
  /// or numbers into total SECONDS for FlexiTrack duration fields and goals.
  static int parseDurationToSeconds(dynamic val, {String? unitHint}) {
    if (val == null) return 0;
    if (val is int && val > 3600 && (unitHint == null || unitHint.toLowerCase().contains('s'))) {
      // Already total seconds (> 1 hour)
      return val;
    }

    final str = val.toString().trim().toLowerCase();
    if (str.isEmpty) return 0;

    // 1. Colon format: HH:mm:ss or mm:ss
    if (str.contains(':')) {
      final parts = str.split(':').map((p) => int.tryParse(p.trim()) ?? 0).toList();
      if (parts.length == 3) {
        return (parts[0] * 3600) + (parts[1] * 60) + parts[2];
      } else if (parts.length == 2) {
        // e.g. "02:00" could be 2 hrs or 2 mins. If parts[0] <= 12 and parts[1] == 0, treat as hours
        if (parts[0] <= 12 && parts[1] == 0) {
          return parts[0] * 3600;
        }
        return (parts[0] * 60) + parts[1];
      }
    }

    // 2. Regex for hours, minutes, seconds combinations
    int totalSecs = 0;
    bool matchedAny = false;

    final hourMatch = RegExp(r'(\d+(?:\.\d+)?)\s*(?:hours|hour|hrs|hr|h\b)').firstMatch(str);
    if (hourMatch != null) {
      final hours = double.tryParse(hourMatch.group(1)!) ?? 0;
      totalSecs += (hours * 3600).round();
      matchedAny = true;
    }

    final minMatch = RegExp(r'(\d+(?:\.\d+)?)\s*(?:minutes|minute|mins|min|m\b)').firstMatch(str);
    if (minMatch != null) {
      final mins = double.tryParse(minMatch.group(1)!) ?? 0;
      totalSecs += (mins * 60).round();
      matchedAny = true;
    }

    final secMatch = RegExp(r'(\d+(?:\.\d+)?)\s*(?:seconds|second|secs|sec|s\b)').firstMatch(str);
    if (secMatch != null) {
      final secs = double.tryParse(secMatch.group(1)!) ?? 0;
      totalSecs += secs.round();
      matchedAny = true;
    }

    if (matchedAny) {
      return totalSecs;
    }

    // 3. Pure numeric value
    final numVal = double.tryParse(str);
    if (numVal != null) {
      final hint = unitHint?.toLowerCase() ?? '';
      if (hint.contains('hour') || hint == 'h' || hint == 'hr' || hint == 'hrs') {
        return (numVal * 3600).round();
      }
      if (hint.contains('sec') || hint == 's') {
        return numVal.round();
      }
      if (hint.contains('min') || hint == 'm') {
        return (numVal * 60).round();
      }

      // Context heuristics when no unit is specified:
      if (numVal <= 12) {
        // Habit tracking duration with small integer (e.g. 1, 2, 3 hours of working out/reading/fasting)
        return (numVal * 3600).round();
      } else if (numVal <= 300) {
        // e.g. 15, 30, 45, 60, 90, 120 minutes
        return (numVal * 60).round();
      } else {
        // Already in seconds (e.g. 3600, 7200)
        return numVal.round();
      }
    }

    return 0;
  }

  /// Converts duration in seconds to a human-readable display string.
  static String formatDurationSeconds(int seconds) {
    if (seconds <= 0) return '0s';
    final h = seconds ~/ 3600;
    final m = (seconds % 3600) ~/ 60;
    final s = seconds % 60;
    if (h > 0 && m > 0) return '${h}h ${m}m';
    if (h > 0) return '${h}h';
    if (m > 0 && s > 0) return '${m}m ${s}s';
    if (m > 0) return '${m}m';
    return '${s}s';
  }

  /// Finds a matching tracker using exact, contains, or word token matching.
  static Tracker? findMatchingTracker(String search, AppState appState) {
    if (search.isEmpty) return null;
    final normSearch = search.trim().toLowerCase();

    // 1. Exact match
    for (final t in appState.trackers) {
      if (t.name.trim().toLowerCase() == normSearch) {
        return t;
      }
    }

    // 2. Contains match (minimum 3 characters)
    if (normSearch.length >= 3) {
      for (final t in appState.trackers) {
        final tName = t.name.trim().toLowerCase();
        if (tName.contains(normSearch) || normSearch.contains(tName)) {
          return t;
        }
      }
    }

    // 3. Token match across words
    final tokens = normSearch.split(' ').where((w) => w.length >= 3);
    for (final token in tokens) {
      for (final t in appState.trackers) {
        if (t.name.trim().toLowerCase().contains(token)) {
          return t;
        }
      }
    }

    return null;
  }

  /// Atomically executes all features defined in an [AgentActionPlan].
  static Future<AgentExecutionResult> executePlan({
    required AgentActionPlan plan,
    required AppState appState,
  }) async {
    try {
      await AgentSettingsService.instance.init();

      // ── Handle Tracker Deletion (Permission Protected) ───────────────
      if (plan.hasDeleteTracker && !plan.hasTracker && !plan.hasEntryLog) {
        if (!AgentSettingsService.instance.canDeleteTrackers) {
          return AgentExecutionResult(
            success: false,
            errorMessage: 'Cannot delete tracker: "Delete Trackers" permission is disabled by user in Agent Settings.',
          );
        }
        final targetName = (plan.deleteTrackerPayload!['tracker_name'] ?? plan.deleteTrackerPayload!['name'] ?? '').toString().trim();
        final match = findMatchingTracker(targetName, appState);
        if (match == null) {
          return AgentExecutionResult(
            success: false,
            errorMessage: 'Could not find tracker "$targetName" to delete.',
          );
        }
        await appState.deleteTracker(match.id);
        plan.isApplied = true;
        return AgentExecutionResult(
          success: true,
          errorMessage: null,
        );
      }

      // ── Handle Tracker Duplication (Permission Protected) ────────────
      if (plan.hasDuplicateTracker && !plan.hasTracker && !plan.hasEntryLog) {
        if (!AgentSettingsService.instance.canDuplicateTrackers) {
          return AgentExecutionResult(
            success: false,
            errorMessage: 'Cannot duplicate tracker: "Duplicate Trackers" permission is disabled by user in Agent Settings.',
          );
        }
        final targetName = (plan.duplicateTrackerPayload!['tracker_name'] ?? plan.duplicateTrackerPayload!['name'] ?? '').toString().trim();
        final match = findMatchingTracker(targetName, appState);
        if (match == null) {
          return AgentExecutionResult(
            success: false,
            errorMessage: 'Could not find tracker "$targetName" to duplicate.',
          );
        }
        await appState.copyTracker(match);
        plan.isApplied = true;
        return AgentExecutionResult(
          success: true,
          errorMessage: null,
        );
      }

      // ── Handle Tracker Edit (Permission Protected) ───────────────────
      if (plan.hasEditTracker && !plan.hasTracker && !plan.hasEntryLog) {
        if (!AgentSettingsService.instance.canEditTrackers) {
          return AgentExecutionResult(
            success: false,
            errorMessage: 'Cannot edit tracker: "Edit Trackers" permission is disabled by user in Agent Settings.',
          );
        }
        final targetName = (plan.editTrackerPayload!['tracker_name'] ?? plan.editTrackerPayload!['name'] ?? '').toString().trim();
        final match = findMatchingTracker(targetName, appState);
        if (match == null) {
          return AgentExecutionResult(
            success: false,
            errorMessage: 'Could not find tracker "$targetName" to edit.',
          );
        }
        final newName = (plan.editTrackerPayload!['new_name'] ?? plan.editTrackerPayload!['name'] ?? match.name).toString();
        final newDesc = (plan.editTrackerPayload!['description'] ?? match.description).toString();
        final updated = match.copyWith(
          name: newName,
          description: newDesc,
        );
        await appState.updateTracker(updated);
        plan.isApplied = true;
        return AgentExecutionResult(
          success: true,
          errorMessage: null,
        );
      }

      // 1. Standalone Log Entry Action (Supports Multiple Trackers Simultaneously)
      if (plan.hasEntryLog && !plan.hasTracker) {
        final List<Tracker> loggedTrackers = [];
        final List<TrackerAchievement> unlockedAchievements = [];
        final List<String> errorMessages = [];

        final prevActiveDays = appState.totalActiveLoggedDays;

        for (final logData in plan.entryLogs) {
          final trackerName = (logData['tracker_name'] ?? logData['tracker'] ?? '').toString().trim();
          final rawValues = logData['values'] ?? logData['data'] ?? {};
          final values = Map<String, dynamic>.from(rawValues is Map ? rawValues : {});

          if (values.isEmpty) {
            errorMessages.add('Entry for "$trackerName" contained no data.');
            continue;
          }

          if (trackerName.isEmpty) {
            errorMessages.add('Target tracker name was not specified in entry.');
            continue;
          }

          // Strict & smart matching (NO random fallback to arbitrary first tracker!)
          Tracker? match;
          final normSearch = trackerName.toLowerCase();

          // 1. Exact match
          for (final t in appState.trackers) {
            if (t.name.trim().toLowerCase() == normSearch) {
              match = t;
              break;
            }
          }

          // 2. Contains match (minimum 3 characters to avoid false positives)
          if (match == null && normSearch.length >= 3) {
            for (final t in appState.trackers) {
              final tName = t.name.trim().toLowerCase();
              if (tName.contains(normSearch) || normSearch.contains(tName)) {
                match = t;
                break;
              }
            }
          }

          // 3. Token match across words (e.g. "Daily Workout" matches "Workout")
          if (match == null) {
            final tokens = normSearch.split(' ').where((w) => w.length >= 3);
            for (final token in tokens) {
              for (final t in appState.trackers) {
                if (t.name.trim().toLowerCase().contains(token)) {
                  match = t;
                  break;
                }
              }
              if (match != null) break;
            }
          }

          if (match == null) {
            errorMessages.add('Could not find tracker matching "$trackerName".');
            continue;
          }

          // Intelligent Field Mapping & Robust Type Coercion
          final mappedValues = <String, dynamic>{};
          values.forEach((key, val) {
            final cleanKey = key.trim().toLowerCase().replaceAll(' ', '_');
            TrackerField? targetField;

            for (final f in match!.fields) {
              final fId = f.id.trim().toLowerCase();
              final fLabel = f.label.trim().toLowerCase().replaceAll(' ', '_');
              if (fId == cleanKey || fLabel == cleanKey) {
                targetField = f;
                break;
              }
            }

            if (targetField != null) {
              if (targetField.type == TrackerFieldType.number || targetField.type == TrackerFieldType.slider) {
                final numVal = num.tryParse(val.toString()) ?? (val is num ? val : 0);
                mappedValues[targetField.id] = numVal;
              } else if (targetField.type == TrackerFieldType.boolean) {
                mappedValues[targetField.id] = (val == true || val == 1 || val == 'true' || val == 'done' || val == 'yes');
              } else if (targetField.type == TrackerFieldType.duration) {
                final seconds = parseDurationToSeconds(val, unitHint: targetField.unit);
                mappedValues[targetField.id] = seconds;
              } else {
                mappedValues[targetField.id] = val.toString();
              }
            } else {
              // Check if original key already matches an existing field ID
              final exactField = match.fields.cast<TrackerField?>().firstWhere(
                (f) => f?.id == key,
                orElse: () => null,
              );
              if (exactField != null) {
                if (exactField.type == TrackerFieldType.duration) {
                  mappedValues[key] = parseDurationToSeconds(val, unitHint: exactField.unit);
                } else if (exactField.type == TrackerFieldType.number || exactField.type == TrackerFieldType.slider) {
                  mappedValues[key] = num.tryParse(val.toString()) ?? (val is num ? val : 0);
                } else if (exactField.type == TrackerFieldType.boolean) {
                  mappedValues[key] = (val == true || val == 1 || val == 'true' || val == 'done' || val == 'yes');
                } else {
                  mappedValues[key] = val;
                }
              } else if (match.fields.length == 1) {
                // Map to first compatible field if only 1 field exists
                final singleField = match.fields.first;
                if (singleField.type == TrackerFieldType.duration) {
                  mappedValues[singleField.id] = parseDurationToSeconds(val, unitHint: singleField.unit);
                } else if (singleField.type == TrackerFieldType.number || singleField.type == TrackerFieldType.slider) {
                  mappedValues[singleField.id] = num.tryParse(val.toString()) ?? (val is num ? val : 0);
                } else if (singleField.type == TrackerFieldType.boolean) {
                  mappedValues[singleField.id] = (val == true || val == 1 || val == 'true' || val == 'done' || val == 'yes');
                } else {
                  mappedValues[singleField.id] = val.toString();
                }
              }
            }
          });

          if (mappedValues.isEmpty) {
            errorMessages.add('Values provided did not match any fields in "${match.name}".');
            continue;
          }

          final achievements = await appState.logDailyEntry(match.id, mappedValues);
          unlockedAchievements.addAll(achievements);
          loggedTrackers.add(match);
        }

        if (loggedTrackers.isEmpty) {
          return AgentExecutionResult(
            success: false,
            errorMessage: errorMessages.isNotEmpty
                ? errorMessages.join('\n')
                : 'Failed to record habit entries.',
          );
        }

        // Gamified Quest Progression calculation in sync with AI Agent
        final newActiveDays = appState.totalActiveLoggedDays;
        final isBlossom = appState.activeTheme == 'blossom';
        final totalDays = newActiveDays;
        final stage = totalDays == 0 ? 1 : ((totalDays - 1) ~/ 7) + 1;
        final daysInStage = totalDays == 0 ? 0 : ((totalDays - 1) % 7) + 1;
        final questAdvanced = newActiveDays > prevActiveDays;

        final questMsg = isBlossom
            ? (questAdvanced
                ? '🌸 Blossom Quest Advanced! Flower $daysInStage/7 Bloomed! (Stage $stage, $totalDays Active Days)'
                : '🌸 Blossom Quest • Stage $stage: Flower $daysInStage/7 Bloomed! ($totalDays Active Days)')
            : (questAdvanced
                ? '🚀 Galaxy Quest Advanced! Planet $daysInStage/7 Unlocked! (Stage $stage, $totalDays Active Days)'
                : '🚀 Galaxy Quest • Stage $stage: Planet $daysInStage/7 Unlocked! ($totalDays Active Days)');

        plan.isApplied = true;

        return AgentExecutionResult(
          success: true,
          loggedTrackers: loggedTrackers,
          unlockedAchievements: unlockedAchievements,
          questAdvanced: questAdvanced,
          questMessage: questMsg,
        );
      }

      if (!plan.hasTracker) {
        return AgentExecutionResult(
          success: false,
          errorMessage: 'No tracker schema found in the action plan.',
        );
      }

      // 2. Resolve or Create Customized Category
      Category? resolvedCategory;
      String? categoryId;

      if (plan.categoryPayload != null) {
        final catId = plan.categoryPayload!['id']?.toString();
        final categoryName = plan.categoryName?.trim();

        // Check if an existing category was specified by ID
        if (catId != null && catId.isNotEmpty) {
          final existing = appState.categories.cast<Category?>().firstWhere(
            (c) => c!.id == catId,
            orElse: () => null,
          );
          if (existing != null) {
            resolvedCategory = existing;
            categoryId = existing.id;
          }
        }

        // If not found by ID, match by name or create custom category
        if (categoryId == null && categoryName != null && categoryName.isNotEmpty) {
          final existing = appState.categories.cast<Category?>().firstWhere(
            (c) => c!.name.trim().toLowerCase() == categoryName.toLowerCase(),
            orElse: () => null,
          );

          if (existing != null) {
            resolvedCategory = existing;
            categoryId = existing.id;
          } else {
            // Auto-create custom category for user
            final icon = plan.categoryPayload?['icon']?.toString() ?? 'category';
            final color = plan.categoryPayload?['color']?.toString() ?? '#7C4DFF';
            try {
              resolvedCategory = await appState.addCategory(categoryName, icon, color);
              categoryId = resolvedCategory.id;
              developer.log('Created custom category: $categoryName ($categoryId)', name: 'AgentExecutor');
            } catch (e) {
              developer.log('Error creating category: $e', name: 'AgentExecutor');
            }
          }
        }
      }

      // 3. Insert All Trackers into SQLite & AppState
      final List<Tracker> createdTrackers = [];
      int totalScheduledAlarms = 0;
      bool anyGoalSet = false;

      final trackersToBuild = plan.trackersList.isNotEmpty
          ? plan.trackersList
          : [plan.trackerPayload!];

      for (int i = 0; i < trackersToBuild.length; i++) {
        final trackerData = trackersToBuild[i];
        final trackerName = (trackerData['name'] ?? trackerData['title'] ?? 'Custom Tracker').toString();
        final trackerDesc = (trackerData['description'] ?? '').toString();
        final fields = plan.parseTrackerFields(i);

        if (fields.isEmpty) continue;

        var createdTracker = await appState.addTracker(
          name: trackerName,
          description: trackerDesc,
          fields: fields,
          categoryId: categoryId,
        );

        // Apply Schedule / Notification Routine if present
        final routineData = trackerData['notification_routine'] is Map<String, dynamic>
            ? trackerData['notification_routine'] as Map<String, dynamic>
            : (i == 0 && plan.hasRoutine ? plan.routinePayload : null);

        if (routineData != null) {
          final routineJson = jsonEncode(routineData);
          final customMsg = routineData['message']?.toString();

          final updatedWithRoutine = Tracker(
            id: createdTracker.id,
            name: createdTracker.name,
            description: createdTracker.description,
            fields: createdTracker.fields,
            notificationRoutine: routineJson,
            notificationsEnabled: true,
            categoryId: createdTracker.categoryId,
            pinned: createdTracker.pinned,
            notificationType: createdTracker.notificationType,
            customMsgText: customMsg,
            scheduledTime: createdTracker.scheduledTime,
            sharableId: createdTracker.sharableId,
            routinesGenerated: createdTracker.routinesGenerated,
            freeRoutinesGenerated: createdTracker.freeRoutinesGenerated,
            createdAt: createdTracker.createdAt,
            isCore: trackerData['is_core'] == true,
            frequencyType: trackerData['frequency_type']?.toString() ?? 'daily',
            targetLogsPerPeriod: (trackerData['target_logs_per_period'] as num?)?.toInt() ?? 1,
          );

          await DatabaseService.instance.updateTracker(updatedWithRoutine);
          final alarms = await NotificationService().syncTrackerNotifications(
            updatedWithRoutine,
            isPro: appState.isPro,
          );
          totalScheduledAlarms += alarms;
          createdTracker = updatedWithRoutine;
        }

        // Apply Milestone Goal if present
        final goalData = trackerData['goal'] is Map<String, dynamic>
            ? trackerData['goal'] as Map<String, dynamic>
            : (i == 0 && plan.hasGoal ? plan.goalPayload : null);

        if (goalData != null) {
          final goalMode = goalData['goal_mode']?.toString() ?? 'log_count';
          final targetFieldId = goalData['target_field_id']?.toString();
          var endGoal = (goalData['end_goal'] as num?)?.toDouble() ?? 10.0;
          var startGoal = (goalData['start_goal'] as num?)?.toDouble() ?? 0.0;
          final activityType = goalData['activity_type']?.toString() ?? 'general';
          final finalTimeDays = (goalData['final_time_days'] as num?)?.toInt() ?? 30;

          // Detect if target field is a duration type and parse duration values into SECONDS
          if (targetFieldId != null) {
            TrackerField? matchingField;
            for (final f in createdTracker.fields) {
              if (f.id == targetFieldId) {
                matchingField = f;
                break;
              }
            }
            if (matchingField != null && matchingField.type == TrackerFieldType.duration) {
              if (goalData['end_goal'] != null) {
                final secs = parseDurationToSeconds(goalData['end_goal'], unitHint: matchingField.unit);
                if (secs > 0) endGoal = secs.toDouble();
              }
              if (goalData['start_goal'] != null) {
                final secs = parseDurationToSeconds(goalData['start_goal'], unitHint: matchingField.unit);
                if (secs > 0) startGoal = secs.toDouble();
              }
            }
          }

          await appState.setTrackerGoal(
            createdTracker.id,
            targetFieldId,
            goalMode,
            endGoal,
            startGoal,
            activityType,
            finalTimeDays,
          );
          anyGoalSet = true;
        }

        createdTrackers.add(createdTracker);
      }

      if (createdTrackers.isEmpty) {
        return AgentExecutionResult(
          success: false,
          errorMessage: 'Tracker schema contained no valid fields.',
        );
      }

      // Refresh global app state cache
      await appState.fetchData();
      plan.isApplied = true;

      return AgentExecutionResult(
        success: true,
        createdTrackers: createdTrackers,
        category: resolvedCategory,
        scheduledAlarmsCount: totalScheduledAlarms,
        goalSet: anyGoalSet,
      );
    } catch (e) {
      developer.log('AgentExecutor failed: $e', name: 'AgentExecutor');
      return AgentExecutionResult(
        success: false,
        errorMessage: e.toString(),
      );
    }
  }
}
