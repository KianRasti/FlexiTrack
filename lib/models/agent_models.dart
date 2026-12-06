import 'models.dart';

/// Represents the two-part response from Felix:
/// 1. [userMessage] shown to the user in chat.
/// 2. [features] containing modular, decoupled sub-payloads for native features.
class AgentActionPlan {
  final String userMessage;
  final String? thoughtSummary;
  Map<String, dynamic>? categoryPayload;
  final List<Map<String, dynamic>> trackersList;
  final Map<String, dynamic>? routinePayload;
  final Map<String, dynamic>? goalPayload;
  final List<Map<String, dynamic>> entryLogs;
  final Map<String, dynamic>? editTrackerPayload;
  final Map<String, dynamic>? deleteTrackerPayload;
  final Map<String, dynamic>? duplicateTrackerPayload;
  final Map<String, dynamic>? analysisActionPayload;
  final Map<String, dynamic>? extractedMemory;
  final List<String>? suggestedReplies;
  final Map<String, dynamic> rawJson;

  bool isApplied;

  AgentActionPlan({
    required this.userMessage,
    this.thoughtSummary,
    this.categoryPayload,
    List<Map<String, dynamic>>? trackersList,
    Map<String, dynamic>? trackerPayload,
    this.routinePayload,
    this.goalPayload,
    List<Map<String, dynamic>>? entryLogs,
    Map<String, dynamic>? entryLogPayload,
    this.editTrackerPayload,
    this.deleteTrackerPayload,
    this.duplicateTrackerPayload,
    this.analysisActionPayload,
    this.extractedMemory,
    this.suggestedReplies,
    required this.rawJson,
    this.isApplied = false,
  })  : trackersList = trackersList != null && trackersList.isNotEmpty
            ? List<Map<String, dynamic>>.from(trackersList)
            : (trackerPayload != null ? [Map<String, dynamic>.from(trackerPayload)] : []),
        entryLogs = entryLogs != null && entryLogs.isNotEmpty
            ? List<Map<String, dynamic>>.from(entryLogs)
            : (entryLogPayload != null &&
                    (entryLogPayload['values'] != null ||
                        entryLogPayload['data'] != null ||
                        entryLogPayload['tracker_name'] != null)
                ? [Map<String, dynamic>.from(entryLogPayload)]
                : []);

  Map<String, dynamic>? get trackerPayload =>
      trackersList.isNotEmpty ? trackersList.first : null;

  Map<String, dynamic>? get entryLogPayload =>
      entryLogs.isNotEmpty ? entryLogs.first : null;

  bool get hasTracker => trackersList.isNotEmpty;
  bool get hasMultipleTrackers => trackersList.length > 1;
  bool get hasCategory => categoryPayload != null && categoryPayload!['name'] != null;
  String? get categoryName =>
      categoryPayload?['name']?.toString() ?? trackerPayload?['category_name']?.toString();

  bool get hasRoutine => routinePayload != null && routinePayload!['schedule'] != null;
  bool get hasGoal => goalPayload != null && goalPayload!['end_goal'] != null;
  bool get hasEntryLog => entryLogs.isNotEmpty;
  bool get hasMultipleEntryLogs => entryLogs.length > 1;
  bool get hasEditTracker =>
      editTrackerPayload != null && (editTrackerPayload!['tracker_name'] != null || editTrackerPayload!['name'] != null);
  bool get hasDeleteTracker =>
      deleteTrackerPayload != null && (deleteTrackerPayload!['tracker_name'] != null || deleteTrackerPayload!['name'] != null);
  bool get hasDuplicateTracker =>
      duplicateTrackerPayload != null && (duplicateTrackerPayload!['tracker_name'] != null || duplicateTrackerPayload!['name'] != null);
  bool get hasAnalysisAction =>
      analysisActionPayload != null &&
      (analysisActionPayload!['type'] != null ||
          analysisActionPayload!['time_range'] != null ||
          analysisActionPayload!['mode'] != null);
  bool get hasAnyAction =>
      hasTracker ||
      hasRoutine ||
      hasGoal ||
      hasEntryLog ||
      hasEditTracker ||
      hasDeleteTracker ||
      hasDuplicateTracker ||
      hasAnalysisAction;
  bool get hasSuggestedReplies => suggestedReplies != null && suggestedReplies!.isNotEmpty;
  bool get hasNewMemory => extractedMemory != null && extractedMemory!.isNotEmpty;

