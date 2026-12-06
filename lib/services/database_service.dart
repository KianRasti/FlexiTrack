import '../models/models.dart';
import '../models/sync_queue.dart';
import 'base_database_service.dart';
import 'local_database_service.dart';
import 'supabase_database_service.dart';
import 'sync_engine.dart';

/// DatabaseService: Ultra-Fast Offline-First Database Engine
///
/// Principles:
/// 1. 0ms Read Latency: All queries (trackers, entries, categories, stats) read
///    directly from SQLite on-device. Zero network spinners, zero UI stutter.
/// 2. Optimistic Instant Writes: Mutations write to SQLite immediately and enqueue
///    to `sync_queue`.
/// 3. Asynchronous Batch Shuttle: SyncEngine drains pending queue items in bulk
///    (up to 50 items/call) to Supabase when authenticated and online.
class DatabaseService implements BaseDatabaseService {
  static final DatabaseService instance = DatabaseService._internal();

  DatabaseService._internal();

  final LocalDatabaseService _localDb = LocalDatabaseService.instance;
  final SupabaseDatabaseService _cloudDb = SupabaseDatabaseService();
  final SyncEngine _syncEngine = SyncEngine();
  bool _isCloudSyncEnabled = false;

  void useLocal() {
    _isCloudSyncEnabled = false;
  }

  void useSupabase() {
    _isCloudSyncEnabled = true;
    _triggerBackgroundSync();
  }

  void _triggerBackgroundSync() {
    if (_isCloudSyncEnabled) {
      _syncEngine.drainOutbox();
      _syncEngine.pullIncrementalDelta();
    }
  }

  // ── READS (100% INSTANT LOCAL-FIRST FROM SQLITE) ──────────────────────────

  @override
  Future<List<Category>> getCategories() => _localDb.getCategories();

  @override
  Future<List<Tracker>> getTrackers() => _localDb.getTrackers();

  @override
  Future<Tracker?> getTracker(String id) => _localDb.getTracker(id);

  @override
  Future<int> getTrackersCount() => _localDb.getTrackersCount();

  @override
  Future<List<Entry>> getEntries(String trackerId) =>
      _localDb.getEntries(trackerId);

  @override
  Future<List<Entry>> getEntriesSorted({
    required String trackerId,
    required String fieldId,
    required bool ascending,
  }) =>
      _localDb.getEntriesSorted(
        trackerId: trackerId,
        fieldId: fieldId,
        ascending: ascending,
      );

  @override
  Future<List<Entry>> getRecentEntries() => _localDb.getRecentEntries();

  @override
  Future<List<TrackerAchievement>> getTrackerAchievements(String trackerId) =>
      _localDb.getTrackerAchievements(trackerId);

  @override
  Future<int> getCalculatedTrophyCount() =>
      _localDb.getCalculatedTrophyCount();

  @override
  Future<int> getTotalUniqueLoggedDays() =>
      _localDb.getTotalUniqueLoggedDays();

  @override
  Future<String?> getMetadata(String key) => _localDb.getMetadata(key);

  @override
  Future<void> setMetadata(String key, String value) =>
      _localDb.setMetadata(key, value);

  // ── WRITES (OPTIMISTIC LOCAL WRITE + OUTBOX BATCH QUEUE) ───────────────────

  @override
  Future<Category> addCategory(String name, String icon, String color) async {
    final category = await _localDb.addCategory(name, icon, color);
    if (_isCloudSyncEnabled) {
      await _localDb.enqueueSync(
        entityType: SyncEntityType.category,
        entityId: category.id,
        operation: SyncOperation.create,
        payload: {
          'id': category.id,
          'name': category.name,
          'icon': category.icon,
          'color': category.color,
          'created_at': category.createdAt.toIso8601String(),
        },
      );
      _triggerBackgroundSync();
    }
    return category;
  }

  @override
  Future<void> deleteCategory(String id) async {
    await _localDb.deleteCategory(id);
    if (_isCloudSyncEnabled) {
      await _localDb.enqueueSync(
        entityType: SyncEntityType.category,
        entityId: id,
        operation: SyncOperation.delete,
        payload: {},
      );
      _triggerBackgroundSync();
    }
  }

  @override
  Future<Tracker> addTracker({
    required String name,
    required String description,
    required List<TrackerField> fields,
    String? categoryId,
  }) async {
    final tracker = await _localDb.addTracker(
      name: name,
      description: description,
      fields: fields,
      categoryId: categoryId,
    );
    if (_isCloudSyncEnabled) {
      await _localDb.enqueueSync(
        entityType: SyncEntityType.tracker,
        entityId: tracker.id,
        operation: SyncOperation.create,
        payload: tracker.toCloudMap(''),
      );
      _triggerBackgroundSync();
    }
    return tracker;
  }

  @override
  Future<Tracker> updateTracker(Tracker tracker) async {
    final updated = await _localDb.updateTracker(tracker);
    if (_isCloudSyncEnabled) {
      await _localDb.enqueueSync(
        entityType: SyncEntityType.tracker,
        entityId: tracker.id,
        operation: SyncOperation.update,
        payload: tracker.toCloudMap(''),
      );
      _triggerBackgroundSync();
    }
    return updated;
  }

