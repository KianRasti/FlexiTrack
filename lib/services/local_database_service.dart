import 'dart:developer' as developer;
import 'dart:convert';
import 'package:sqflite/sqflite.dart';
import 'package:path/path.dart';
import 'package:uuid/uuid.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/models.dart';
import '../models/sync_queue.dart';
import 'base_database_service.dart';

class LocalDatabaseService implements BaseDatabaseService {
  static final LocalDatabaseService instance = LocalDatabaseService._init();
  static Database? _database;
  final uuid = const Uuid();

  LocalDatabaseService._init();

  Future<Database> get database async {
    if (_database != null) return _database!;
    _database = await _initDB('prompttrack.db');
    return _database!;
  }

  Future<Database> _initDB(String filePath) async {
    final dbPath = await getDatabasesPath();
    final path = join(dbPath, filePath);

    return await openDatabase(
      path,
      version: 14,
      onCreate: _createDB,
      onUpgrade: _onUpgrade,
      onConfigure: _onConfigure,
      onOpen: _onOpen,
    );
  }

  Future _onOpen(Database db) async {
    // Dynamic self-healing: Ensure new columns exist in trackers table
    try {
      final List<Map<String, dynamic>> columns =
          await db.rawQuery('PRAGMA table_info(trackers)');
      final columnNames = columns.map((c) => c['name'] as String).toList();

      if (!columnNames.contains('is_core')) {
        await db.execute('ALTER TABLE trackers ADD COLUMN is_core INTEGER DEFAULT 0');
        developer.log('Self-healed column is_core in trackers table', name: 'Database');
      }
      if (!columnNames.contains('frequency_type')) {
        await db.execute("ALTER TABLE trackers ADD COLUMN frequency_type TEXT DEFAULT 'daily'");
        developer.log('Self-healed column frequency_type in trackers table', name: 'Database');
      }
      if (!columnNames.contains('target_logs_per_period')) {
        await db.execute('ALTER TABLE trackers ADD COLUMN target_logs_per_period INTEGER DEFAULT 1');
        developer.log('Self-healed column target_logs_per_period in trackers table', name: 'Database');
      }
      if (!columnNames.contains('last_logged_at')) {
        await db.execute('ALTER TABLE trackers ADD COLUMN last_logged_at TEXT');
        developer.log('Self-healed column last_logged_at in trackers table', name: 'Database');
      }
      if (!columnNames.contains('target_field_id')) {
        await db.execute('ALTER TABLE trackers ADD COLUMN target_field_id TEXT DEFAULT NULL');
        developer.log('Self-healed column target_field_id in trackers table', name: 'Database');
      }
      if (!columnNames.contains('goal_mode')) {
        await db.execute("ALTER TABLE trackers ADD COLUMN goal_mode TEXT DEFAULT 'log_count'");
        developer.log('Self-healed column goal_mode in trackers table', name: 'Database');
      }
      if (!columnNames.contains('end_goal')) {
        await db.execute('ALTER TABLE trackers ADD COLUMN end_goal NUMERIC DEFAULT NULL');
        developer.log('Self-healed column end_goal in trackers table', name: 'Database');
      }
      if (!columnNames.contains('final_time_days')) {
        await db.execute('ALTER TABLE trackers ADD COLUMN final_time_days INTEGER DEFAULT NULL');
        developer.log('Self-healed column final_time_days in trackers table', name: 'Database');
      }
      if (!columnNames.contains('current_streak')) {
        await db.execute('ALTER TABLE trackers ADD COLUMN current_streak INTEGER DEFAULT 0');
        developer.log('Self-healed column current_streak in trackers table', name: 'Database');
      }
      if (!columnNames.contains('max_streak')) {
        await db.execute('ALTER TABLE trackers ADD COLUMN max_streak INTEGER DEFAULT 0');
        developer.log('Self-healed column max_streak in trackers table', name: 'Database');
      }
      if (!columnNames.contains('total_logs')) {
        await db.execute('ALTER TABLE trackers ADD COLUMN total_logs INTEGER DEFAULT 0');
        developer.log('Self-healed column total_logs in trackers table', name: 'Database');
      }
      if (!columnNames.contains('start_goal')) {
        await db.execute('ALTER TABLE trackers ADD COLUMN start_goal NUMERIC DEFAULT NULL');
        developer.log('Self-healed column start_goal in trackers table', name: 'Database');
      }
      if (!columnNames.contains('activity_type')) {
        await db.execute("ALTER TABLE trackers ADD COLUMN activity_type TEXT DEFAULT 'general'");
        developer.log('Self-healed column activity_type in trackers table', name: 'Database');
      }
      if (!columnNames.contains('goal_set_at')) {
        await db.execute("ALTER TABLE trackers ADD COLUMN goal_set_at TEXT DEFAULT NULL");
        developer.log('Self-healed column goal_set_at in trackers table', name: 'Database');
      }

      // Create tracker_goals table
      await db.execute('''
        CREATE TABLE IF NOT EXISTS tracker_goals (
          id TEXT PRIMARY KEY,
          tracker_id TEXT NOT NULL,
          target_field_id TEXT,
          goal_mode TEXT DEFAULT 'log_count',
          end_goal REAL,
          start_goal REAL DEFAULT 0.0,
          activity_type TEXT DEFAULT 'general',
          final_time_days INTEGER,
          goal_set_at TEXT,
          is_deleted INTEGER DEFAULT 0,
          UNIQUE(tracker_id, target_field_id)
        )
      ''');

      // Migrate legacy active goal from trackers table to tracker_goals table
      final legacyActiveGoals = await db.query(
        'trackers',
        columns: ['id', 'target_field_id', 'goal_mode', 'end_goal', 'start_goal', 'activity_type', 'final_time_days', 'goal_set_at'],
        where: 'end_goal IS NOT NULL AND end_goal > 0',
      );
      if (legacyActiveGoals.isNotEmpty) {
        developer.log('Migrating ${legacyActiveGoals.length} legacy tracker goals to tracker_goals table', name: 'Database');
        for (var t in legacyActiveGoals) {
          final uuidStr = const Uuid().v4();
          await db.insert('tracker_goals', {
            'id': uuidStr,
            'tracker_id': t['id'],
            'target_field_id': t['target_field_id'],
            'goal_mode': t['goal_mode'] ?? 'log_count',
            'end_goal': t['end_goal'],
            'start_goal': t['start_goal'] ?? 0.0,
            'activity_type': t['activity_type'] ?? 'general',
            'final_time_days': t['final_time_days'] ?? 30,
            'goal_set_at': t['goal_set_at'] ?? DateTime.now().toIso8601String(),
          }, conflictAlgorithm: ConflictAlgorithm.ignore);
          // Set legacy columns to NULL
          await db.update('trackers', {
            'end_goal': null,
            'start_goal': null,
            'goal_mode': 'log_count',
            'target_field_id': null,
            'final_time_days': null,
          }, where: 'id = ?', whereArgs: [t['id']]);
        }
      }

      await db.execute('''
        CREATE TABLE IF NOT EXISTS tracker_achievements (
          id TEXT PRIMARY KEY,
          tracker_id TEXT NOT NULL,
          user_id TEXT NOT NULL,
          title TEXT NOT NULL,
          description TEXT NOT NULL,
          coin_reward INTEGER NOT NULL,
          trophy_reward INTEGER NOT NULL,
          condition_type TEXT NOT NULL,
          target_value NUMERIC NOT NULL,
          is_unlocked BOOLEAN DEFAULT 0,
          unlocked_at TEXT
        )
      ''');

      final List<Map<String, dynamic>> entryCols =
          await db.rawQuery('PRAGMA table_info(entries)');
      final entryColNames = entryCols.map((c) => c['name'] as String).toList();
      if (!entryColNames.contains('system_created_at')) {
        await db.execute('ALTER TABLE entries ADD COLUMN system_created_at TEXT DEFAULT NULL');
        developer.log('Self-healed column system_created_at in entries table', name: 'Database');
      }

      final List<Map<String, dynamic>> achCols =
          await db.rawQuery('PRAGMA table_info(tracker_achievements)');
      final achColNames = achCols.map((c) => c['name'] as String).toList();
      if (!achColNames.contains('deadline')) {
        await db.execute('ALTER TABLE tracker_achievements ADD COLUMN deadline TEXT DEFAULT NULL');
        developer.log('Self-healed column deadline in tracker_achievements table', name: 'Database');
      }

      // Self-heal historical entry timestamps so Quest progress and unique logged days are preserved accurately
      try {
        await db.execute('''
          UPDATE entries 
          SET system_created_at = created_at 
          WHERE system_created_at IS NULL 
             OR substr(system_created_at, 1, 10) != substr(created_at, 1, 10)
        ''');
      } catch (_) {}

      // Self-heal and initialize sync_queue outbox table
      await db.execute('''
        CREATE TABLE IF NOT EXISTS sync_queue (
          id TEXT PRIMARY KEY,
          entity_type TEXT NOT NULL,
          entity_id TEXT NOT NULL,
          operation TEXT NOT NULL,
          payload TEXT NOT NULL,
          created_at TEXT NOT NULL,
          retry_count INTEGER DEFAULT 0
        )
      ''');
      await db.execute('''
        CREATE INDEX IF NOT EXISTS idx_sync_queue_created ON sync_queue (created_at ASC)
      ''');
    } catch (e) {
      developer.log('Error verifying/migrating trackers table columns in onOpen: $e', name: 'Database');
    }
  }

