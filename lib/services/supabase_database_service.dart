import 'dart:developer' as developer;
import 'dart:io';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:uuid/uuid.dart';
import '../models/models.dart';
import 'base_database_service.dart';
import 'local_database_service.dart';

/// SupabaseDatabaseService translates between Flutter's local model field names
/// and the Supabase v2.0 cloud schema field names:
///   - Tracker: local 'name'/'schema' <-> cloud 'title'/'ai_schema'
///   - Entry: local 'entries.data' <-> cloud 'entries.data' (JSONB)
///
/// Tables that only exist locally (categories, tracker_analyses, overall_analyses,
/// metadata) return empty/no-op so the DatabaseService proxy works seamlessly.
class SupabaseDatabaseService implements BaseDatabaseService {
  final _client = Supabase.instance.client;
  final uuid = const Uuid();

  String? get _userId => _client.auth.currentUser?.id;

  /// Uploads an image to the 'tracker_images' bucket and returns the public URL.
  @override
  Future<String?> uploadImage(String path, String fileName) async {
    final userId = _userId;
    if (userId == null) return null;

    try {
      final file = File(path);
      final remotePath = 'entries/$userId/$fileName';
      
      await _client.storage.from('tracker_images').upload(
        remotePath,
        file,
        fileOptions: const FileOptions(cacheControl: '3600', upsert: true),
      );
      
      return _client.storage.from('tracker_images').getPublicUrl(remotePath);
    } catch (e) {
      developer.log('Upload error: $e', name: 'Supabase');
      return null;
    }
  }

  // ── CATEGORIES ────────────────────────────────────────────────────────────
  @override
  Future<List<Category>> getCategories() async {
    try {
      final response = await _client
          .from('categories')
          .select()
          .order('name', ascending: true);
      return (response as List).map((json) => Category.fromMap(json)).toList();
    } catch (e) {
      developer.log('getCategories error: $e', name: 'Supabase');
      return [];
    }
  }

  @override
  Future<Category> addCategory(String name, String icon, String color) async {
    final userId = _userId;
    final category = Category(
      id: uuid.v4(),
      userId: userId,
      name: name,
      icon: icon,
      color: color,
      createdAt: DateTime.now(),
    );
    
    if (userId != null) {
      final map = {
        'id': category.id,
        'name': category.name,
        'icon': category.icon,
        'color': category.color,
        'created_at': category.createdAt.toIso8601String(),
        'user_id': userId,
      };
      await _client.from('categories').insert(map);
    }
    
    // Also save/sync locally to prevent lag and ensure offline access
    await LocalDatabaseService.instance.syncCategory(category);
    
    return category;
  }

  @override
  Future<void> deleteCategory(String id) async {
    final userId = _userId;
    if (userId != null) {
      await _client.from('categories').delete().eq('id', id);
    }
    await LocalDatabaseService.instance.deleteCategory(id);
  }

  // ── TRACKERS (cloud: id, user_id, title, ai_schema JSONB, created_at,
  //              updated_at, free_routines_generated) ──────────────────────────
  @override
  Future<List<Tracker>> getTrackers() async {
    final userId = _userId;
    if (userId == null) return [];
    try {
      final response = await _client
          .from('trackers')
          .select()
          .eq('user_id', userId)
          .order('created_at', ascending: false);
      final List<Tracker> cloudTrackers = (response as List)
          .map((json) => Tracker.fromCloudMap(json))
          .toList();

      final List<Tracker> mergedTrackers = [];
      for (var tracker in cloudTrackers) {
        final localTracker = await LocalDatabaseService.instance.getTracker(tracker.id);
        if (localTracker != null) {
          mergedTrackers.add(tracker.copyWith(
            pinned: localTracker.pinned,
            activeGoals: localTracker.activeGoals,
          ));
        } else {
          await LocalDatabaseService.instance.syncTracker(tracker);
          mergedTrackers.add(tracker);
        }
      }
      return mergedTrackers;
    } catch (e) {
      developer.log('getTrackers error: $e', name: 'Supabase');
      return [];
    }
  }

