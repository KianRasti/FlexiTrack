import 'dart:developer' as developer;
import 'package:supabase_flutter/supabase_flutter.dart';
import 'local_database_service.dart';
import 'supabase_database_service.dart';
import '../models/models.dart';

/// SyncEngine: Bi-directional data sync between local SQLite and Supabase cloud.
///
/// Sign-In Flow:
///   1. Push local orphaned trackers UP to cloud (claiming them for the logged-in user)
///   2. Pull cloud trackers DOWN and MERGE into local (no wipe)
///
/// Supabase v2.0 schema:
///   - trackers: id, user_id, title, ai_schema (JSONB), created_at, updated_at, free_routines_generated
///   - tracker_logs: id, tracker_id, user_id, log_date, entry_data (JSONB), created_at
///   - NO categories, NO tracker_analyses, NO overall_analyses in cloud
class SyncEngine {
  final _supabase = Supabase.instance.client;
  final _localDb = LocalDatabaseService.instance;
  final _cloudDb = SupabaseDatabaseService();

  /// --- UPGRADE FLOW (Local -> Cloud) ---
  /// Migrates local SQLite trackers and their logs to Supabase.
  /// Also used on sign-in to claim any offline "orphaned" trackers.
  Future<bool> executeUpgrade(String userId) async {
    try {
      developer.log('SYNC: Starting Upgrade (Local -> Cloud)...', name: 'SyncEngine');

      // 1. Upload Categories first to prevent FK constraint violations in trackers
      await _pushCategories(userId);

      // 2. Upload Trackers & Entries
      final localTrackers = await _localDb.getTrackers();
      for (var tracker in localTrackers) {
        await _supabase.from('trackers').upsert(tracker.toCloudMap(userId));

        final localEntries = await _localDb.getEntries(tracker.id);
        if (localEntries.isNotEmpty) {
          final logsToInsert = localEntries.map((e) => e.toCloudMap()).toList();
          await _supabase.from('entries').upsert(logsToInsert);
        }
      }

      developer.log('SYNC: Upgrade Successful. ${localTrackers.length} trackers uploaded.', name: 'SyncEngine');
      return true;
    } catch (e, st) {
      developer.log('SYNC ERROR (Upgrade): $e', name: 'SyncEngine', error: e, stackTrace: st);
      return false;
    }
  }

  /// Propagates local deletions (tombstones) to the cloud and performs physical cleanup.
  Future<void> syncDeletions() async {
    final userId = _supabase.auth.currentUser?.id;
    if (userId == null) return;

    try {
      // 1. Nullify categories on trackers first to avoid FK constraint on deletion
      final deletedCategories = await _localDb.getDeletedCategories();
      for (var catId in deletedCategories) {
        try {
          await _supabase.from('trackers').update({'category_id': null}).eq('category_id', catId).eq('user_id', userId);
          await _supabase.from('categories').delete().eq('id', catId).eq('user_id', userId);
        } catch (_) {}
        await _localDb.permanentlyDeleteCategory(catId);
      }

      // 2. Handle deleted trackers (delete associated entries first to avoid FK constraint)
      final deletedTrackers = await _localDb.getDeletedTrackers();
      for (var trackerId in deletedTrackers) {
        await _supabase.from('entries').delete().eq('tracker_id', trackerId);
        await _supabase.from('trackers').delete().eq('id', trackerId).eq('user_id', userId);
        await _localDb.permanentlyDeleteTracker(trackerId);
      }

      // 3. Handle deleted entry logs
      final deletedEntries = await _localDb.getDeletedEntries();
      for (var entryId in deletedEntries) {
        await _supabase.from('entries').update({'is_deleted': true}).eq('id', entryId);
        await _localDb.permanentlyDeleteEntry(entryId);
      }

      developer.log('SYNC: Deletions propagated and cleaned up.', name: 'SyncEngine');
    } catch (e) {
      developer.log('SYNC ERROR (Deletions): $e', name: 'SyncEngine');
    }
  }

