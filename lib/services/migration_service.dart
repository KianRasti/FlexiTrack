import 'dart:convert';
import 'database_service.dart';

class MigrationService {
  static final MigrationService _instance = MigrationService._internal();
  factory MigrationService() => _instance;
  MigrationService._internal();

  /// Generates a complete snapshot of all active trackable data
  /// This payload is designed to be shipped when the user upgrades to Pro.
  Future<String> generatePayload() async {
    final dbService = DatabaseService.instance;

    // 1. Get all trackers
    final trackers = await dbService.getTrackers();

    // 2. Map entries to trackers
    final List<Map<String, dynamic>> trackersPayload = [];

    for (var tracker in trackers) {
      final entries = await dbService.getEntries(tracker.id);
      trackersPayload.add({
        'id': tracker.id,
        'name': tracker.name,
        'description': tracker.description,
        'schema': tracker.schema,
        'pinned': tracker.pinned,
        'created_at': tracker.createdAt.toIso8601String(),
        'entries': entries
            .map(
              (e) => {
                'id': e.id,
                'data': e.data, // This is already a JSON string internally
                'created_at': e.createdAt.toIso8601String(),
              },
            )
            .toList(),
      });
    }

    final payloadMap = {
      'version': '1.0',
      'timestamp': DateTime.now().toUtc().toIso8601String(),
      'trackers': trackersPayload,
    };

    return jsonEncode(payloadMap);
  }
}
