import '../models/models.dart';

abstract class BaseDatabaseService {
  // Categories
  Future<List<Category>> getCategories();
  Future<Category> addCategory(String name, String icon, String color);
  Future<void> deleteCategory(String id);
  
  // Trackers
  Future<List<Tracker>> getTrackers();
  Future<Tracker?> getTracker(String id);
  Future<Tracker> addTracker({
    required String name,
    required String description,
    required List<TrackerField> fields,
    String? categoryId,
  });
  Future<Tracker> updateTracker(Tracker tracker);
  Future<void> deleteTracker(String id);
  
  // Entries
  Future<List<Entry>> getEntries(String trackerId);
  Future<List<Entry>> getEntriesSorted({
    required String trackerId,
    required String fieldId,
    required bool ascending,
  });
  Future<List<Entry>> getRecentEntries();
  Future<Entry> addEntry(String trackerId, Map<String, dynamic> values, {DateTime? createdAt});
  Future<Entry> updateEntry(Entry entry);
  Future<void> deleteEntry(String id);

  // Analyses
  Future<void> saveAnalysis(TrackerAnalysis analysis);
  Future<List<TrackerAnalysis>> getAnalysesForTracker(String trackerId);
  Future<void> saveOverallAnalysis(TrackerAnalysis analysis);
  Future<List<TrackerAnalysis>> getOverallAnalyses();
  Future<void> clearAllData();
  
  // Sync (ID-preserving)
  Future<void> syncCategory(Category category);
  Future<void> syncTracker(Tracker tracker);
  Future<void> syncEntry(Entry entry);

  // Metadata
  Future<String?> getMetadata(String key);
  Future<void> setMetadata(String key, String value);
  Future<void> wipeDatabase();

  /// --- STORAGE / MEDIA ---
  Future<String?> uploadImage(String path, String fileName);

  // Stats
  Future<int> getTrackersCount();
}