  @override
  Future<Tracker?> getTracker(String id) async {
    final userId = _userId;
    if (userId == null) return null;
    try {
      final response = await _client
          .from('trackers')
          .select()
          .eq('id', id)
          .eq('user_id', userId)
          .maybeSingle();
      if (response == null) return null;
      final tracker = Tracker.fromCloudMap(response);
      final localTracker = await LocalDatabaseService.instance.getTracker(id);
      if (localTracker != null) {
        return tracker.copyWith(
          pinned: localTracker.pinned,
          activeGoals: localTracker.activeGoals,
        );
      } else {
        await LocalDatabaseService.instance.syncTracker(tracker);
        return tracker;
      }
    } catch (e) {
      developer.log('getTracker error: $e', name: 'Supabase');
      return null;
    }
  }

  @override
  Future<Tracker> addTracker({
    required String name,
    required String description,
    required List<TrackerField> fields,
    String? categoryId,
  }) async {
    final userId = _userId;
    final tracker = Tracker(
      id: uuid.v4(),
      name: name,
      description: description,
      fields: fields,
      notificationsEnabled: false,
      categoryId: categoryId,
      pinned: false,
      createdAt: DateTime.now(),
    );

    final achId = uuid.v4();
    final creationAch = TrackerAchievement(
      id: achId,
      trackerId: tracker.id,
      userId: userId ?? 'local_user',
      title: 'Tracker Architect',
      description: 'Create a new tracker for customized logs',
      coinReward: 0,
      trophyReward: 1,
      conditionType: 'creation',
      targetValue: 1.0,
      isUnlocked: true,
      unlockedAt: DateTime.now(),
    );

    if (userId != null) {
      if (categoryId != null && RegExp(r'^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$').hasMatch(categoryId)) {
        final localCat = await LocalDatabaseService.instance.getCategory(categoryId);
        if (localCat != null) {
          await syncCategory(localCat);
        }
      }
      await _client.from('trackers').insert(tracker.toCloudMap(userId));
      try {
        await _client.from('tracker_achievements').insert({
          'id': achId,
          'tracker_id': tracker.id,
          'user_id': userId,
          'title': 'Tracker Architect',
          'description': 'Create a new tracker for customized logs',
          'coin_reward': 0,
          'trophy_reward': 1,
          'condition_type': 'creation',
          'target_value': 1.0,
          'is_unlocked': true,
          'unlocked_at': DateTime.now().toIso8601String(),
        });
      } catch (e) {
        developer.log('Error saving creation achievement: $e', name: 'Supabase');
      }
    }
    
    await LocalDatabaseService.instance.syncTracker(tracker);
    await LocalDatabaseService.instance.syncAchievement(creationAch);
    
    return tracker;
  }

  @override
  Future<Tracker> updateTracker(Tracker tracker) async {
    final userId = _userId;
    if (userId == null) return tracker;

    final String? categoryId = tracker.categoryId;
    final bool validCatId = categoryId != null && RegExp(r'^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$').hasMatch(categoryId);

    if (validCatId) {
      final localCat = await LocalDatabaseService.instance.getCategory(categoryId);
      if (localCat != null) {
        await syncCategory(localCat);
      }
    }

    await _client.from('trackers').update({
      'title': tracker.name,
      'category_id': validCatId ? categoryId : null,
      'ai_schema': {
        'description': tracker.description,
        'data_points': tracker.fields.map((f) => f.toMap()).toList(),
      },
      'free_routines_generated': tracker.freeRoutinesGenerated,
      'is_core': tracker.isCore,
      'frequency_type': tracker.frequencyType,
      'target_logs_per_period': tracker.targetLogsPerPeriod,
      'last_logged_at': tracker.lastLoggedAt?.toIso8601String(),
      'notification_routine': tracker.notificationRoutine,
      'notifications_enabled': tracker.notificationsEnabled,
      'notification_type': tracker.notificationType,
      'scheduled_time': tracker.scheduledTime,
      'custom_msg_text': tracker.customMsgText,
      'updated_at': DateTime.now().toIso8601String(),
    }).eq('id', tracker.id).eq('user_id', userId);

    await LocalDatabaseService.instance.syncTracker(tracker);

    return tracker;
  }

