import 'dart:convert';
import 'package:uuid/uuid.dart';
export 'tracker_achievement.dart';

enum TrackerFieldType {
  text,
  number,
  boolean,
  slider,
  list, // Multi-choice/Dropdown
  photo,
  duration, // Timer/Stopwatch
  location,
}

class TrackerField {
  final String id;
  final String label;
  final TrackerFieldType type;
  final String? unit;
  final List<String>? options; // For list type
  final Map<String, dynamic>? validationRules;
  
  // Advanced Metadata
  final double? minValue;
  final double? maxValue;
  final double? step;
  final bool? cloudBackupEnabled;

  TrackerField({
    required this.id,
    required this.label,
    required this.type,
    this.unit,
    this.options,
    this.validationRules,
    this.minValue,
    this.maxValue,
    this.step,
    this.cloudBackupEnabled,
  });

  factory TrackerField.fromMap(Map<String, dynamic> map) {
    // Robust key extraction as AI sometimes varies field names
    final String label = (map['label'] ?? map['task'] ?? map['metric'] ?? 'Unnamed Metric').toString();
    final String rawType = (map['type'] ?? map['data_type'] ?? 'text').toString().toLowerCase();

    // Map AI names to internal Enum names
    final type = Tracker._mapLegacyType(rawType);

    // Advanced fallbacks for new UI types (slider, list, timer)
    final double? parsedMin = double.tryParse(map['min_value']?.toString() ?? map['minValue']?.toString() ?? '');
    final double? parsedMax = double.tryParse(map['max_value']?.toString() ?? map['maxValue']?.toString() ?? '');
    final double? parsedStep = double.tryParse(map['step']?.toString() ?? '');
    
    // If it's a slider, guarantee values to prevent UI crash
    double? finalMin = parsedMin;
    double? finalMax = parsedMax;
    double? finalStep = parsedStep;
    
    if (type == TrackerFieldType.slider) {
      finalMin ??= 0.0;
      finalMax ??= 10.0;
      finalStep ??= 1.0;
    }

    final List<String>? options = map['options'] is List 
        ? List<String>.from(map['options']) 
        : (type == TrackerFieldType.list ? ['Yes', 'No'] : null);

    return TrackerField(
      id: (map['id'] ?? map['field_id'] ?? label.toLowerCase().replaceAll(' ', '_')).toString(),
      label: label,
      type: type,
      unit: map['unit']?.toString(),
      options: options,
      validationRules: map['validation_rules'] is Map<String, dynamic> ? map['validation_rules'] : null,
      minValue: finalMin,
      maxValue: finalMax,
      step: finalStep,
      cloudBackupEnabled: map['cloud_backup_enabled'] == 1 || map['cloud_backup_enabled'] == true,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'label': label,
      'type': type.name,
      'unit': unit,
      'options': options,
      'validation_rules': validationRules,
      'min_value': minValue,
      'max_value': maxValue,
      'step': step,
      'cloud_backup_enabled': cloudBackupEnabled ?? false,
    };
  }
}


class Category {
  final String id;
  final String? userId;
  final String name;
  final String icon;
  final String color;
  final bool isDeleted;
  final DateTime createdAt;

  Category({
    required this.id,
    this.userId,
    required this.name,
    required this.icon,
    required this.color,
    this.isDeleted = false,
    required this.createdAt,
  });

  factory Category.fromMap(Map<String, dynamic> map) {
    String icon = map['icon'] ?? '';
    String color = map['color'] ?? '';

    // Backward compatibility for old emoji-based categories
    if (icon.isEmpty && map['emoji'] != null) {
      final emoji = map['emoji'].toString();
      switch (emoji) {
        case '🍀':
          icon = 'health';
          color = '#4CAF50';
          break;
        case '💰':
          icon = 'finance';
          color = '#85bb65';
          break;
        case '🎯':
          icon = 'productivity';
          color = '#2196F3';
          break;
        case '💪':
          icon = 'fitness';
          color = '#FF9800';
          break;
        case '🎨':
          icon = 'hobbies';
          color = '#9C27B0';
          break;
        default:
          icon = 'other';
          color = '#9E9E9E';
      }
    }

    if (icon.isEmpty) icon = 'other';
    if (color.isEmpty) color = '#9E9E9E';

    return Category(
      id: map['id'],
      userId: map['user_id'] ?? map['userId'],
      name: map['name'] ?? '',
      icon: icon,
      color: color,
      isDeleted: map['is_deleted'] == 1 || map['is_deleted'] == true,
      createdAt: DateTime.parse(map['created_at'] ?? DateTime.now().toIso8601String()),
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'user_id': userId,
      'name': name,
      'icon': icon,
      'color': color,
      'is_deleted': isDeleted ? 1 : 0,
      'created_at': createdAt.toIso8601String(),
    };
  }
}

