enum SyncOperation {
  create,
  update,
  delete
}

enum SyncEntityType {
  tracker,
  entry,
  category
}

class SyncQueueItem {
  final String id;
  final SyncEntityType entityType;
  final String entityId;
  final SyncOperation operation;
  final Map<String, dynamic> payload;
  final DateTime createdAt;
  final int retryCount;

  SyncQueueItem({
    required this.id,
    required this.entityType,
    required this.entityId,
    required this.operation,
    required this.payload,
    required this.createdAt,
    this.retryCount = 0,
  });

  factory SyncQueueItem.fromMap(Map<String, dynamic> map) {
    return SyncQueueItem(
      id: map['id'],
      entityType: SyncEntityType.values.firstWhere((e) => e.name == map['entity_type']),
      entityId: map['entity_id'],
      operation: SyncOperation.values.firstWhere((e) => e.name == map['operation']),
      payload: map['payload'] is String ? Map<String, dynamic>.from(map['payload']) : map['payload'],
      createdAt: DateTime.parse(map['created_at']),
      retryCount: map['retry_count'] ?? 0,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'entity_type': entityType.name,
      'entity_id': entityId,
      'operation': operation.name,
      'payload': payload, // Will be encoded to JSON by SQLite handler
      'created_at': createdAt.toIso8601String(),
      'retry_count': retryCount,
    };
  }
}