  @override
  Future<void> deleteTracker(String id) async {
    await _client.from('entries').delete().eq('tracker_id', id);
    await _client.from('trackers').delete().eq('id', id);
    await LocalDatabaseService.instance.permanentlyDeleteTracker(id);
  }

  @override
  Future<int> getTrackersCount() async {
    final userId = _userId;
    if (userId == null) return 0;
    try {
      final response = await _client
          .from('trackers')
          .select('id')
          .eq('user_id', userId);
      return (response as List).length;
    } catch (e) {
      developer.log('getTrackersCount error: $e', name: 'Supabase');
      return 0;
    }
  }

  // ── ENTRIES (cloud: entries with data JSONB) ─────
  @override
  Future<List<Entry>> getEntries(String trackerId) async {
    final userId = _userId;
    if (userId == null) return [];
    try {
      final response = await _client
          .from('entries')
          .select()
          .eq('tracker_id', trackerId)
          .or('is_deleted.eq.false,is_deleted.is.null')
          .order('created_at', ascending: false);
      return (response as List)
          .map((json) => Entry.fromCloudMap(json))
          .toList();
    } catch (e) {
      developer.log('getEntries error: $e', name: 'Supabase');
      return [];
    }
  }

  @override
  Future<List<Entry>> getEntriesSorted({
    required String trackerId,
    required String fieldId,
    required bool ascending,
  }) async {
    final userId = _userId;
    if (userId == null) return [];
    try {
      final response = await _client
          .from('entries')
          .select()
          .eq('tracker_id', trackerId)
          .eq('is_deleted', false)
          .order('data->>$fieldId', ascending: ascending);
      return (response as List)
          .map((json) => Entry.fromCloudMap(json))
          .toList();
    } catch (e) {
      developer.log('getEntriesSorted error: $e', name: 'Supabase');
      return [];
    }
  }

  @override
  Future<List<Entry>> getRecentEntries() async {
    final userId = _userId;
    if (userId == null) return [];
    try {
      final trackersRes = await _client.from('trackers').select('id').eq('user_id', userId);
      final trackerIds = (trackersRes as List).map((e) => e['id']).toList();
      if (trackerIds.isEmpty) return [];

      final response = await _client
          .from('entries')
          .select()
          .inFilter('tracker_id', trackerIds)
          .or('is_deleted.eq.false,is_deleted.is.null')
          .order('created_at', ascending: false);
      return (response as List)
          .map((json) => Entry.fromCloudMap(json))
          .toList();
    } catch (e) {
      developer.log('getRecentEntries error: $e', name: 'Supabase');
      return [];
    }
  }

  @override
  Future<Entry> addEntry(String trackerId, Map<String, dynamic> values, {DateTime? createdAt}) async {
    final userId = _userId;
    final entry = Entry(
      id: uuid.v4(),
      trackerId: trackerId,
      values: values,
      createdAt: createdAt ?? DateTime.now(),
    );

    if (userId != null) {
      await _client.from('entries').insert(entry.toCloudMap());
    }
    await LocalDatabaseService.instance.syncEntry(entry);
    return entry;
  }

  @override
  Future<Entry> updateEntry(Entry entry) async {
    await _client.from('entries').update({
      'data': entry.values,
    }).eq('id', entry.id);
    await LocalDatabaseService.instance.syncEntry(entry);
    return entry;
  }

  @override
  Future<void> deleteEntry(String id) async {
    await _client.from('entries').update({'is_deleted': true}).eq('id', id);
    await LocalDatabaseService.instance.permanentlyDeleteEntry(id);
  }