  @override
  Future<void> deleteTracker(String id) async {
    await _localDb.deleteTracker(id);
    if (_isCloudSyncEnabled) {
      await _localDb.enqueueSync(
        entityType: SyncEntityType.tracker,
        entityId: id,
        operation: SyncOperation.delete,
        payload: {},
      );
      _triggerBackgroundSync();
    }
  }

  @override
  Future<Entry> addEntry(
    String trackerId,
    Map<String, dynamic> values, {
    DateTime? createdAt,
  }) async {
    final entry = await _localDb.addEntry(trackerId, values, createdAt: createdAt);
    if (_isCloudSyncEnabled) {
      await _localDb.enqueueSync(
        entityType: SyncEntityType.entry,
        entityId: entry.id,
        operation: SyncOperation.create,
        payload: entry.toCloudMap(),
      );
      _triggerBackgroundSync();
    }
    return entry;
  }

  @override
  Future<Entry> updateEntry(Entry entry) async {
    final updated = await _localDb.updateEntry(entry);
    if (_isCloudSyncEnabled) {
      await _localDb.enqueueSync(
        entityType: SyncEntityType.entry,
        entityId: entry.id,
        operation: SyncOperation.update,
        payload: entry.toCloudMap(),
      );
      _triggerBackgroundSync();
    }
    return updated;
  }

  @override
  Future<void> deleteEntry(String id) async {
    await _localDb.deleteEntry(id);
    if (_isCloudSyncEnabled) {
      await _localDb.enqueueSync(
        entityType: SyncEntityType.entry,
        entityId: id,
        operation: SyncOperation.delete,
        payload: {},
      );
      _triggerBackgroundSync();
    }
  }

  // ── GOALS & ACHIEVEMENTS ───────────────────────────────────────────────────

  @override
  Future<void> setTrackerGoal({
    required String trackerId,
    required String? targetFieldId,
    required String goalMode,
    required double endGoal,
    double? startGoal,
    String activityType = 'general',
    required int finalTimeDays,
  }) async {
    await _localDb.setTrackerGoal(
      trackerId: trackerId,
      targetFieldId: targetFieldId,
      goalMode: goalMode,
      endGoal: endGoal,
      startGoal: startGoal,
      activityType: activityType,
      finalTimeDays: finalTimeDays,
    );
    if (_isCloudSyncEnabled) {
      await _cloudDb.setTrackerGoal(
        trackerId: trackerId,
        targetFieldId: targetFieldId,
        goalMode: goalMode,
        endGoal: endGoal,
        startGoal: startGoal,
        activityType: activityType,
        finalTimeDays: finalTimeDays,
      );
    }
  }

  @override
  Future<void> deleteTrackerGoal(String trackerId, String? targetFieldId) async {
    await _localDb.deleteTrackerGoal(trackerId, targetFieldId);
    if (_isCloudSyncEnabled) {
      await _cloudDb.deleteTrackerGoal(trackerId, targetFieldId);
    }
  }

  @override
  Future<List<TrackerAchievement>> evaluateTrackerAchievements(
    String trackerId,
    String entryId,
  ) async {
    return _localDb.evaluateTrackerAchievements(trackerId, entryId);
  }

  // ── ANALYSES (LOCAL ONLY) ──────────────────────────────────────────────────

  @override
  Future<void> saveAnalysis(TrackerAnalysis analysis) =>
      _localDb.saveAnalysis(analysis);

  @override
  Future<List<TrackerAnalysis>> getAnalysesForTracker(String trackerId) =>
      _localDb.getAnalysesForTracker(trackerId);

  @override
  Future<void> saveOverallAnalysis(TrackerAnalysis analysis) =>
      _localDb.saveOverallAnalysis(analysis);

  @override
  Future<List<TrackerAnalysis>> getOverallAnalyses() =>
      _localDb.getOverallAnalyses();

  @override
  Future<void> deleteOverallAnalysis(String id) =>
      _localDb.deleteOverallAnalysis(id);

  @override
  Future<void> clearAllData() async {
    await _localDb.clearAllData();
    if (_isCloudSyncEnabled) {
      await _cloudDb.clearAllData();
    }
  }

  // ── CLOUD SYNC PASS-THROUGHS ───────────────────────────────────────────────

  @override
  Future<void> syncCategory(Category category) => _localDb.syncCategory(category);

  @override
  Future<void> syncTracker(Tracker tracker) => _localDb.syncTracker(tracker);

  @override
  Future<void> syncEntry(Entry entry) => _localDb.syncEntry(entry);

  @override
  Future<void> wipeDatabase() async {
    await _localDb.wipeDatabase();
    if (_isCloudSyncEnabled) {
      await _cloudDb.wipeDatabase();
    }
  }

  @override
  Future<String?> uploadImage(String path, String fileName) =>
      _cloudDb.uploadImage(path, fileName);
}