  // --- CLOUD -> LOCAL SYNC (MERGE) ---
  Future<bool> pullCloudToLocal() async {
    final userId = _supabase.auth.currentUser?.id;
    if (userId == null) return false;

    try {
      developer.log('SYNC: Starting Cloud -> Local merge sync...', name: 'SyncEngine');

      // 1. PULL PROFILES FIRST (The ultimate parent)
      await _pullProfiles(); 
      
      // 2. PULL CATEGORIES SECOND (Must exist before trackers)
      await _pullCategories(userId);
      
      // 3. PULL TRACKERS THIRD (Now they can safely link to their categories)
      await _pullTrackers();
      
      // 4. PULL ENTRIES LAST (Must link to trackers)
      await _pullEntries();

      developer.log('SYNC: Merge sync complete.', name: 'SyncEngine');
      return true;
    } catch (e, st) {
      developer.log('SYNC ERROR (Merge): $e', name: 'SyncEngine', error: e, stackTrace: st);
      return false;
    }
  }

  Future<void> pushLocalToCloud() async {
    final userId = _supabase.auth.currentUser?.id;
    if (userId == null) return;
    
    try {
      developer.log('SYNC: Starting Local -> Cloud push...', name: 'SyncEngine');
      
      // The exact same order applies when pushing UP to the cloud!
      await _pushCategories(userId);
      await _pushTrackers(userId);
      await _pushEntries(userId);
      
      developer.log('SYNC: Local to Cloud push complete.', name: 'SyncEngine');
    } catch (e, st) {
      developer.log('SYNC ERROR (Push): $e', name: 'SyncEngine', error: e, stackTrace: st);
    }
  }

  // --- SUB-ROUTINES FOR SYNC ENGINE ---
  Future<void> _pullProfiles() async {
    // Handled mainly by AppState, placeholder for architectural consistency.
  }

  Future<void> _pullCategories(String userId) async {
    try {
      final response = await _supabase
          .from('categories')
          .select()
          .or('user_id.eq.$userId,user_id.is.null');
      for (var row in response) {
         try {
           final cat = Category.fromMap(row);
           await _localDb.syncCategory(cat);
         } catch(_) {}
      }
    } catch (e) {
      developer.log('SYNC WARNING: Could not pull categories (may not exist in schema).', name: 'SyncEngine');
    }
  }

  Future<void> _pullTrackers() async {
    final cloudTrackers = await _cloudDb.getTrackers();
    for (var tracker in cloudTrackers) {
      await _localDb.syncTracker(tracker);
    }
  }

  Future<void> _pullEntries() async {
    final cloudTrackers = await _cloudDb.getTrackers();
    for (var tracker in cloudTrackers) {
      final cloudEntries = await _cloudDb.getEntries(tracker.id);
      for (var entry in cloudEntries) {
        await _localDb.syncEntry(entry);
      }
      await _localDb.recalculateTrackerStats(tracker.id);
    }
  }

  Future<void> _pushCategories(String userId) async {
    try {
      final localCats = await _localDb.getCategories();
      for (var c in localCats) {
        try {
          final map = {
            'id': c.id,
            'name': c.name,
            'icon': c.icon,
            'color': c.color,
            'created_at': c.createdAt.toIso8601String(),
            'user_id': userId,
          };
          await _supabase.from('categories').upsert(map);
        } catch (e) {
          developer.log('SYNC WARNING: Could not push category ${c.name}: $e', name: 'SyncEngine');
        }
      }
    } catch (e) {
      developer.log('SYNC WARNING: Could not push categories: $e', name: 'SyncEngine');
    }
  }

  Future<void> _pushTrackers(String userId) async {
    final localTrackers = await _localDb.getTrackers();
    for (var tracker in localTrackers) {
      await _supabase.from('trackers').upsert(tracker.toCloudMap(userId));
    }
  }

  Future<void> _pushEntries(String userId) async {
    final localTrackers = await _localDb.getTrackers();
    for (var tracker in localTrackers) {
      final localEntries = await _localDb.getEntries(tracker.id);
      if (localEntries.isNotEmpty) {
        final logsToInsert = localEntries.map((e) => e.toCloudMap()).toList();
        await _supabase.from('entries').upsert(logsToInsert);
      }
    }
  }
}