  Future _onUpgrade(Database db, int oldVersion, int newVersion) async {
    if (oldVersion < 2) {
      await db.execute(
        'ALTER TABLE trackers ADD COLUMN notification_type INTEGER DEFAULT 0',
      );
      await db.execute(
        'ALTER TABLE trackers ADD COLUMN custom_msg_text TEXT DEFAULT NULL',
      );
      await db.execute('ALTER TABLE trackers ADD COLUMN scheduled_time TEXT');
    }
    if (oldVersion < 3) {
      await db.execute('''
        CREATE TABLE IF NOT EXISTS tracker_analyses (
          id TEXT PRIMARY KEY,
          tracker_id TEXT NOT NULL,
          analysis_data TEXT NOT NULL,
          created_at DATETIME DEFAULT CURRENT_TIMESTAMP,
          FOREIGN KEY (tracker_id) REFERENCES trackers(id) ON DELETE CASCADE
        )
      ''');
    }
    if (oldVersion < 4) {
      await db.execute('''
        CREATE TABLE IF NOT EXISTS overall_analyses (
          id TEXT PRIMARY KEY,
          analysis_data TEXT NOT NULL,
          created_at DATETIME DEFAULT CURRENT_TIMESTAMP
        )
      ''');
    }
    if (oldVersion < 5) {
      await db.execute('ALTER TABLE trackers ADD COLUMN sharable_id TEXT');
      await db.execute('''
        CREATE TABLE IF NOT EXISTS metadata (
          key TEXT PRIMARY KEY,
          value TEXT NOT NULL
        )
      ''');
    }
    if (oldVersion < 7) {
      await db.execute(
        'ALTER TABLE trackers ADD COLUMN free_routines_generated INTEGER DEFAULT 0',
      );
    }
    if (oldVersion < 8) {
      await db.execute('''
        CREATE TABLE IF NOT EXISTS sync_queue (
          id TEXT PRIMARY KEY,
          entity_type TEXT NOT NULL,
          entity_id TEXT NOT NULL,
          operation TEXT NOT NULL,
          payload TEXT NOT NULL,
          retry_count INTEGER DEFAULT 0,
          created_at DATETIME DEFAULT CURRENT_TIMESTAMP
        )
      ''');
    }
    if (oldVersion < 9) {
      await db.execute('ALTER TABLE trackers ADD COLUMN is_deleted BOOLEAN DEFAULT 0');
      await db.execute('ALTER TABLE entries ADD COLUMN is_deleted BOOLEAN DEFAULT 0');
    }
    if (oldVersion < 10) {
      await db.execute('ALTER TABLE categories ADD COLUMN is_deleted BOOLEAN DEFAULT 0');
    }
    if (oldVersion < 11) {
      await db.execute('ALTER TABLE categories ADD COLUMN user_id TEXT');
      await db.execute('ALTER TABLE categories ADD COLUMN icon TEXT');
      await db.execute('ALTER TABLE categories ADD COLUMN color TEXT');

      // Migrate existing categories
      await db.execute("UPDATE categories SET icon = 'health', color = '#4CAF50' WHERE emoji = '🍀' OR name = 'Health'");
      await db.execute("UPDATE categories SET icon = 'finance', color = '#85bb65' WHERE emoji = '💰' OR name = 'Finance'");
      await db.execute("UPDATE categories SET icon = 'productivity', color = '#2196F3' WHERE emoji = '🎯' OR name = 'Productivity'");
      await db.execute("UPDATE categories SET icon = 'fitness', color = '#FF9800' WHERE emoji = '💪' OR name = 'Fitness'");
      await db.execute("UPDATE categories SET icon = 'hobbies', color = '#9C27B0' WHERE emoji = '🎨' OR name = 'Hobbies'");
      await db.execute("UPDATE categories SET icon = 'other', color = '#9E9E9E' WHERE icon IS NULL OR icon = ''");
    }
    if (oldVersion < 12) {
      await db.execute("UPDATE categories SET is_deleted = 1 WHERE LOWER(name) IN ('health', 'fitness', 'mindfulness')");
    }
    if (oldVersion < 13) {
      // Gamification columns — safe defaults for existing users
      await db.execute('ALTER TABLE trackers ADD COLUMN is_core INTEGER DEFAULT 0');
      await db.execute("ALTER TABLE trackers ADD COLUMN frequency_type TEXT DEFAULT 'daily'");
      await db.execute('ALTER TABLE trackers ADD COLUMN target_logs_per_period INTEGER DEFAULT 1');
      await db.execute('ALTER TABLE trackers ADD COLUMN last_logged_at TEXT');
    }
    if (oldVersion < 14) {
      await db.execute('ALTER TABLE trackers ADD COLUMN target_field_id TEXT DEFAULT NULL');
      await db.execute("ALTER TABLE trackers ADD COLUMN goal_mode TEXT DEFAULT 'log_count'");
      await db.execute('ALTER TABLE trackers ADD COLUMN end_goal NUMERIC DEFAULT NULL');
      await db.execute('ALTER TABLE trackers ADD COLUMN final_time_days INTEGER DEFAULT NULL');
      await db.execute('ALTER TABLE trackers ADD COLUMN current_streak INTEGER DEFAULT 0');
      await db.execute('ALTER TABLE trackers ADD COLUMN max_streak INTEGER DEFAULT 0');
      await db.execute('ALTER TABLE trackers ADD COLUMN total_logs INTEGER DEFAULT 0');
      await db.execute('''
        CREATE TABLE IF NOT EXISTS tracker_achievements (
          id TEXT PRIMARY KEY,
          tracker_id TEXT NOT NULL,
          user_id TEXT NOT NULL,
          title TEXT NOT NULL,
          description TEXT NOT NULL,
          coin_reward INTEGER NOT NULL,
          trophy_reward INTEGER NOT NULL,
          condition_type TEXT NOT NULL,
          target_value NUMERIC NOT NULL,
          is_unlocked BOOLEAN DEFAULT 0,
          unlocked_at TEXT
        )
      ''');
    }
  }