  // ── ANALYSES (local-only, no cloud equivalent in v2) ────────────────────────
  @override
  Future<void> saveAnalysis(TrackerAnalysis analysis) async {
    // Analyses are local-only in v2 schema
    developer.log('saveAnalysis: no-op on cloud (local-only)', name: 'Supabase');
  }

  @override
  Future<List<TrackerAnalysis>> getAnalysesForTracker(String trackerId) async => [];

  @override
  Future<void> saveOverallAnalysis(TrackerAnalysis analysis) async {
    developer.log('saveOverallAnalysis: no-op on cloud (local-only)', name: 'Supabase');
  }

  @override
  Future<List<TrackerAnalysis>> getOverallAnalyses() async => [];

  @override
  Future<void> deleteOverallAnalysis(String id) async {}

  @override
  Future<void> clearAllData() async {
    final userId = _userId;
    if (userId == null) return;
    
    // Bulk delete all user records from cloud tables
    final trackersResponse = await _client.from('trackers').select('id').eq('user_id', userId);
    final trackerIds = (trackersResponse as List).map((e) => e['id']).toList();
    if (trackerIds.isNotEmpty) {
      await _client.from('entries').delete().inFilter('tracker_id', trackerIds);
    }
    await _client.from('trackers').delete().eq('user_id', userId);
  }

  // ── METADATA (local-only) ────────────────────────────────────────────────────
  @override
  Future<String?> getMetadata(String key) async {
    return await LocalDatabaseService.instance.getMetadata(key);
  }

  @override
  Future<void> setMetadata(String key, String value) async {
    await LocalDatabaseService.instance.setMetadata(key, value);
  }

  // ── SYNC HELPERS ─────────────────────────────────────────────────────────────
  @override
  Future<void> syncCategory(Category category) async {
    final userId = _userId;
    if (userId == null) return;
    
    try {
      if (category.isDeleted) {
        await _client.from('categories').delete().eq('id', category.id);
        return;
      }
      
      final map = {
        'id': category.id,
        'name': category.name,
        'icon': category.icon,
        'color': category.color,
        'created_at': category.createdAt.toIso8601String(),
        'user_id': userId,
      };
      
      await _client.from('categories').upsert(map);
    } catch (e) {
      developer.log('syncCategory ignored error: $e', name: 'Supabase');
    }
  }

  @override
  Future<void> syncTracker(Tracker tracker) async {
    final userId = _userId;
    if (userId == null) return;
    await _client.from('trackers').upsert(tracker.toCloudMap(userId));
  }

  @override
  Future<void> syncEntry(Entry entry) async {
    final userId = _userId;
    if (userId == null) return;
    await _client.from('entries').upsert(entry.toCloudMap());
  }

  @override
  Future<void> wipeDatabase() async {
    final userId = _userId;
    if (userId == null) return;
    await _client.from('entries').delete().inFilter('tracker_id', (await _client.from('trackers').select('id').eq('user_id', userId)).map((e) => e['id']).toList());
    await _client.from('trackers').delete().eq('user_id', userId);
  }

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
    // 1. Write to local SQLite database so offline evaluator and local UI update instantly
    try {
      await LocalDatabaseService.instance.setTrackerGoal(
        trackerId: trackerId,
        targetFieldId: targetFieldId,
        goalMode: goalMode,
        endGoal: endGoal,
        startGoal: startGoal,
        activityType: activityType,
        finalTimeDays: finalTimeDays,
      );
    } catch (_) {}

    final userId = _userId;
    if (userId == null) return;

    final goalSetAt = DateTime.now();