  void updateTracker(int index, Map<String, dynamic> updated) {
    if (index >= 0 && index < trackersList.length) {
      trackersList[index] = updated;
    }
  }

  void updateCategory(String name) {
    if (categoryPayload != null) {
      categoryPayload!['name'] = name;
    } else {
      categoryPayload = {'name': name};
    }
  }

  void setCategory({String? name, String? id, String? icon, String? color}) {
    if (name == null && id == null) {
      categoryPayload = null;
    } else {
      final map = <String, dynamic>{};
      if (name != null) map['name'] = name;
      if (id != null) map['id'] = id;
      if (icon != null) map['icon'] = icon;
      if (color != null) map['color'] = color;
      categoryPayload = map;
    }
  }

  factory AgentActionPlan.fromMap(Map<String, dynamic> map) {
    final userMessage = (map['user_message'] ?? map['message'] ?? map['text'] ?? '').toString();
    final thoughtSummary = map['thought_summary']?.toString();

    // Features container holds each decoupled feature sub-payload
    final features = map['features'] is Map<String, dynamic>
        ? map['features'] as Map<String, dynamic>
        : map['actions'] is Map<String, dynamic>
            ? map['actions'] as Map<String, dynamic>
            : <String, dynamic>{};

    final categoryMap = features['category'] is Map<String, dynamic>
        ? Map<String, dynamic>.from(features['category'])
        : map['category'] is Map<String, dynamic>
            ? Map<String, dynamic>.from(map['category'])
            : null;

    final List<Map<String, dynamic>> trackers = [];
    if (features['trackers'] is List) {
      trackers.addAll((features['trackers'] as List)
          .whereType<Map<String, dynamic>>()
          .map((e) => Map<String, dynamic>.from(e)));
    } else if (map['trackers'] is List) {
      trackers.addAll((map['trackers'] as List)
          .whereType<Map<String, dynamic>>()
          .map((e) => Map<String, dynamic>.from(e)));
    }

    if (trackers.isEmpty) {
      if (features['tracker'] is Map<String, dynamic>) {
        trackers.add(Map<String, dynamic>.from(features['tracker']));
      } else if (map['tracker'] is Map<String, dynamic>) {
        trackers.add(Map<String, dynamic>.from(map['tracker']));
      }
    }

    final routineMap = features['notification_routine'] is Map<String, dynamic>
        ? features['notification_routine'] as Map<String, dynamic>
        : features['schedule'] is Map<String, dynamic>
            ? features['schedule'] as Map<String, dynamic>
            : map['notification_routine'] is Map<String, dynamic>
                ? map['notification_routine'] as Map<String, dynamic>
                : null;

    final goalMap = features['goal'] is Map<String, dynamic>
        ? features['goal'] as Map<String, dynamic>
        : map['goal'] is Map<String, dynamic>
            ? map['goal'] as Map<String, dynamic>
            : null;

    final List<Map<String, dynamic>> parsedLogs = [];
    if (features['entry_logs'] is List) {
      parsedLogs.addAll((features['entry_logs'] as List)
          .whereType<Map<String, dynamic>>()
          .map((e) => Map<String, dynamic>.from(e)));
    } else if (map['entry_logs'] is List) {
      parsedLogs.addAll((map['entry_logs'] as List)
          .whereType<Map<String, dynamic>>()
          .map((e) => Map<String, dynamic>.from(e)));
    }

    if (parsedLogs.isEmpty) {
      final singleLog = features['entry_log'] is Map<String, dynamic>
          ? features['entry_log'] as Map<String, dynamic>
          : features['log'] is Map<String, dynamic>
              ? features['log'] as Map<String, dynamic>
              : map['entry_log'] is Map<String, dynamic>
                  ? map['entry_log'] as Map<String, dynamic>
                  : map['log'] is Map<String, dynamic>
                      ? map['log'] as Map<String, dynamic>
                      : null;
      if (singleLog != null) {
        parsedLogs.add(Map<String, dynamic>.from(singleLog));
      }
    }

    final editTrackerMap = features['edit_tracker'] is Map<String, dynamic>
        ? Map<String, dynamic>.from(features['edit_tracker'])
        : features['update_tracker'] is Map<String, dynamic>
            ? Map<String, dynamic>.from(features['update_tracker'])
            : map['edit_tracker'] is Map<String, dynamic>
                ? Map<String, dynamic>.from(map['edit_tracker'])
                : null;

    final deleteTrackerMap = features['delete_tracker'] is Map<String, dynamic>
        ? Map<String, dynamic>.from(features['delete_tracker'])
        : features['remove_tracker'] is Map<String, dynamic>
            ? Map<String, dynamic>.from(features['remove_tracker'])
            : map['delete_tracker'] is Map<String, dynamic>
                ? Map<String, dynamic>.from(map['delete_tracker'])
                : null;

    final duplicateTrackerMap = features['duplicate_tracker'] is Map<String, dynamic>
        ? Map<String, dynamic>.from(features['duplicate_tracker'])
        : features['clone_tracker'] is Map<String, dynamic>
            ? Map<String, dynamic>.from(features['clone_tracker'])
            : map['duplicate_tracker'] is Map<String, dynamic>
                ? Map<String, dynamic>.from(map['duplicate_tracker'])
                : null;

    final analysisActionMap = features['analysis_action'] is Map<String, dynamic>
        ? Map<String, dynamic>.from(features['analysis_action'])
        : features['analysis'] is Map<String, dynamic>
            ? Map<String, dynamic>.from(features['analysis'])
            : features['report'] is Map<String, dynamic>
                ? Map<String, dynamic>.from(features['report'])
                : map['analysis_action'] is Map<String, dynamic>
                    ? Map<String, dynamic>.from(map['analysis_action'])
                    : null;

    final extractedMem = map['extracted_memory'] is Map<String, dynamic>
        ? Map<String, dynamic>.from(map['extracted_memory'])
        : null;

    final replies = map['suggested_replies'] is List
        ? List<String>.from(map['suggested_replies'].map((e) => e.toString()))
        : null;

    return AgentActionPlan(
      userMessage: userMessage,
      thoughtSummary: thoughtSummary,
      categoryPayload: categoryMap,
      trackersList: trackers,
      routinePayload: routineMap,
      goalPayload: goalMap,
      entryLogs: parsedLogs,
      editTrackerPayload: editTrackerMap,
      deleteTrackerPayload: deleteTrackerMap,
      duplicateTrackerPayload: duplicateTrackerMap,
      analysisActionPayload: analysisActionMap,
      extractedMemory: extractedMem,
      suggestedReplies: replies,
      rawJson: map,
    );
  }