class Tracker {
  final String id;
  final String name; 
  final String description;
  final List<TrackerField> fields;
  final String? notificationRoutine;
  final bool notificationsEnabled;
  final String? categoryId;
  final bool pinned;
  final int notificationType;
  final String? customMsgText;
  final String? scheduledTime;
  final String? sharableId;
  final int routinesGenerated;
  final int freeRoutinesGenerated;
  final DateTime createdAt;

  // ── Gamification ──────────────────────────────────────────────
  /// Whether this tracker is a Core (high-priority) tracker.
  /// Core trackers feed into the daily/weekly progress rings.
  final bool isCore;

  /// 'daily' or 'weekly' — defines the scheduling period.
  final String frequencyType;

  /// Number of times the user intends to log per period.
  /// e.g. 3 for "3x per week", 1 for "once per day".
  final int targetLogsPerPeriod;

  /// Timestamp of the most recent entry for this tracker (denormalised).
  final DateTime? lastLoggedAt;

  // ── Dynamic Goal & Achievement Engine ──────────────────────────
  final String? targetFieldId;
  final String goalMode; // 'log_count', 'accumulated_sum', 'target_value'
  final double? endGoal;
  final double? startGoal;
  final String activityType; // 'general', 'weight', 'muscle', 'finance'
  final int? finalTimeDays;
  final int currentStreak;
  final int maxStreak;
  final int totalLogs;
  final DateTime? goalSetAt;
  final List<TrackerGoal> activeGoals;

  Tracker({
    required this.id,
    required this.name,
    this.description = '',
    required this.fields,
    this.notificationRoutine,
    required this.notificationsEnabled,
    this.categoryId,
    required this.pinned,
    this.notificationType = 0,
    this.customMsgText,
    this.scheduledTime,
    this.sharableId,
    this.routinesGenerated = 0,
    this.freeRoutinesGenerated = 0,
    required this.createdAt,
    this.isCore = false,
    this.frequencyType = 'daily',
    this.targetLogsPerPeriod = 1,
    this.lastLoggedAt,
    this.targetFieldId,
    this.goalMode = 'log_count',
    this.endGoal,
    this.startGoal,
    this.activityType = 'general',
    this.finalTimeDays,
    this.currentStreak = 0,
    this.maxStreak = 0,
    this.totalLogs = 0,
    this.goalSetAt,
    this.activeGoals = const [],
  });

  /// Returns true if this tracker has any active goals configured.
  bool get hasGoal => activeGoals.isNotEmpty;

