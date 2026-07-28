import 'dart:developer' as developer;
import 'dart:convert';
import 'package:sqflite/sqflite.dart';
import 'package:path/path.dart';
import 'package:uuid/uuid.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/models.dart';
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
      'coin_reward': 50,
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
    final sevenDaysAgo = DateTime.now().subtract(const Duration(days: 7));
    final result = await db.query(
      'entries',
      where: 'created_at >= ? AND is_deleted = 0',
      whereArgs: [sevenDaysAgo.toIso8601String()],
      orderBy: 'created_at DESC',
    );
    return result.map((json) => Entry.fromMap(json)).toList();
  }

  @override
  Future<Entry> addEntry(String trackerId, Map<String, dynamic> values, {DateTime? createdAt}) async {
    final db = await database;
    final entry = Entry(
      id: uuid.v4(),
      trackerId: trackerId,
      values: values,
      createdAt: createdAt ?? DateTime.now(),
    );
    final map = entry.toMap();
    map['system_created_at'] = DateTime.now().toIso8601String();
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
    await db.delete('entries');
    await db.delete('trackers');
    await db.delete('categories');
    await db.delete('tracker_analyses');
    await db.delete('overall_analyses');
    await db.delete('sync_queue');
    await db.delete('metadata');
    await db.delete('tracker_achievements');
    await db.delete('tracker_goals');
    await _seedCategories(db);
  }

  // ── ANALYSES (local-only) ───────────────────────────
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
  Future<void> deleteAnalysis(String id) async {
    final db = await database;
    await db.delete('tracker_analyses', where: 'id = ?', whereArgs: [id]);
  }

  @override
  Future<void> saveOverallAnalysis(TrackerAnalysis analysis) async {
    final db = await database;
    await db.insert(
      'overall_analyses',
      analysis.toMap(),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  @override
  Future<List<TrackerAnalysis>> getOverallAnalyses() async {
    final db = await database;
    final result = await db.query(
      'overall_analyses',
      orderBy: 'created_at DESC',
    );
    return result.map((json) => TrackerAnalysis.fromMap(json)).toList();
  }

  @override
  Future<void> deleteOverallAnalysis(String id) async {
    final db = await database;
    await db.delete('overall_analyses', where: 'id = ?', whereArgs: [id]);
  }

  // ── METADATA ──────────────────────────────────────────
  @override
  Future<String?> getMetadata(String key) async {
    final db = await database;
    final result = await db.query('metadata', where: 'key = ?', whereArgs: [key]);
    if (result.isNotEmpty) {
      return result.first['value'] as String;
    }
    return null;
  }

  @override
  Future<void> setMetadata(String key, String value) async {
    final db = await database;
    await db.insert(
      'metadata',
      {'key': key, 'value': value},
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  // ── SYNC QUEUE ──────────────────────────────────────────
  @override
  Future<void> enqueueSync({
    required String entityType,
    required String entityId,
    required String operation,
    required Map<String, dynamic> payload,
  }) async {
    final db = await database;
    final queueItem = SyncQueueItem(
      id: uuid.v4(),
      entityType: entityType,
      entityId: entityId,
      operation: operation,
      payload: jsonEncode(payload),
      createdAt: DateTime.now(),
    );
    await db.insert('sync_queue', queueItem.toMap());
  }

  @override
  Future<List<SyncQueueItem>> getSyncQueue() async {
    final db = await database;
    final result = await db.query('sync_queue', orderBy: 'created_at ASC');
    return result.map((json) => SyncQueueItem.fromMap(json)).toList();
  }

  @override
  Future<void> removeSyncQueueItem(String id) async {
    final db = await database;
    await db.delete('sync_queue', where: 'id = ?', whereArgs: [id]);
  }

  @override
  Future<void> incrementSyncRetry(String id) async {
    final db = await database;
    await db.rawUpdate(
      'UPDATE sync_queue SET retry_count = retry_count + 1 WHERE id = ?',
      [id],
    );
  }

  Future<void> syncTracker(Tracker tracker) async {
    final db = await database;
    await db.insert('trackers', tracker.toMap(), conflictAlgorithm: ConflictAlgorithm.replace);
  }

  Future<void> syncEntry(Entry entry) async {
    final db = await database;
    final map = entry.toMap();
    map['system_created_at'] = DateTime.now().toIso8601String();
    await db.insert('entries', map, conflictAlgorithm: ConflictAlgorithm.replace);
  }

  Future<void> syncCategory(Category category) async {
    final db = await database;
    await db.insert('categories', category.toMap(), conflictAlgorithm: ConflictAlgorithm.replace);
  }

  // ── GAMIFICATION & ACHIEVEMENTS ──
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
    final systemCreatedAtRaw = entryRow['system_created_at'] ?? entryRow['created_at'];
    final entryCreatedAt = DateTime.parse(systemCreatedAtRaw.toString());
    final logDate = DateTime(entryCreatedAt.year, entryCreatedAt.month, entryCreatedAt.day);

    // Fetch previous entry
    final prevEntries = await db.query(
      'entries',
      where: 'tracker_id = ? AND id != ? AND is_deleted = 0',
      whereArgs: [trackerId, entryId],
      orderBy: "COALESCE(system_created_at, created_at) DESC",
      limit: 1,
    );

    if (prevEntries.isEmpty) {
      currentStreak = 1;
    } else {
      final prevSystemRaw = prevEntries.first['system_created_at'] ?? prevEntries.first['created_at'];
      final prevCreatedAt = DateTime.parse(prevSystemRaw.toString());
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
    int earnedCoins = 0;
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
        earnedCoins += ach.coinReward;
        earnedTrophies += ach.trophyReward;
      }
    }

    if (unlockIds.isNotEmpty) {
      await db.update('tracker_achievements', {
        'is_unlocked': 1,
        'unlocked_at': DateTime.now().toIso8601String(),
      }, where: 'id IN (${unlockIds.map((_) => '?').join(',')})', whereArgs: unlockIds);

      // Local coins/trophies update
      final prefs = await SharedPreferences.getInstance();
      final localCoins = prefs.getInt('cached_coins') ?? 0;
      final localTrophies = prefs.getInt('cached_trophies') ?? 0;
      await prefs.setInt('cached_coins', localCoins + earnedCoins);
      await prefs.setInt('cached_trophies', localTrophies + earnedTrophies);
    }

    return newlyUnlocked;
  }

  Future<List<TrackerAchievement>> getTrackerAchievements(String trackerId) async {
    final db = await database;
    final result = await db.query(
      'tracker_achievements',
      where: 'tracker_id = ?',
      whereArgs: [trackerId],
    );
    return result.map((json) => TrackerAchievement.fromMap(json)).toList();
  }

  Future<List<TrackerAchievement>> getAllAchievements() async {
    final db = await database;
    final result = await db.query('tracker_achievements');
    return result.map((json) => TrackerAchievement.fromMap(json)).toList();
  }

  Future<int> getCalculatedTrophyCount() async {
    final db = await database;
    final unlocked = await db.rawQuery(
      'SELECT SUM(trophy_reward) as total FROM tracker_achievements WHERE is_unlocked = 1',
    );
    final count = Sqflite.firstIntValue(unlocked) ?? 0;
    return count;
  }

  Future<void> seedInitialAchievementsForTracker(String trackerId) async {
    final db = await database;

    // Check if achievements already exist for this tracker
    final existing = await db.query(
      'tracker_achievements',
      where: 'tracker_id = ?',
      whereArgs: [trackerId],
    );
    if (existing.isNotEmpty) return;

    final userId = Supabase.instance.client.auth.currentUser?.id ?? 'local_user';

    // Default template achievements
    final defaults = [
      {
        'id': uuid.v4(),
        'tracker_id': trackerId,
        'user_id': userId,
        'title': 'First Step',
        'description': 'Log your very first entry in this tracker',
        'coin_reward': 20,
        'trophy_reward': 1,
        'condition_type': 'log_count',
        'target_value': 1.0,
        'is_unlocked': 0,
      },
      {
        'id': uuid.v4(),
        'tracker_id': trackerId,
        'user_id': userId,
        'title': '3-Day Streak 🔥',
        'description': 'Maintain a 3-day logging streak',
        'coin_reward': 50,
        'trophy_reward': 2,
        'condition_type': 'streak_consistency',
        'target_value': 3.0,
        'is_unlocked': 0,
      },
      {
        'id': uuid.v4(),
        'tracker_id': trackerId,
        'user_id': userId,
        'title': '7-Day Master 🌟',
        'description': 'Maintain a 7-day logging streak',
        'coin_reward': 100,
        'trophy_reward': 3,
        'condition_type': 'streak_consistency',
        'target_value': 7.0,
        'is_unlocked': 0,
      },
      {
        'id': uuid.v4(),
        'tracker_id': trackerId,
        'user_id': userId,
        'title': 'Dedicated Tracker 🏆',
        'description': 'Log 30 total entries',
        'coin_reward': 200,
        'trophy_reward': 5,
        'condition_type': 'log_count',
        'target_value': 30.0,
        'is_unlocked': 0,
      },
    ];

    for (var ach in defaults) {
      await db.insert('tracker_achievements', ach);
    }
  }

  Future<void> seedGoalAchievementsForTracker(
    String trackerId,
    TrackerGoal goal,
  ) async {
    final db = await database;
    final userId = Supabase.instance.client.auth.currentUser?.id ?? 'local_user';

    final targetVal = goal.endGoal ?? 7.0;
    String condType = 'log_count';
    if (goal.targetFieldId != null && goal.targetFieldId!.isNotEmpty) {
      if (goal.goalMode == 'accumulated_sum') {
        condType = 'accumulated_sum_${goal.targetFieldId}';
      } else {
        condType = 'target_value_${goal.targetFieldId}';
      }
    }

    final achievementId = uuid.v4();
    final deadlineStr = goal.targetDate?.toIso8601String();

    await db.insert(
      'tracker_achievements',
      {
        'id': achievementId,
        'tracker_id': trackerId,
        'user_id': userId,
        'title': '🎯 Milestone Target: ${goal.endGoal?.toInt() ?? 7}',
        'description': 'Reach target milestone goal for this tracker',
        'coin_reward': goal.rewardCoins,
        'trophy_reward': 3,
        'condition_type': condType,
        'target_value': targetVal,
        'is_unlocked': 0,
        'deadline': deadlineStr,
      },
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }
}
