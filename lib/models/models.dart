class Category {
  final String id;
  final String name;
  final String emoji;
  final DateTime createdAt;

  Category({
    required this.id,
    required this.name,
    required this.emoji,
    required this.createdAt,
  });

  factory Category.fromMap(Map<String, dynamic> map) {
    return Category(
      id: map['id'],
      name: map['name'],
      emoji: map['emoji'],
      createdAt: DateTime.parse(map['created_at']),
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'name': name,
      'emoji': emoji,
      'created_at': createdAt.toIso8601String(),
    };
  }
}

class Tracker {
  final String id;
  final String name;
  final String description;
  final String schema;
  final String? notificationRoutine;
  final bool notificationsEnabled;
  final String? categoryId;
  final bool pinned;
  final DateTime createdAt;

  Tracker({
    required this.id,
    required this.name,
    required this.description,
    required this.schema,
    this.notificationRoutine,
    required this.notificationsEnabled,
    this.categoryId,
    required this.pinned,
    required this.createdAt,
  });

  factory Tracker.fromMap(Map<String, dynamic> map) {
    return Tracker(
      id: map['id'],
      name: map['name'],
      description: map['description'] ?? '',
      schema: map['schema'],
      notificationRoutine: map['notification_routine'],
      notificationsEnabled: map['notifications_enabled'] == 1,
      categoryId: map['category_id'],
      pinned: map['pinned'] == 1,
      createdAt: DateTime.parse(map['created_at']),
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'name': name,
      'description': description,
      'schema': schema,
      'notification_routine': notificationRoutine,
      'notifications_enabled': notificationsEnabled ? 1 : 0,
      'category_id': categoryId,
      'pinned': pinned ? 1 : 0,
      'created_at': createdAt.toIso8601String(),
    };
  }
}

class Entry {
  final String id;
  final String trackerId;
  final String data;
  final DateTime createdAt;

  Entry({
    required this.id,
    required this.trackerId,
    required this.data,
    required this.createdAt,
  });

  factory Entry.fromMap(Map<String, dynamic> map) {
    return Entry(
      id: map['id'],
      trackerId: map['tracker_id'],
      data: map['data'],
      createdAt: DateTime.parse(map['created_at']),
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'tracker_id': trackerId,
      'data': data,
      'created_at': createdAt.toIso8601String(),
    };
  }
}