  /// Reads from local SQLite map
  factory Tracker.fromMap(Map<String, dynamic> map) {
    final parsedActiveGoals = map['active_goals'] != null 
        ? (map['active_goals'] as List).map((g) => TrackerGoal.fromMap(Map<String, dynamic>.from(g))).toList()
        : <TrackerGoal>[];

    // Fallback: ONLY if active_goals key was not provided at all, and legacy end_goal is present
    if (!map.containsKey('active_goals') && map['end_goal'] != null && (map['end_goal'] as num) > 0) {
      final trackerId = map['id']?.toString() ?? '';
      final double endVal = (map['end_goal'] as num).toDouble();
      final double startVal = map['start_goal'] != null ? (map['start_goal'] as num).toDouble() : 0.0;
      final String? targetField = map['target_field_id']?.toString();
      final String mode = map['goal_mode']?.toString() ?? 'log_count';
      final String actType = map['activity_type']?.toString() ?? 'general';
      final int days = map['final_time_days'] != null ? (map['final_time_days'] as num).toInt() : 30;
      final DateTime setAt = map['goal_set_at'] != null 
          ? (DateTime.tryParse(map['goal_set_at'].toString()) ?? DateTime.now()) 
          : DateTime.now();

      parsedActiveGoals.add(TrackerGoal(
        id: '${trackerId}_fallback',
        trackerId: trackerId,
        targetFieldId: targetField,
        goalMode: mode,
        endGoal: endVal,
        startGoal: startVal,
        activityType: actType,
        finalTimeDays: days,
        goalSetAt: setAt,
      ));
    }

    final TrackerGoal? primaryGoal = parsedActiveGoals.isNotEmpty ? parsedActiveGoals.first : null;

    return Tracker(
      id: map['id'],
      name: map['name'] ?? '',
      description: map['description'] ?? '',
      fields: _parseSchemaSafely(map['schema']),
      notificationRoutine: map['notification_routine'],
      notificationsEnabled: map['notifications_enabled'] is bool
          ? map['notifications_enabled']
          : map['notifications_enabled'] == 1,
      categoryId: map['category_id']?.toString(),
      pinned: map['pinned'] is bool ? map['pinned'] : map['pinned'] == 1,
      notificationType: map['notification_type'] ?? 0,
      customMsgText: map['custom_msg_text'],
      scheduledTime: map['scheduled_time'],
      sharableId: map['sharable_id'],
      routinesGenerated: map['routines_generated'] ?? 0,
      freeRoutinesGenerated: map['free_routines_generated'] ?? 0,
      createdAt: DateTime.parse(map['created_at'] ?? DateTime.now().toIso8601String()),
      isCore: map['is_core'] is bool ? map['is_core'] : (map['is_core'] == 1),
      frequencyType: map['frequency_type'] ?? 'daily',
      targetLogsPerPeriod: map['target_logs_per_period'] ?? 1,
      lastLoggedAt: map['last_logged_at'] != null
          ? DateTime.tryParse(map['last_logged_at'])
          : null,
      targetFieldId: map['target_field_id']?.toString() ?? primaryGoal?.targetFieldId,
      goalMode: map['goal_mode']?.toString() ?? primaryGoal?.goalMode ?? 'log_count',
      endGoal: map['end_goal'] != null 
          ? (map['end_goal'] as num).toDouble() 
          : primaryGoal?.endGoal,
      startGoal: map['start_goal'] != null 
          ? (map['start_goal'] as num).toDouble() 
          : primaryGoal?.startGoal,
      activityType: map['activity_type']?.toString() ?? primaryGoal?.activityType ?? 'general',
      finalTimeDays: map['final_time_days'] != null 
          ? (map['final_time_days'] as num).toInt() 
          : primaryGoal?.finalTimeDays,
      currentStreak: (map['current_streak'] as num?)?.toInt() ?? 0,
      maxStreak: (map['max_streak'] as num?)?.toInt() ?? 0,
      totalLogs: (map['total_logs'] as num?)?.toInt() ?? 0,
      goalSetAt: map['goal_set_at'] != null 
          ? DateTime.tryParse(map['goal_set_at'].toString()) 
          : primaryGoal?.goalSetAt,
      activeGoals: parsedActiveGoals,
    );
  }

  static List<TrackerField> _parseSchemaSafely(dynamic rawSchema) {
    if (rawSchema == null) return [];
    try {
      dynamic decoded = rawSchema;
      if (rawSchema is String) {
        decoded = jsonDecode(rawSchema);
      }
      
      if (decoded is Map && decoded.containsKey('data_points')) {
        final List<dynamic> schemaData = decoded['data_points'] ?? [];
        return schemaData.map((f) {
          final Map<String, dynamic> map = f is Map ? Map<String, dynamic>.from(f) : {};
          return TrackerField.fromMap(map);
        }).toList();
      } else if (decoded is List) {
        return decoded.map((f) {
          final Map<String, dynamic> map = f is Map ? Map<String, dynamic>.from(f) : {};
          return TrackerField.fromMap(map);
        }).toList();
      }
    } catch (_) {
      // Fallback
    }
    return [];
  }