  Future _onConfigure(Database db) async {
    await db.execute('PRAGMA foreign_keys = ON');
  }

  Future _createDB(Database db, int version) async {
    await db.execute('''
      CREATE TABLE categories (
        id TEXT PRIMARY KEY,
        user_id TEXT,
        name TEXT NOT NULL,
        icon TEXT NOT NULL,
        color TEXT NOT NULL,
        is_deleted BOOLEAN DEFAULT 0,
        created_at DATETIME DEFAULT CURRENT_TIMESTAMP
      )
    ''');

    await db.execute('''
      CREATE TABLE trackers (
        id TEXT PRIMARY KEY,
        name TEXT NOT NULL,
        description TEXT,
        schema TEXT NOT NULL,
        notification_routine TEXT,
        notifications_enabled BOOLEAN DEFAULT 0,
        category_id TEXT,
        pinned BOOLEAN DEFAULT 0,
        notification_type INTEGER DEFAULT 0,
        custom_msg_text TEXT,
        scheduled_time TEXT,
        sharable_id TEXT,
        routines_generated INTEGER DEFAULT 0,
        free_routines_generated INTEGER DEFAULT 0,
        created_at DATETIME DEFAULT CURRENT_TIMESTAMP,
        is_deleted BOOLEAN DEFAULT 0,
        is_core INTEGER DEFAULT 0,
        frequency_type TEXT DEFAULT 'daily',
        target_logs_per_period INTEGER DEFAULT 1,
        last_logged_at TEXT,
        target_field_id TEXT,
        goal_mode TEXT DEFAULT 'log_count',
        end_goal NUMERIC,
        start_goal NUMERIC,
        activity_type TEXT DEFAULT 'general',
        final_time_days INTEGER,
        current_streak INTEGER DEFAULT 0,
        max_streak INTEGER DEFAULT 0,
        total_logs INTEGER DEFAULT 0,
        goal_set_at TEXT
      )
    ''');

    await db.execute('''
      CREATE TABLE entries (
        id TEXT PRIMARY KEY,
        tracker_id TEXT NOT NULL,
        data TEXT NOT NULL,
        created_at DATETIME DEFAULT CURRENT_TIMESTAMP,
        is_deleted BOOLEAN DEFAULT 0,
        FOREIGN KEY (tracker_id) REFERENCES trackers(id) ON DELETE CASCADE
      )
    ''');

    await db.execute('''
      CREATE TABLE tracker_analyses (
        id TEXT PRIMARY KEY,
        tracker_id TEXT NOT NULL,
        analysis_data TEXT NOT NULL,
        created_at DATETIME DEFAULT CURRENT_TIMESTAMP,
        FOREIGN KEY (tracker_id) REFERENCES trackers(id) ON DELETE CASCADE
      )
    ''');

    await db.execute('''
      CREATE TABLE overall_analyses (
        id TEXT PRIMARY KEY,
        analysis_data TEXT NOT NULL,
        created_at DATETIME DEFAULT CURRENT_TIMESTAMP
      )
    ''');

    await db.execute('''
      CREATE TABLE IF NOT EXISTS metadata (
        key TEXT PRIMARY KEY,
        value TEXT NOT NULL
      )
    ''');

    await db.execute('''
      CREATE TABLE IF NOT EXISTS sync_queue (
        id TEXT PRIMARY KEY,
        entity_type TEXT NOT NULL,
        entity_id TEXT NOT NULL,
        operation TEXT NOT NULL,
        payload TEXT NOT NULL,
        retry_count INTEGER DEFAULT 0,
        created_at DATETIME DEFAULT CURRENT_TIMESTAMP
      )
    ''');

    await db.execute('''
      CREATE TABLE IF NOT EXISTS tracker_achievements (
        id TEXT PRIMARY KEY,
        tracker_id TEXT NOT NULL,
        user_id TEXT NOT NULL,
        title TEXT NOT NULL,
        description TEXT NOT NULL,
        coin_reward INTEGER NOT NULL,
        trophy_reward INTEGER NOT NULL,
        condition_type TEXT NOT NULL,
        target_value NUMERIC NOT NULL,
        is_unlocked BOOLEAN DEFAULT 0,
        unlocked_at TEXT,
        deadline TEXT
      )
    ''');

    await db.execute('''
      CREATE TABLE IF NOT EXISTS tracker_goals (
        id TEXT PRIMARY KEY,
        tracker_id TEXT NOT NULL,
        target_field_id TEXT,
        goal_mode TEXT DEFAULT 'log_count',
        end_goal REAL,
        start_goal REAL DEFAULT 0.0,
        activity_type TEXT DEFAULT 'general',
        final_time_days INTEGER,
        goal_set_at TEXT,
        is_deleted INTEGER DEFAULT 0,
        UNIQUE(tracker_id, target_field_id)
      )
    ''');

    // Seed Categories
    await _seedCategories(db);
  }

  @override
  Future<List<Category>> getCategories() async {
    final db = await database;
    final result = await db.query(
      'categories', 
      where: 'is_deleted = 0',
      orderBy: 'name ASC'
    );
    return result.map((json) => Category.fromMap(json)).toList();
  }

  Future<Category?> getCategory(String id) async {
    final db = await database;
    final result = await db.query('categories', where: 'id = ?', whereArgs: [id]);
    if (result.isNotEmpty) {
      return Category.fromMap(result.first);
    }
    return null;
  }

  @override
  Future<Category> addCategory(String name, String icon, String color) async {
    final db = await database;
    final userId = Supabase.instance.client.auth.currentUser?.id;
    final category = Category(
      id: uuid.v4(),
      userId: userId,
      name: name,
      icon: icon,
      color: color,
      createdAt: DateTime.now(),
    );
    await db.insert('categories', category.toMap());
    return category;
  }