    // 2. Insert/Upsert into Supabase tracker_goals table
    try {
      if (targetFieldId != null) {
        await _client.from('tracker_goals')
            .delete()
            .eq('tracker_id', trackerId)
            .eq('target_field_id', targetFieldId);
      } else {
        await _client.from('tracker_goals')
            .delete()
            .eq('tracker_id', trackerId)
            .isFilter('target_field_id', null);
      }

      await _client.from('tracker_goals').insert({
        'tracker_id': trackerId,
        'target_field_id': targetFieldId,
        'goal_mode': goalMode,
        'end_goal': endGoal,
        'start_goal': startGoal ?? 0.0,
        'activity_type': activityType,
        'final_time_days': finalTimeDays,
        'goal_set_at': goalSetAt.toIso8601String(),
        'is_deleted': false,
      });
    } catch (e) {
      developer.log('Supabase setTrackerGoal error: $e', name: 'Supabase');
    }

    try {
      await _client.from('trackers').update({
        'target_field_id': targetFieldId,
        'goal_mode': goalMode,
        'end_goal': endGoal,
        'start_goal': startGoal,
        'activity_type': activityType,
        'final_time_days': finalTimeDays,
      }).eq('id', trackerId);
    } catch (_) {}

    try {
      await _client.rpc('generate_tracker_achievements', params: {
        'p_tracker_id': trackerId,
        'p_user_id': userId,
        'p_target_field_id': targetFieldId,
        'p_goal_mode': goalMode,
        'p_end_goal': endGoal,
        'p_final_time_days': finalTimeDays,
      });
    } catch (_) {}
  }

  @override
  Future<void> deleteTrackerGoal(String trackerId, String? targetFieldId) async {
    try {
      await LocalDatabaseService.instance.deleteTrackerGoal(trackerId, targetFieldId);
    } catch (_) {}

    final userId = _userId;
    if (userId == null) return;
    try {
      if (targetFieldId != null) {
        await _client.from('tracker_goals')
            .delete()
            .eq('tracker_id', trackerId)
            .eq('target_field_id', targetFieldId);
      } else {
        await _client.from('tracker_goals')
            .delete()
            .eq('tracker_id', trackerId)
            .isFilter('target_field_id', null);
      }
    } catch (_) {}

    final conditionSuffix = targetFieldId ?? 'consistency';
    try {
      await _client.from('tracker_achievements')
          .delete()
          .eq('tracker_id', trackerId)
          .like('condition_type', '%_$conditionSuffix');
    } catch (_) {}

    try {
      final remaining = await LocalDatabaseService.instance.getTracker(trackerId);
      if (remaining != null && remaining.activeGoals.isNotEmpty) {
        final nextGoal = remaining.activeGoals.first;
        await _client.from('trackers').update({
          'end_goal': nextGoal.endGoal,
          'start_goal': nextGoal.startGoal,
          'target_field_id': nextGoal.targetFieldId,
          'goal_mode': nextGoal.goalMode,
          'activity_type': nextGoal.activityType,
          'final_time_days': nextGoal.finalTimeDays,
        }).eq('id', trackerId).eq('user_id', userId);
      } else {
        await _client.from('trackers').update({
          'end_goal': null,
          'start_goal': null,
          'target_field_id': null,
          'final_time_days': null,
        }).eq('id', trackerId).eq('user_id', userId);
      }
    } catch (_) {}
  }

  @override
  Future<List<TrackerAchievement>> getTrackerAchievements(String trackerId) async {
    final userId = _userId;
    if (userId == null) return [];
    final response = await _client
        .from('tracker_achievements')
        .select()
        .eq('tracker_id', trackerId);
    return (response as List).map((row) => TrackerAchievement.fromMap(row)).toList();
  }

  @override
  Future<List<TrackerAchievement>> evaluateTrackerAchievements(String trackerId, String entryId) async {
    final response = await _client.rpc('evaluate_tracker_achievements', params: {
      'p_tracker_id': trackerId,
      'p_entry_id': entryId,
    });
    return (response as List).map((row) => TrackerAchievement.fromMap(row)).toList();
  }

  @override
  Future<int> getCalculatedTrophyCount() => LocalDatabaseService.instance.getCalculatedTrophyCount();

  @override
  Future<int> getTotalUniqueLoggedDays() => LocalDatabaseService.instance.getTotalUniqueLoggedDays();
}