  static TrackerFieldType _mapLegacyType(String? legacyType) {
    final t = legacyType?.toLowerCase() ?? '';
    switch (t) {
      case 'number':
      case 'integer':
      case 'decimal':
        return TrackerFieldType.number;
      case 'boolean':
      case 'bool':
      case 'yes/no':
        return TrackerFieldType.boolean;
      case 'slider':
      case 'scale':
        return TrackerFieldType.slider;
      case 'duration':
      case 'time':
      case 'timer':
        return TrackerFieldType.duration;
      case 'photo':
      case 'image':
        return TrackerFieldType.photo;
      case 'list':
      case 'select':
      case 'options':
        return TrackerFieldType.list;
      case 'location':
        return TrackerFieldType.location;
      default:
        return TrackerFieldType.text;
    }
  }

  /// Maps to local SQLite columns
  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'name': name,
      'description': description,
      'schema': jsonEncode(fields.map((f) => f.toMap()).toList()),
      'notification_routine': notificationRoutine,
      'notifications_enabled': notificationsEnabled ? 1 : 0,
      'category_id': categoryId,
      'pinned': pinned ? 1 : 0,
      'notification_type': notificationType,
      'custom_msg_text': customMsgText,
      'scheduled_time': scheduledTime,
      'sharable_id': sharableId,
      'routines_generated': routinesGenerated,
      'free_routines_generated': freeRoutinesGenerated,
      'created_at': createdAt.toIso8601String(),
      'is_core': isCore ? 1 : 0,
      'frequency_type': frequencyType,
      'target_logs_per_period': targetLogsPerPeriod,
      'last_logged_at': lastLoggedAt?.toIso8601String(),
      'target_field_id': targetFieldId,
      'goal_mode': goalMode,
      'end_goal': endGoal,
      'start_goal': startGoal,
      'activity_type': activityType,
      'final_time_days': finalTimeDays,
      'current_streak': currentStreak,
      'max_streak': maxStreak,
      'total_logs': totalLogs,
      'goal_set_at': goalSetAt?.toIso8601String(),
    };
  }

  static bool _isValidUuid(String? uuidStr) {
    if (uuidStr == null || uuidStr.isEmpty) return false;
    return RegExp(r'^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$').hasMatch(uuidStr);
  }

  /// Maps to Supabase cloud columns
  Map<String, dynamic> toCloudMap(String userId) {
    return {
      'id': id,
      'user_id': userId,
      'title': name,
      'category_id': _isValidUuid(categoryId) ? categoryId : null,
      'ai_schema': {
        'description': description,
        'data_points': fields.map((f) => f.toMap()).toList(),
      },
      'free_routines_generated': freeRoutinesGenerated,
      'created_at': createdAt.toIso8601String(),
      'is_core': isCore,
      'frequency_type': frequencyType,
      'target_logs_per_period': targetLogsPerPeriod,
      'last_logged_at': lastLoggedAt?.toIso8601String(),
      // Notification fields — now cloud-synced so focus alerts survive reinstalls
      'notification_routine': notificationRoutine,
      'notifications_enabled': notificationsEnabled,
      'notification_type': notificationType,
      'scheduled_time': scheduledTime,
      'custom_msg_text': customMsgText,
      'target_field_id': targetFieldId,
      'goal_mode': goalMode,
      'end_goal': endGoal,
      'start_goal': startGoal,
      'activity_type': activityType,
      'final_time_days': finalTimeDays,
      'current_streak': currentStreak,
      'max_streak': maxStreak,
      'total_logs': totalLogs,
    };
  }

  Tracker copyWith({
    String? id,
    String? name,
    String? description,
    List<TrackerField>? fields,
    String? notificationRoutine,
    bool? notificationsEnabled,
    String? categoryId,
    bool? pinned,
    int? notificationType,
    String? customMsgText,
    String? scheduledTime,
    String? sharableId,
    int? routinesGenerated,
    int? freeRoutinesGenerated,
    DateTime? createdAt,
    bool? isCore,
    String? frequencyType,
    int? targetLogsPerPeriod,
    DateTime? lastLoggedAt,
    String? targetFieldId,
    String? goalMode,
    double? endGoal,
    double? startGoal,
    String? activityType,
    int? finalTimeDays,
    int? currentStreak,
    int? maxStreak,
    int? totalLogs,
    DateTime? goalSetAt,
    List<TrackerGoal>? activeGoals,
  }) {
    return Tracker(
      id: id ?? this.id,
      name: name ?? this.name,
      description: description ?? this.description,
      fields: fields ?? this.fields,
      notificationRoutine: notificationRoutine ?? this.notificationRoutine,
      notificationsEnabled: notificationsEnabled ?? this.notificationsEnabled,
      categoryId: categoryId ?? this.categoryId,
      pinned: pinned ?? this.pinned,
      notificationType: notificationType ?? this.notificationType,
      customMsgText: customMsgText ?? this.customMsgText,
      scheduledTime: scheduledTime ?? this.scheduledTime,
      sharableId: sharableId ?? this.sharableId,
      routinesGenerated: routinesGenerated ?? this.routinesGenerated,
      freeRoutinesGenerated: freeRoutinesGenerated ?? this.freeRoutinesGenerated,
      createdAt: createdAt ?? this.createdAt,
      isCore: isCore ?? this.isCore,
      frequencyType: frequencyType ?? this.frequencyType,
      targetLogsPerPeriod: targetLogsPerPeriod ?? this.targetLogsPerPeriod,
      lastLoggedAt: lastLoggedAt ?? this.lastLoggedAt,
      targetFieldId: targetFieldId ?? this.targetFieldId,
      goalMode: goalMode ?? this.goalMode,
      endGoal: endGoal ?? this.endGoal,
      startGoal: startGoal ?? this.startGoal,
      activityType: activityType ?? this.activityType,
      finalTimeDays: finalTimeDays ?? this.finalTimeDays,
      currentStreak: currentStreak ?? this.currentStreak,
      maxStreak: maxStreak ?? this.maxStreak,
      totalLogs: totalLogs ?? this.totalLogs,
      goalSetAt: goalSetAt ?? this.goalSetAt,
      activeGoals: activeGoals ?? this.activeGoals,
    );
  }

  /// Reads from Supabase cloud map
  factory Tracker.fromCloudMap(Map<String, dynamic> map) {
    final rawSchema = map['ai_schema'];
    String description = '';
    if (rawSchema is Map && rawSchema.containsKey('description')) {
      description = rawSchema['description']?.toString() ?? '';
    } else {
      description = (map['description'] ?? '').toString();
    }

    final String? rawCatId = map['category_id']?.toString();
    final bool validCatId = _isValidUuid(rawCatId);

    final parsedActiveGoals = map['active_goals'] != null 
        ? (map['active_goals'] as List).map((g) => TrackerGoal.fromCloudMap(g)).toList()
        : <TrackerGoal>[];

    // Fallback: ONLY if active_goals array is absent in cloud map, and end_goal is present on cloud tracker row
    if (!map.containsKey('active_goals') && map['end_goal'] != null && (map['end_goal'] as num) > 0) {
      final trackerId = (map['id'] ?? const Uuid().v4()).toString();
      final double endVal = (map['end_goal'] as num).toDouble();
      final double startVal = map['start_goal'] != null ? (map['start_goal'] as num).toDouble() : 0.0;
      final String? targetField = map['target_field_id']?.toString();
      final String mode = map['goal_mode']?.toString() ?? 'log_count';
      final String actType = map['activity_type']?.toString() ?? 'general';
      final int days = map['final_time_days'] != null ? (map['final_time_days'] as num).toInt() : 30;
      final DateTime setAt = map['goal_set_at'] != null 
          ? (DateTime.tryParse(map['goal_set_at'].toString()) ?? DateTime.now()) 
          : DateTime.now();

      parsedActiveGoals.add(TrackerGoal(
        id: '${trackerId}_fallback',
        trackerId: trackerId,
        targetFieldId: targetField,
        goalMode: mode,
        endGoal: endVal,
        startGoal: startVal,
        activityType: actType,
        finalTimeDays: days,
        goalSetAt: setAt,
      ));
    }

    final TrackerGoal? primaryGoal = parsedActiveGoals.isNotEmpty ? parsedActiveGoals.first : null;

    return Tracker(
      id: (map['id'] ?? const Uuid().v4()).toString(),
      name: (map['title'] ?? map['name'] ?? 'Unnamed Tracker').toString(),
      description: description,
      fields: _parseSchemaSafely(rawSchema),
      notificationRoutine: map['notification_routine']?.toString(),
      notificationsEnabled: map['notifications_enabled'] == true || map['notifications_enabled'] == 1,
      notificationType: (map['notification_type'] as int?) ?? 0,
      scheduledTime: map['scheduled_time']?.toString(),
      customMsgText: map['custom_msg_text']?.toString(),
      categoryId: validCatId ? rawCatId : null,
      pinned: false,
      freeRoutinesGenerated: map['free_routines_generated'] ?? 0,
      createdAt: DateTime.parse(
          map['created_at'] ?? DateTime.now().toIso8601String()),
      isCore: map['is_core'] == true || map['is_core'] == 1,
      frequencyType: map['frequency_type'] ?? 'daily',
      targetLogsPerPeriod: map['target_logs_per_period'] ?? 1,
      lastLoggedAt: map['last_logged_at'] != null
          ? DateTime.tryParse(map['last_logged_at'].toString())
          : null,
      targetFieldId: map['target_field_id']?.toString() ?? primaryGoal?.targetFieldId,
      goalMode: map['goal_mode']?.toString() ?? primaryGoal?.goalMode ?? 'log_count',
      endGoal: map['end_goal'] != null 
          ? (map['end_goal'] as num).toDouble() 
          : primaryGoal?.endGoal,
      startGoal: map['start_goal'] != null 
          ? (map['start_goal'] as num).toDouble() 
          : primaryGoal?.startGoal,
      activityType: map['activity_type']?.toString() ?? primaryGoal?.activityType ?? 'general',
      finalTimeDays: map['final_time_days'] != null 
          ? (map['final_time_days'] as num).toInt() 
          : primaryGoal?.finalTimeDays,
      currentStreak: (map['current_streak'] as num?)?.toInt() ?? 0,
      maxStreak: (map['max_streak'] as num?)?.toInt() ?? 0,
      totalLogs: (map['total_logs'] as num?)?.toInt() ?? 0,
      goalSetAt: map['goal_set_at'] != null 
          ? DateTime.tryParse(map['goal_set_at'].toString()) 
          : primaryGoal?.goalSetAt,
      activeGoals: parsedActiveGoals,
    );
  }
}

