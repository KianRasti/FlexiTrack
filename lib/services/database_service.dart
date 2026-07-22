import '../models/models.dart';
import 'base_database_service.dart';
import 'local_database_service.dart';
import 'supabase_database_service.dart';

class DatabaseService implements BaseDatabaseService {
  // Singleton instance
  static final DatabaseService instance = DatabaseService._internal();

  DatabaseService._internal();

  // The actual service being used
  BaseDatabaseService _activeService = LocalDatabaseService.instance;

  // Toggle between services
  void useLocal() {
    _activeService = LocalDatabaseService.instance;
  }

  void useSupabase() {
    _activeService = SupabaseDatabaseService();
  }

  // --- BaseDatabaseService implementation (Proxying to active service) ---

  @override
  Future<List<Category>> getCategories() => _activeService.getCategories();

  @override
  Future<Category> addCategory(String name, String icon, String color) =>
      _activeService.addCategory(name, icon, color);

  @override
  Future<void> deleteCategory(String id) =>
      _activeService.deleteCategory(id);

  @override
  Future<List<Tracker>> getTrackers() => _activeService.getTrackers();

  @override
  Future<Tracker?> getTracker(String id) => _activeService.getTracker(id);

  @override
  Future<Tracker> addTracker({
    required String name,
    required String description,
    required List<TrackerField> fields,
    String? categoryId,
  }) =>
      _activeService.addTracker(
        name: name,
        description: description,
        fields: fields,
        categoryId: categoryId,
      );

  @override
  Future<Tracker> updateTracker(Tracker tracker) =>
      _activeService.updateTracker(tracker);

  @override
  Future<void> deleteTracker(String id) => _activeService.deleteTracker(id);

  @override
  Future<int> getTrackersCount() => _activeService.getTrackersCount();

  @override
  Future<List<Entry>> getEntries(String trackerId) =>
      _activeService.getEntries(trackerId);

  @override
  Future<List<Entry>> getEntriesSorted({
    required String trackerId,
    required String fieldId,
    required bool ascending,
  }) =>
      _activeService.getEntriesSorted(
        trackerId: trackerId,
        fieldId: fieldId,
        ascending: ascending,
      );

  @override
  Future<List<Entry>> getRecentEntries() => _activeService.getRecentEntries();

  @override
  Future<Entry> addEntry(String trackerId, Map<String, dynamic> values, {DateTime? createdAt}) =>
      _activeService.addEntry(trackerId, values, createdAt: createdAt);

  @override
  Future<Entry> updateEntry(Entry entry) => _activeService.updateEntry(entry);

  @override
  Future<void> deleteEntry(String id) => _activeService.deleteEntry(id);

  @override
  Future<void> saveAnalysis(TrackerAnalysis analysis) =>
      LocalDatabaseService.instance.saveAnalysis(analysis);

  @override
  Future<List<TrackerAnalysis>> getAnalysesForTracker(String trackerId) =>
      LocalDatabaseService.instance.getAnalysesForTracker(trackerId);

  @override
  Future<void> saveOverallAnalysis(TrackerAnalysis analysis) =>
      LocalDatabaseService.instance.saveOverallAnalysis(analysis);

  @override
  Future<List<TrackerAnalysis>> getOverallAnalyses() =>
      LocalDatabaseService.instance.getOverallAnalyses();

  @override
  Future<void> clearAllData() async {
    await LocalDatabaseService.instance.clearAllData();
    await _activeService.clearAllData();
  }

  @override
  Future<String?> getMetadata(String key) => _activeService.getMetadata(key);

  @override
  Future<void> setMetadata(String key, String value) =>
      _activeService.setMetadata(key, value);

  @override
  Future<void> syncCategory(Category category) =>
      _activeService.syncCategory(category);

  @override
  Future<void> syncTracker(Tracker tracker) =>
      _activeService.syncTracker(tracker);

  @override
  Future<void> syncEntry(Entry entry) =>
      _activeService.syncEntry(entry);

  @override
  Future<void> wipeDatabase() => _activeService.wipeDatabase();

  @override
  Future<String?> uploadImage(String path, String fileName) =>
      _activeService.uploadImage(path, fileName);

  @override
  Future<void> setTrackerGoal({
    required String trackerId,
    required String? targetFieldId,
    required String goalMode,
    required double endGoal,
    double? startGoal,
    String activityType = 'general',
    required int finalTimeDays,
  }) =>
      _activeService.setTrackerGoal(
        trackerId: trackerId,
        targetFieldId: targetFieldId,
        goalMode: goalMode,
        endGoal: endGoal,
        startGoal: startGoal,
        activityType: activityType,
        finalTimeDays: finalTimeDays,
      );

  @override
  Future<void> deleteTrackerGoal(String trackerId, String? targetFieldId) =>
      _activeService.deleteTrackerGoal(trackerId, targetFieldId);

  @override
  Future<List<TrackerAchievement>> getTrackerAchievements(String trackerId) =>
      _activeService.getTrackerAchievements(trackerId);

  @override
  Future<List<TrackerAchievement>> evaluateTrackerAchievements(String trackerId, String entryId) =>
      _activeService.evaluateTrackerAchievements(trackerId, entryId);

  @override
  Future<int> getCalculatedTrophyCount() => _activeService.getCalculatedTrophyCount();
}