  /// Parses fields inside a tracker at [index] into domain [TrackerField] objects.
  List<TrackerField> parseTrackerFields([int index = 0]) {
    final tMap = index < trackersList.length ? trackersList[index] : trackerPayload;
    if (tMap == null) return [];
    final fieldsRaw = tMap['fields'] ?? tMap['data_points'];
    if (fieldsRaw is! List) return [];

    return fieldsRaw
        .whereType<Map<String, dynamic>>()
        .map((f) => TrackerField.fromMap(f))
        .toList();
  }
}

/// Represents a message turn in the Felix chat stream.
class AgentChatMessage {
  final String id;
  final String role; // 'user' or 'agent'
  final String content;
  final DateTime timestamp;
  final AgentActionPlan? actionPlan;
  final bool isError;
  final String? attachmentPath;
  final String? attachmentMimeType;

  final Map<String, dynamic>? analysisData;
  final String? analysisType; // 'daily' or 'period'
  final String? analysisRange; // '7d', '14d', '30d', '3m'
  final String? savedReportFileName;

  AgentChatMessage({
    required this.id,
    required this.role,
    required this.content,
    required this.timestamp,
    this.actionPlan,
    this.isError = false,
    this.attachmentPath,
    this.attachmentMimeType,
    this.analysisData,
    this.analysisType,
    this.analysisRange,
    this.savedReportFileName,
  });

  bool get isUser => role == 'user';
  bool get hasActionPlan => actionPlan != null && actionPlan!.hasAnyAction;
  bool get hasAttachment => attachmentPath != null && attachmentPath!.isNotEmpty;
  bool get hasAnalysisData => analysisData != null && analysisData!.isNotEmpty;
}