class Entry {
  final String id;
  final String trackerId;
  final Map<String, dynamic> values; 
  final DateTime createdAt;
  final DateTime? systemCreatedAt;

  Entry({
    required this.id,
    required this.trackerId,
    required this.values,
    required this.createdAt,
    this.systemCreatedAt,
  });

  DateTime get effectiveInputDate => createdAt;

  /// Reads from local SQLite map
  factory Entry.fromMap(Map<String, dynamic> map) {
    Map<String, dynamic> parsedValues = {};
    final rawData = map['data'];
    try {
      if (rawData is String) {
        parsedValues = jsonDecode(rawData);
      } else if (rawData is Map) {
        parsedValues = Map<String, dynamic>.from(rawData);
      }
    } catch (_) {}

    final rawSystemCreatedAt = map['system_created_at'];
    DateTime? sysCreatedAt;
    if (rawSystemCreatedAt != null) {
      sysCreatedAt = DateTime.tryParse(rawSystemCreatedAt.toString());
    }

    return Entry(
      id: map['id'],
      trackerId: map['tracker_id'],
      values: parsedValues,
      createdAt: DateTime.parse(map['created_at']),
      systemCreatedAt: sysCreatedAt ?? DateTime.parse(map['created_at']),
    );
  }

  /// Maps to Supabase entries cloud map (data JSONB)
  factory Entry.fromCloudMap(Map<String, dynamic> map) {
    Map<String, dynamic> parsedValues = {};
    final rawData = map['data'];
    try {
      if (rawData is Map) {
        parsedValues = Map<String, dynamic>.from(rawData);
      } else if (rawData is String) {
        parsedValues = jsonDecode(rawData);
      }
    } catch (_) {}

    final rawSystemCreatedAt = map['system_created_at'];
    DateTime? sysCreatedAt;
    if (rawSystemCreatedAt != null) {
      sysCreatedAt = DateTime.tryParse(rawSystemCreatedAt.toString());
    }

    final parsedCreatedAt = DateTime.parse(
        map['created_at'] ?? DateTime.now().toIso8601String());

    return Entry(
      id: (map['id'] ?? const Uuid().v4()).toString(),
      trackerId: (map['tracker_id'] ?? '').toString(),
      values: parsedValues,
      createdAt: parsedCreatedAt,
      systemCreatedAt: sysCreatedAt ?? parsedCreatedAt,
    );
  }