  @override
  Future<void> deleteCategory(String id) async {
    final db = await database;
    await db.update(
      'categories',
      {'is_deleted': 1},
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  Future<List<String>> getDeletedCategories() async {
    final db = await database;
    final result = await db.query('categories', columns: ['id'], where: 'is_deleted = 1');
    return result.map((row) => row['id'] as String).toList();
  }

  Future<void> permanentlyDeleteCategory(String id) async {
    final db = await database;
    await db.delete('categories', where: 'id = ?', whereArgs: [id]);
  }

  Future<void> recalculateTrackerStats(String trackerId) async {
    try {
      final db = await database;
      final entries = await db.query(
        'entries',
        where: 'tracker_id = ? AND (is_deleted = 0 OR is_deleted IS NULL)',
        whereArgs: [trackerId],
        orderBy: "COALESCE(system_created_at, created_at) ASC",
      );

      final totalLogs = entries.length;
      int currentStreak = 0;
      int maxStreak = 0;
      DateTime? lastLoggedAt;

      DateTime? prevDate;
      for (var entry in entries) {
        final rawDate = entry['system_created_at'] ?? entry['created_at'];
        if (rawDate != null) {
          final dt = DateTime.tryParse(rawDate.toString());
          if (dt != null) {
            final dateOnly = DateTime(dt.year, dt.month, dt.day);
            lastLoggedAt = dt;
            if (prevDate == null) {
              currentStreak = 1;
            } else {
              final diff = dateOnly.difference(prevDate).inDays;
              if (diff == 1) {
                currentStreak++;
              } else if (diff > 1) {
                currentStreak = 1;
              }
            }
            prevDate = dateOnly;
            if (currentStreak > maxStreak) {
              maxStreak = currentStreak;
            }
          }
        }
      }

      await db.update(
        'trackers',
        {
          'total_logs': totalLogs,
          'current_streak': currentStreak,
          'max_streak': maxStreak,
          if (lastLoggedAt != null) 'last_logged_at': lastLoggedAt.toIso8601String(),
        },
        where: 'id = ?',
        whereArgs: [trackerId],
      );
    } catch (e) {
      developer.log('Error recalculating tracker stats for $trackerId: $e', name: 'Database');
    }
  }

  @override
  Future<List<Tracker>> getTrackers() async {
    final db = await database;
    final result = await db.query(
      'trackers',
      where: 'is_deleted = 0',
      orderBy: 'created_at DESC',
    );
    final List<Tracker> trackers = [];
    for (var row in result) {
      final trackerId = row['id'] as String;
      
      // Self-heal tracker statistics if entries exist but total_logs in DB is 0
      final rawTotalLogs = (row['total_logs'] as num?)?.toInt() ?? 0;
      if (rawTotalLogs == 0) {
        final entryCheck = await db.query(
          'entries',
          where: 'tracker_id = ? AND (is_deleted = 0 OR is_deleted IS NULL)',
          whereArgs: [trackerId],
          limit: 1,
        );
        if (entryCheck.isNotEmpty) {
          await recalculateTrackerStats(trackerId);
          final refreshed = await db.query('trackers', where: 'id = ?', whereArgs: [trackerId]);
          if (refreshed.isNotEmpty) {
            row = refreshed.first;
          }
        }
      }

      List<TrackerGoal> goalsList = [];
      try {
        final goalsResult = await db.query('tracker_goals', where: 'tracker_id = ? AND (is_deleted = 0 OR is_deleted IS NULL)', whereArgs: [trackerId]);
        goalsList = goalsResult.map((g) => TrackerGoal.fromMap(g)).toList();
      } catch (_) {}
      
      final mapCopy = Map<String, dynamic>.from(row);
      mapCopy['active_goals'] = goalsList.map((g) => g.toMap()).toList();
      trackers.add(Tracker.fromMap(mapCopy));
    }
    return trackers;
  }

  @override
  Future<Tracker?> getTracker(String id) async {
    final db = await database;
    var result = await db.query('trackers', where: 'id = ?', whereArgs: [id]);
    if (result.isNotEmpty) {
      var row = result.first;
      final rawTotalLogs = (row['total_logs'] as num?)?.toInt() ?? 0;
      if (rawTotalLogs == 0) {
        final entryCheck = await db.query(
          'entries',
          where: 'tracker_id = ? AND (is_deleted = 0 OR is_deleted IS NULL)',
          whereArgs: [id],
          limit: 1,
        );
        if (entryCheck.isNotEmpty) {
          await recalculateTrackerStats(id);
          final refreshed = await db.query('trackers', where: 'id = ?', whereArgs: [id]);
          if (refreshed.isNotEmpty) {
            row = refreshed.first;
          }
        }
      }

      List<TrackerGoal> goalsList = [];
      try {
        final goalsResult = await db.query('tracker_goals', where: 'tracker_id = ? AND (is_deleted = 0 OR is_deleted IS NULL)', whereArgs: [id]);
        goalsList = goalsResult.map((g) => TrackerGoal.fromMap(g)).toList();
      } catch (_) {}
      
      final mapCopy = Map<String, dynamic>.from(row);
      mapCopy['active_goals'] = goalsList.map((g) => g.toMap()).toList();
      return Tracker.fromMap(mapCopy);
    }
    return null;
  }

  @override
  Future<Tracker> addTracker({
    required String name,
    required String description,
    required List<TrackerField> fields,
    String? categoryId,
  }) async {
    final db = await database;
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
    await db.insert('trackers', tracker.toMap());

    // Create the creation trophy achievement!
    await db.insert('tracker_achievements', {
      'id': uuid.v4(),
      'tracker_id': tracker.id,
      'user_id': 'local_user',
      'title': 'Tracker Architect',
      'description': 'Create a new tracker for customized logs',
      'coin_reward': 0,
      'trophy_reward': 1,
      'condition_type': 'creation',
      'target_value': 1.0,
      'is_unlocked': 1,
      'unlocked_at': DateTime.now().toIso8601String(),
    });

    return tracker;
  }

  @override
  Future<Tracker> updateTracker(Tracker tracker) async {
    final db = await database;
    await db.update(
      'trackers',
      tracker.toMap(),
      where: 'id = ?',
      whereArgs: [tracker.id],
    );
    return tracker;
  }

  @override
  Future<void> deleteTracker(String id) async {
    final db = await database;
    await db.update(
      'trackers',
      {'is_deleted': 1},
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  Future<List<String>> getDeletedTrackers() async {
    final db = await database;
    final result = await db.query('trackers', columns: ['id'], where: 'is_deleted = 1');
    return result.map((row) => row['id'] as String).toList();
  }

  Future<void> permanentlyDeleteTracker(String id) async {
    final db = await database;
    await db.delete('trackers', where: 'id = ?', whereArgs: [id]);
  }

  @override
  Future<int> getTrackersCount() async {
    final db = await database;
    final result = await db.rawQuery('SELECT COUNT(*) as count FROM trackers WHERE is_deleted = 0');
    return Sqflite.firstIntValue(result) ?? 0;
  }

  @override
  Future<List<Entry>> getEntries(String trackerId) async {
    final db = await database;
    final result = await db.query(
      'entries',
      where: 'tracker_id = ? AND is_deleted = 0',
      whereArgs: [trackerId],
      orderBy: 'created_at DESC',
    );
    return result.map((json) => Entry.fromMap(json)).toList();
  }

  @override
  Future<List<Entry>> getEntriesSorted({
    required String trackerId,
    required String fieldId,
    required bool ascending,
  }) async {
    final db = await database;
    final orderStr = ascending ? 'ASC' : 'DESC';
    // Use json_extract for dynamic sorting on the 'data' column (values column in Entry model)
    final result = await db.query(
      'entries',
      where: 'tracker_id = ? AND is_deleted = 0',
      whereArgs: [trackerId],
      orderBy: "json_extract(data, '\$.$fieldId') $orderStr",
    );
    return result.map((json) => Entry.fromMap(json)).toList();
  }

  @override
  Future<List<Entry>> getRecentEntries() async {
    final db = await database;
    final result = await db.query(
      'entries',
      where: 'is_deleted = 0',
      orderBy: 'created_at DESC',
    );
    return result.map((json) => Entry.fromMap(json)).toList();
  }

  @override
  Future<Entry> addEntry(String trackerId, Map<String, dynamic> values, {DateTime? createdAt}) async {
    final db = await database;
    final effectiveCreatedAt = createdAt ?? DateTime.now();
    final entry = Entry(
      id: uuid.v4(),
      trackerId: trackerId,
      values: values,
      createdAt: effectiveCreatedAt,
      systemCreatedAt: effectiveCreatedAt,
    );
    final map = entry.toMap();
    map['system_created_at'] = effectiveCreatedAt.toIso8601String();
    await db.insert('entries', map);
    return entry;
  }

  @override
  Future<Entry> updateEntry(Entry entry) async {
    final db = await database;
    await db.update(
      'entries',
      entry.toMap(),
      where: 'id = ?',
      whereArgs: [entry.id],
    );
    return entry;
  }

  @override
  Future<void> deleteEntry(String id) async {
    final db = await database;
    await db.update(
      'entries',
      {'is_deleted': 1},
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  Future<List<String>> getDeletedEntries() async {
    final db = await database;
    final result = await db.query('entries', columns: ['id'], where: 'is_deleted = 1');
    return result.map((row) => row['id'] as String).toList();
  }

  Future<void> permanentlyDeleteEntry(String id) async {
    final db = await database;
    await db.delete('entries', where: 'id = ?', whereArgs: [id]);
  }

  @override
  Future<void> clearAllData() async {
    final db = await database;
    await db.delete('trackers');
    await db.delete('categories');
    await db.delete('entries');
    await db.delete('tracker_analyses');
    await db.delete('overall_analyses');
    await db.delete('sync_queue');
    await db.delete('metadata');
    await _seedCategories(db);
  }

  @override
  Future<void> saveAnalysis(TrackerAnalysis analysis) async {
    final db = await database;
    await db.insert(
      'tracker_analyses',
      analysis.toMap(),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  @override
  Future<List<TrackerAnalysis>> getAnalysesForTracker(String trackerId) async {
    final db = await database;
    final result = await db.query(
      'tracker_analyses',
      where: 'tracker_id = ?',
      whereArgs: [trackerId],
      orderBy: 'created_at DESC',
    );
    return result.map((json) => TrackerAnalysis.fromMap(json)).toList();
  }

  @override
  Future<void> saveOverallAnalysis(TrackerAnalysis analysis) async {
    final db = await database;
    await db.insert('overall_analyses', {
      'id': analysis.id,
      'analysis_data': analysis.analysisData,
      'created_at': analysis.createdAt.toIso8601String(),
    }, conflictAlgorithm: ConflictAlgorithm.replace);
  }

  @override
  Future<List<TrackerAnalysis>> getOverallAnalyses() async {
    final db = await database;
    final result = await db.query(
      'overall_analyses',
      orderBy: 'created_at DESC',
    );
    return result.map((json) {
      return TrackerAnalysis(
        id: json['id'] as String,
        trackerId: 'OVERALL',
        analysisData: json['analysis_data'] as String,
        createdAt: DateTime.parse(json['created_at'] as String),
      );
    }).toList();
  }

  @override
  Future<void> deleteOverallAnalysis(String id) async {
    final db = await database;
    await db.delete(
      'overall_analyses',
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  @override
  Future<String?> getMetadata(String key) async {
    final db = await database;
    final result = await db.query(
      'metadata',
      where: 'key = ?',
      whereArgs: [key],
    );
    if (result.isNotEmpty) {
      return result.first['value'] as String?;
    }
    return null;
  }

  @override
  Future<void> setMetadata(String key, String value) async {
    final db = await database;
    await db.insert('metadata', {
      'key': key,
      'value': value,
    }, conflictAlgorithm: ConflictAlgorithm.replace);
  }

  @override
  Future<void> syncCategory(Category category) async {
    final db = await database;
    await db.insert('categories', category.toMap(), conflictAlgorithm: ConflictAlgorithm.replace);
  }

  @override
  Future<void> syncTracker(Tracker tracker) async {
    final db = await database;
    await db.insert('trackers', tracker.toMap(), conflictAlgorithm: ConflictAlgorithm.replace);

    // Sync all active goals attached to this tracker into tracker_goals table
    for (var goal in tracker.activeGoals) {
      final conditionSuffix = goal.targetFieldId ?? 'consistency';
      final goalId = '${tracker.id}_$conditionSuffix';
      await db.insert('tracker_goals', {
        'id': goal.id.isNotEmpty ? goal.id : goalId,
        'tracker_id': tracker.id,
        'target_field_id': goal.targetFieldId,
        'goal_mode': goal.goalMode,
        'end_goal': goal.endGoal,
        'start_goal': goal.startGoal,
        'activity_type': goal.activityType,
        'final_time_days': goal.finalTimeDays,
        'goal_set_at': goal.goalSetAt.toIso8601String(),
        'is_deleted': 0,
      }, conflictAlgorithm: ConflictAlgorithm.replace);
    }
  }

  @override
  Future<void> syncEntry(Entry entry) async {
    final db = await database;
    final map = entry.toMap();
    final effectiveDate = entry.systemCreatedAt ?? entry.createdAt;
    map['system_created_at'] = effectiveDate.toIso8601String();
    map['created_at'] = entry.createdAt.toIso8601String();
    await db.insert('entries', map, conflictAlgorithm: ConflictAlgorithm.replace);
  }

  Future<void> syncGoal(TrackerGoal goal) async {
    final db = await database;
    await db.insert('tracker_goals', {
      'id': goal.id,
      'tracker_id': goal.trackerId,
      'target_field_id': goal.targetFieldId,
      'goal_mode': goal.goalMode,
      'end_goal': goal.endGoal,
      'start_goal': goal.startGoal,
      'activity_type': goal.activityType,
      'final_time_days': goal.finalTimeDays,
      'goal_set_at': goal.goalSetAt.toIso8601String(),
      'is_deleted': 0,
    }, conflictAlgorithm: ConflictAlgorithm.replace);
  }

  Future<void> syncAchievement(TrackerAchievement ach) async {
    final db = await database;
    await db.insert('tracker_achievements', ach.toMap(), conflictAlgorithm: ConflictAlgorithm.replace);
  }

  @override
  Future<int> getTotalUniqueLoggedDays() async {
    final db = await database;
    final result = await db.rawQuery('''
      SELECT COUNT(DISTINCT substr(COALESCE(created_at, system_created_at), 1, 10)) as count
      FROM entries
      WHERE is_deleted = 0
    ''');
    return Sqflite.firstIntValue(result) ?? 0;
  }

  @override
  Future<void> wipeDatabase() async {
    final db = await database;
    await db.transaction((txn) async {
      await txn.delete('entries');
      await txn.delete('tracker_goals');
      await txn.delete('tracker_achievements');
      await txn.delete('tracker_analyses');
      await txn.delete('overall_analyses');
      await txn.delete('trackers');
      await txn.delete('categories');
      await txn.delete('metadata');
    });
  }

  @override
  Future<String?> uploadImage(String path, String fileName) async {
    return path;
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
    final db = await database;
    final DateTime goalSetAt = DateTime.now();
    
    // Delete existing local achievements for this specific metric/field
    final conditionSuffix = targetFieldId ?? 'consistency';
    await db.delete(
      'tracker_achievements', 
      where: 'tracker_id = ? AND condition_type LIKE ?', 
      whereArgs: [trackerId, '%_$conditionSuffix'],
    );

    double baseline = startGoal ?? 0.0;
    double delta = (endGoal - baseline).abs();
    bool isLosing = endGoal < baseline;

    int expectedLogs = goalMode == 'log_count' ? endGoal.toInt() : finalTimeDays;
    bool qualifies = (finalTimeDays >= 7 && expectedLogs >= 7);

    String fieldLabel = 'entries';
    if (goalMode == 'accumulated_sum') {
      fieldLabel = 'accumulated value';
    } else if (goalMode == 'target_value') {
      fieldLabel = 'target value';
    }

    final batch = db.batch();

    if (qualifies) {
      // 1. Consistency Streaks (only if consistency goal is being set, meaning targetFieldId is null)
      if (targetFieldId == null) {
        int weeks = (finalTimeDays / 7).floor().clamp(1, 12);
        for (int w = 1; w <= weeks; w++) {
          final deadline = goalSetAt.add(Duration(days: w * 7));
          batch.insert('tracker_achievements', {
            'id': uuid.v4(),
            'tracker_id': trackerId,
            'user_id': 'local_user',
            'title': 'Consistency Milestone: Week $w',
            'description': 'Maintain a ${w * 7}-day logging journey',
            'coin_reward': 0,
            'trophy_reward': 1,
            'condition_type': 'streak_consistency',
            'target_value': (w * 7).toDouble(),
            'is_unlocked': 0,
            'deadline': deadline.toIso8601String(),
          });
        }
      }

      // 2. Main Milestones: based on difficulty class (activityType)
      final bool isHighDiffGoal = activityType.startsWith('finance') || activityType == 'business' || finalTimeDays > 60;
      if (isHighDiffGoal) {
        // High Difficulty Road (4 Milestones: 25%, 50%, 75%, 100%)
        final steps = [0.25, 0.50, 0.75, 1.0];
        final titles = ['Bronze Milestone', 'Silver Milestone', 'Gold Milestone', 'Diamond Milestone'];
        final trophies = [1, 1, 1, 2];

        for (int i = 0; i < 4; i++) {
          double targetVal;
          if (goalMode == 'log_count') {
            targetVal = baseline + (delta * steps[i]);
          } else {
            targetVal = isLosing ? (baseline - delta * steps[i]) : (baseline + delta * steps[i]);
          }
          final deadline = goalSetAt.add(Duration(days: (finalTimeDays * steps[i]).round()));
          batch.insert('tracker_achievements', {
            'id': uuid.v4(),
            'tracker_id': trackerId,
            'user_id': 'local_user',
            'title': titles[i],
            'description': 'Reach ${(steps[i] * 100).toInt()}% of your $fieldLabel goal (${targetVal.toStringAsFixed(targetVal % 1 == 0 ? 0 : 1)})',
            'coin_reward': 0,
            'trophy_reward': trophies[i],
            'condition_type': '${goalMode}_$conditionSuffix',
            'target_value': targetVal,
            'is_unlocked': 0,
            'deadline': deadline.toIso8601String(),
          });
        }
      } else {
        // Standard Road (3 Milestones: 35%, 70%, 100%)
        final steps = [0.35, 0.70, 1.0];
        final titles = ['Bronze Milestone', 'Silver Milestone', 'Gold Milestone'];
        final trophies = [1, 1, 1];

        for (int i = 0; i < 3; i++) {
          double targetVal;
          if (goalMode == 'log_count') {
            targetVal = baseline + (delta * steps[i]);
          } else {
            targetVal = isLosing ? (baseline - delta * steps[i]) : (baseline + delta * steps[i]);
          }
          final deadline = goalSetAt.add(Duration(days: (finalTimeDays * steps[i]).round()));
          batch.insert('tracker_achievements', {
            'id': uuid.v4(),
            'tracker_id': trackerId,
            'user_id': 'local_user',
            'title': titles[i],
            'description': 'Reach ${(steps[i] * 100).toInt()}% of your $fieldLabel goal (${targetVal.toStringAsFixed(targetVal % 1 == 0 ? 0 : 1)})',
            'coin_reward': 0,
            'trophy_reward': trophies[i],
            'condition_type': '${goalMode}_$conditionSuffix',
            'target_value': targetVal,
            'is_unlocked': 0,
            'deadline': deadline.toIso8601String(),
          });
        }
      }
    } else {
      // Casual / Fast Milestones (35%, 70%, 100%)
      final steps = [0.35, 0.70, 1.0];
      final titles = ['Bronze Milestone', 'Silver Milestone', 'Gold Milestone'];

      for (int i = 0; i < 3; i++) {
        double targetVal;
        if (goalMode == 'log_count') {
          targetVal = baseline + (delta * steps[i]);
        } else {
          targetVal = isLosing ? (baseline - delta * steps[i]) : (baseline + delta * steps[i]);
        }
        final deadline = goalSetAt.add(Duration(days: (finalTimeDays * steps[i]).round()));
        batch.insert('tracker_achievements', {
          'id': uuid.v4(),
          'tracker_id': trackerId,
          'user_id': 'local_user',
          'title': titles[i],
          'description': 'Reach ${(steps[i] * 100).toInt()}% of your $fieldLabel goal (${targetVal.toStringAsFixed(targetVal % 1 == 0 ? 0 : 1)})',
          'coin_reward': 0,
          'trophy_reward': 0,
          'condition_type': '${goalMode}_$conditionSuffix',
          'target_value': targetVal,
          'is_unlocked': 0,
          'deadline': deadline.toIso8601String(),
        });
      }
    }

    await batch.commit();

    // Delete existing goal for the SAME metric if it already exists (to update it)
    if (targetFieldId != null) {
      await db.delete(
        'tracker_goals',
        where: 'tracker_id = ? AND target_field_id = ?',
        whereArgs: [trackerId, targetFieldId],
      );
    } else {
      await db.delete(
        'tracker_goals',
        where: 'tracker_id = ? AND (target_field_id IS NULL OR target_field_id = "")',
        whereArgs: [trackerId],
      );
    }

    // Insert new goal into tracker_goals table
    final goalId = uuid.v4();
    await db.insert('tracker_goals', {
      'id': goalId,
      'tracker_id': trackerId,
      'target_field_id': targetFieldId,
      'goal_mode': goalMode,
      'end_goal': endGoal,
      'start_goal': startGoal ?? 0.0,
      'activity_type': activityType,
      'final_time_days': finalTimeDays,
      'goal_set_at': goalSetAt.toIso8601String(),
      'is_deleted': 0,
    });

    // Sync primary tracker table row for backwards compatibility
    await db.update(
      'trackers',
      {
        'end_goal': endGoal,
        'start_goal': startGoal ?? 0.0,
        'target_field_id': targetFieldId,
        'goal_mode': goalMode,
        'activity_type': activityType,
        'final_time_days': finalTimeDays,
        'goal_set_at': goalSetAt.toIso8601String(),
      },
      where: 'id = ?',
      whereArgs: [trackerId],
    );
  }

  @override
  Future<void> deleteTrackerGoal(String trackerId, String? targetFieldId) async {
    final db = await database;
    final conditionSuffix = targetFieldId ?? 'consistency';
    
    // Delete achievements associated with this metric
    await db.delete(
      'tracker_achievements',
      where: 'tracker_id = ? AND condition_type LIKE ?',
      whereArgs: [trackerId, '%_$conditionSuffix'],
    );
    
    // Delete the goal itself
    if (targetFieldId != null) {
      await db.delete(
        'tracker_goals',
        where: 'tracker_id = ? AND target_field_id = ?',
        whereArgs: [trackerId, targetFieldId],
      );
    } else {
      await db.delete(
        'tracker_goals',
        where: 'tracker_id = ? AND (target_field_id IS NULL OR target_field_id = "")',
        whereArgs: [trackerId],
      );
    }

    // Update trackers table row with next remaining goal or null
    final remaining = await db.query('tracker_goals', where: 'tracker_id = ? AND is_deleted = 0', whereArgs: [trackerId]);
    if (remaining.isNotEmpty) {
      final nextGoal = remaining.first;
      await db.update(
        'trackers',
        {
          'end_goal': nextGoal['end_goal'],
          'start_goal': nextGoal['start_goal'],
          'target_field_id': nextGoal['target_field_id'],
          'goal_mode': nextGoal['goal_mode'],
          'activity_type': nextGoal['activity_type'],
          'final_time_days': nextGoal['final_time_days'],
          'goal_set_at': nextGoal['goal_set_at'],
        },
        where: 'id = ?',
        whereArgs: [trackerId],
      );
    } else {
      await db.update(
        'trackers',
        {
          'end_goal': null,
          'start_goal': null,
          'target_field_id': null,
          'goal_mode': 'log_count',
          'activity_type': 'general',
          'final_time_days': null,
          'goal_set_at': null,
        },
        where: 'id = ?',
        whereArgs: [trackerId],
      );
    }
  }

  @override
  Future<List<TrackerAchievement>> getTrackerAchievements(String trackerId) async {
    final db = await database;
    final result = await db.query(
      'tracker_achievements',
      where: 'tracker_id = ?',
      whereArgs: [trackerId],
    );
    return result.map((row) => TrackerAchievement.fromMap(row)).toList();
  }

  @override
  Future<List<TrackerAchievement>> evaluateTrackerAchievements(String trackerId, String entryId) async {
    final db = await database;

    // Fetch tracker
    final trackers = await db.query('trackers', where: 'id = ?', whereArgs: [trackerId]);
    if (trackers.isEmpty) return [];
    final tMap = trackers.first;
    
    int currentStreak = (tMap['current_streak'] as num?)?.toInt() ?? 0;
    int maxStreak = (tMap['max_streak'] as num?)?.toInt() ?? 0;
    int totalLogs = (tMap['total_logs'] as num?)?.toInt() ?? 0;

    // Fetch entry details
    final entries = await db.query('entries', where: 'id = ?', whereArgs: [entryId]);
    if (entries.isEmpty) return [];
    final entryRow = entries.first;
    final entryCreatedAtRaw = entryRow['created_at'] ?? entryRow['system_created_at'];
    final entryCreatedAt = DateTime.parse(entryCreatedAtRaw.toString());
    final logDate = DateTime(entryCreatedAt.year, entryCreatedAt.month, entryCreatedAt.day);

    // Fetch previous entry
    final prevEntries = await db.query(
      'entries',
      where: 'tracker_id = ? AND id != ? AND is_deleted = 0',
      whereArgs: [trackerId, entryId],
      orderBy: "COALESCE(created_at, system_created_at) DESC",
      limit: 1,
    );

    if (prevEntries.isEmpty) {
      currentStreak = 1;
    } else {
      final prevDateRaw = prevEntries.first['created_at'] ?? prevEntries.first['system_created_at'];
      final prevCreatedAt = DateTime.parse(prevDateRaw.toString());
      final prevDate = DateTime(prevCreatedAt.year, prevCreatedAt.month, prevCreatedAt.day);
      final difference = logDate.difference(prevDate).inDays;
      if (difference == 1) {
        currentStreak++;
      } else if (difference > 1) {
        currentStreak = 1;
      }
    }

    if (currentStreak > maxStreak) {
      maxStreak = currentStreak;
    }
    totalLogs++;

    // Persist updated logs count and streak statistics directly into SQLite trackers table
    await db.update(
      'trackers',
      {
        'total_logs': totalLogs,
        'current_streak': currentStreak,
        'max_streak': maxStreak,
        'last_logged_at': logDate.toIso8601String(),
      },
      where: 'id = ?',
      whereArgs: [trackerId],
    );

    // 1. Fetch all active goals for this tracker to evaluate values
    final activeGoals = await db.query('tracker_goals', where: 'tracker_id = ? AND is_deleted = 0', whereArgs: [trackerId]);
    
    // Map to keep track of calculated evaluation values for each field
    final Map<String?, double> evalValues = {};
    
    for (var goalRow in activeGoals) {
      final goalFieldId = goalRow['target_field_id']?.toString();
      final goalMode = goalRow['goal_mode']?.toString() ?? 'log_count';
      final goalSetAtStr = goalRow['goal_set_at']?.toString();
      final DateTime? goalSetAt = goalSetAtStr != null ? DateTime.tryParse(goalSetAtStr) : null;
      
      if (goalFieldId == null || goalMode == 'log_count') {
        final logsQuery = await db.query('entries', where: 'tracker_id = ? AND is_deleted = 0', whereArgs: [trackerId]);
        double count = 0;
        for (var row in logsQuery) {
          final rowCreatedAtStr = (row['system_created_at'] ?? row['created_at'])?.toString();
          if (rowCreatedAtStr != null && goalSetAt != null) {
            final rowCreatedAt = DateTime.tryParse(rowCreatedAtStr);
            if (rowCreatedAt != null && rowCreatedAt.isBefore(goalSetAt)) {
              continue;
            }
          }
          count++;
        }
        final startGoal = goalRow['start_goal'] != null ? (goalRow['start_goal'] as num).toDouble() : 0.0;
        evalValues[goalFieldId] = startGoal + count;
      } else {
        Map<String, dynamic> entryData = {};
        try {
          entryData = jsonDecode(entryRow['data'].toString()) as Map<String, dynamic>;
        } catch (_) {}
        final currentValue = double.tryParse(entryData[goalFieldId]?.toString() ?? '') ?? 0.0;
        
        final startGoal = goalRow['start_goal'] != null ? (goalRow['start_goal'] as num).toDouble() : 0.0;
        final endGoal = goalRow['end_goal'] != null ? (goalRow['end_goal'] as num).toDouble() : 0.0;
        final bool isLosing = endGoal < startGoal;

        if (goalMode == 'accumulated_sum') {
          final allLogs = await db.query('entries', where: 'tracker_id = ? AND is_deleted = 0', whereArgs: [trackerId]);
          double sum = 0;
          for (var row in allLogs) {
            final rowCreatedAtStr = (row['system_created_at'] ?? row['created_at'])?.toString();
            if (rowCreatedAtStr != null && goalSetAt != null) {
              final rowCreatedAt = DateTime.tryParse(rowCreatedAtStr);
              if (rowCreatedAt != null && rowCreatedAt.isBefore(goalSetAt)) {
                continue; // Skip logs created before this goal was configured
              }
            }
            try {
              final data = jsonDecode(row['data'].toString()) as Map<String, dynamic>;
              sum += double.tryParse(data[goalFieldId]?.toString() ?? '') ?? 0.0;
            } catch (_) {}
          }
          evalValues[goalFieldId] = isLosing ? (startGoal - sum) : (startGoal + sum);
        } else {
          evalValues[goalFieldId] = currentValue;
        }
      }
    }

    // Scan achievements
    final locked = await db.query(
      'tracker_achievements',
      where: 'tracker_id = ? AND is_unlocked = 0',
      whereArgs: [trackerId],
    );

    final List<TrackerAchievement> newlyUnlocked = [];
    final List<String> unlockIds = [];
    int earnedTrophies = 0;

    for (var row in locked) {
      final ach = TrackerAchievement.fromMap(row);
      bool met = false;
      
      // Parse condition type (e.g. 'streak_consistency', 'accumulated_sum_field-id', 'target_value_field-id')
      final condType = ach.conditionType;

      if (condType == 'streak' || condType == 'streak_consistency') {
        met = currentStreak >= ach.targetValue;
      } else if (condType == 'log_count') {
        met = totalLogs >= ach.targetValue;
      } else {
        // Find which field this achievement is bound to
        String? targetField;
        if (condType.startsWith('accumulated_sum_')) {
          targetField = condType.substring('accumulated_sum_'.length);
        } else if (condType.startsWith('target_value_')) {
          targetField = condType.substring('target_value_'.length);
        } else if (condType.startsWith('log_count_')) {
          targetField = condType.substring('log_count_'.length);
        }
        
        if (targetField == 'consistency') {
          targetField = null;
        }
        
        // Find matching goal info to determine direction (isLosing)
        final matchingGoal = activeGoals.firstWhere(
          (g) => g['target_field_id']?.toString() == targetField,
          orElse: () => {},
        );
        
        if (matchingGoal.isNotEmpty) {
          final double? endGoal = matchingGoal['end_goal'] != null ? (matchingGoal['end_goal'] as num).toDouble() : null;
          final double? startGoal = matchingGoal['start_goal'] != null ? (matchingGoal['start_goal'] as num).toDouble() : null;
          bool isLosing = false;
          if (endGoal != null && startGoal != null) {
            isLosing = endGoal < startGoal;
          }
          
          final evaluationValue = evalValues[targetField] ?? 0.0;
          if (isLosing) {
            met = evaluationValue <= ach.targetValue;
          } else {
            met = evaluationValue >= ach.targetValue;
          }
        }
      }

      if (met) {
        newlyUnlocked.add(ach);
        unlockIds.add(ach.id);
        earnedTrophies += ach.trophyReward;
      }
    }

    if (unlockIds.isNotEmpty) {
      await db.update('tracker_achievements', {
        'is_unlocked': 1,
        'unlocked_at': DateTime.now().toIso8601String(),
      }, where: 'id IN (${unlockIds.map((_) => '?').join(',')})', whereArgs: unlockIds);

      // Local trophies update
      final prefs = await SharedPreferences.getInstance();
      final localTrophies = prefs.getInt('cached_trophies') ?? 0;
      await prefs.setInt('cached_trophies', localTrophies + earnedTrophies);
    }

    return newlyUnlocked;
  }

  Future<void> _seedCategories(Database db) async {
    final batch = db.batch();
    batch.insert('categories', {
      'id': 'a2b25112-a123-4b68-b789-f07a8df6e622',
      'name': 'Finance',
      'icon': 'finance',
      'color': '#85bb65',
      'created_at': DateTime.now().toIso8601String(),
      'is_deleted': 0,
    }, conflictAlgorithm: ConflictAlgorithm.replace);
    batch.insert('categories', {
      'id': 'c1b18113-c123-4c68-c789-d07c8df6e633',
      'name': 'Productivity',
      'icon': 'productivity',
      'color': '#2196F3',
      'created_at': DateTime.now().toIso8601String(),
      'is_deleted': 0,
    }, conflictAlgorithm: ConflictAlgorithm.replace);
    batch.insert('categories', {
      'id': 'e1b19115-e123-4e68-e789-e07e8df6e655',
      'name': 'Hobbies',
      'icon': 'hobbies',
      'color': '#9C27B0',
      'created_at': DateTime.now().toIso8601String(),
      'is_deleted': 0,
    }, conflictAlgorithm: ConflictAlgorithm.replace);
    await batch.commit(noResult: true);
  }

  @override
  Future<int> getCalculatedTrophyCount() async {
    final db = await database;

    // Self-heal: ensure every existing tracker has its +1 Trophy 'Tracker Architect' creation achievement
    final allTrackers = await db.query('trackers', where: 'is_deleted = 0');
    for (var t in allTrackers) {
      final tId = t['id'] as String;
      final existingCreation = await db.query(
        'tracker_achievements',
        where: 'tracker_id = ? AND condition_type = "creation"',
        whereArgs: [tId],
      );
      if (existingCreation.isEmpty) {
        await db.insert('tracker_achievements', {
          'id': uuid.v4(),
          'tracker_id': tId,
          'user_id': 'local_user',
          'title': 'Tracker Architect',
          'description': 'Create a new tracker for customized logs',
          'coin_reward': 0,
          'trophy_reward': 1,
          'condition_type': 'creation',
          'target_value': 1.0,
          'is_unlocked': 1,
          'unlocked_at': DateTime.now().toIso8601String(),
        });
      }
    }

    final result = await db.rawQuery('''
      SELECT SUM(ta.trophy_reward) as total
      FROM tracker_achievements ta
      WHERE ta.is_unlocked = 1
    ''');
    final achTrophies = Sqflite.firstIntValue(result) ?? 0;

    // Add Quest Stage Milestones (1 trophy for every 7 cumulative active logged days)
    final totalDays = await getTotalUniqueLoggedDays();
    final questTrophies = totalDays ~/ 7;

    return achTrophies + questTrophies;
  }

  // ── HIGH-SPEED SYNC QUEUE OUTBOX ───────────────────────────────────────────
  Future<void> enqueueSync({
    required SyncEntityType entityType,
    required String entityId,
    required SyncOperation operation,
    required Map<String, dynamic> payload,
  }) async {
    try {
      final db = await database;
      final item = SyncQueueItem(
        id: uuid.v4(),
        entityType: entityType,
        entityId: entityId,
        operation: operation,
        payload: payload,
        createdAt: DateTime.now(),
      );
      await db.insert('sync_queue', {
        'id': item.id,
        'entity_type': item.entityType.name,
        'entity_id': item.entityId,
        'operation': item.operation.name,
        'payload': jsonEncode(item.payload),
        'created_at': item.createdAt.toIso8601String(),
        'retry_count': item.retryCount,
      }, conflictAlgorithm: ConflictAlgorithm.replace);
      developer.log('Enqueued sync mutation for ${item.entityType.name} (${item.operation.name})', name: 'Database');
    } catch (e) {
      developer.log('enqueueSync error: $e', name: 'Database');
    }
  }

  Future<List<SyncQueueItem>> getPendingSyncQueue({int limit = 50}) async {
    try {
      final db = await database;
      final rows = await db.query(
        'sync_queue',
        orderBy: 'created_at ASC',
        limit: limit,
      );
      return rows.map((row) {
        return SyncQueueItem(
          id: row['id'] as String,
          entityType: SyncEntityType.values.firstWhere((e) => e.name == row['entity_type']),
          entityId: row['entity_id'] as String,
          operation: SyncOperation.values.firstWhere((e) => e.name == row['operation']),
          payload: jsonDecode(row['payload'] as String) as Map<String, dynamic>,
          createdAt: DateTime.parse(row['created_at'] as String),
          retryCount: row['retry_count'] as int? ?? 0,
        );
      }).toList();
    } catch (e) {
      developer.log('getPendingSyncQueue error: $e', name: 'Database');
      return [];
    }
  }

  Future<void> markSyncQueueProcessed(List<String> ids) async {
    if (ids.isEmpty) return;
    try {
      final db = await database;
      await db.delete(
        'sync_queue',
        where: 'id IN (${List.filled(ids.length, '?').join(',')})',
        whereArgs: ids,
      );
    } catch (e) {
      developer.log('markSyncQueueProcessed error: $e', name: 'Database');
    }
  }

  Future<void> incrementSyncQueueRetry(String id) async {
    try {
      final db = await database;
      await db.rawUpdate(
        'UPDATE sync_queue SET retry_count = retry_count + 1 WHERE id = ?',
        [id],
      );
    } catch (e) {
      developer.log('incrementSyncQueueRetry error: $e', name: 'Database');
    }
  }

  Future<int> getPendingSyncQueueCount() async {
    try {
      final db = await database;
      final res = await db.rawQuery('SELECT COUNT(*) as count FROM sync_queue');
      return Sqflite.firstIntValue(res) ?? 0;
    } catch (e) {
      return 0;
    }
  }
}