  /// Maps to local SQLite columns
  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'tracker_id': trackerId,
      'data': jsonEncode(values),
      'created_at': createdAt.toIso8601String(),
      'system_created_at': (systemCreatedAt ?? createdAt).toIso8601String(),
    };
  }

  /// Maps to Supabase entries cloud columns.
  Map<String, dynamic> toCloudMap() {
    return {
      'id': id,
      'tracker_id': trackerId,
      'data': values,
      'created_at': createdAt.toIso8601String(),
      'system_created_at': (systemCreatedAt ?? createdAt).toIso8601String(),
    };
  }
}

class TrackerAnalysis {
  final String id;
  final String trackerId;
  final String analysisData;
  final DateTime createdAt;

  TrackerAnalysis({
    required this.id,
    required this.trackerId,
    required this.analysisData,
    required this.createdAt,
  });

  factory TrackerAnalysis.fromMap(Map<String, dynamic> map) {
    return TrackerAnalysis(
      id: map['id'],
      trackerId: map['tracker_id'],
      analysisData: map['analysis_data'],
      createdAt: DateTime.parse(map['created_at']),
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'tracker_id': trackerId,
      'analysis_data': analysisData,
      'created_at': createdAt.toIso8601String(),
    };
  }
}

class TrackerGoal {
  final String id;
  final String trackerId;
  final String? targetFieldId; // null represents log consistency goal
  final String goalMode; // 'log_count', 'accumulated_sum', 'target_value'
  final double endGoal;
  final double startGoal;
  final String activityType; // 'general', 'weight', 'muscle', 'finance'
  final int finalTimeDays;
  final DateTime goalSetAt;

  TrackerGoal({
    required this.id,
    required this.trackerId,
    this.targetFieldId,
    required this.goalMode,
    required this.endGoal,
    this.startGoal = 0.0,
    this.activityType = 'general',
    required this.finalTimeDays,
    required this.goalSetAt,
  });

  factory TrackerGoal.fromMap(Map<String, dynamic> map) {
    return TrackerGoal(
      id: map['id'].toString(),
      trackerId: map['tracker_id'].toString(),
      targetFieldId: map['target_field_id']?.toString(),
      goalMode: map['goal_mode']?.toString() ?? 'log_count',
      endGoal: (map['end_goal'] as num).toDouble(),
      startGoal: map['start_goal'] != null ? (map['start_goal'] as num).toDouble() : 0.0,
      activityType: map['activity_type']?.toString() ?? 'general',
      finalTimeDays: (map['final_time_days'] as num).toInt(),
      goalSetAt: DateTime.parse(map['goal_set_at'] ?? DateTime.now().toIso8601String()),
    );
  }

  factory TrackerGoal.fromCloudMap(Map<String, dynamic> map) {
    return TrackerGoal.fromMap(map);
  }

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'tracker_id': trackerId,
      'target_field_id': targetFieldId,
      'goal_mode': goalMode,
      'end_goal': endGoal,
      'start_goal': startGoal,
      'activity_type': activityType,
      'final_time_days': finalTimeDays,
      'goal_set_at': goalSetAt.toIso8601String(),
    };
  }

  Map<String, dynamic> toCloudMap(String userId) {
    return toMap()..addAll({'user_id': userId});
  }
}
