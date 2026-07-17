import 'dart:developer' as developer;
import 'package:sqflite/sqflite.dart';
import 'package:path/path.dart';
import 'package:uuid/uuid.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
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
      version: 13,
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
        last_logged_at TEXT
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

    // Seed Categories
    final batch = db.batch();
    batch.insert('categories', {
      'id': 'a2b25112-a123-4b68-b789-f07a8df6e622',
      'name': 'Finance',
      'icon': 'finance',
      'color': '#85bb65',
      'created_at': DateTime.now().toIso8601String(),
    });
    batch.insert('categories', {
      'id': 'c1b18113-c123-4c68-c789-d07c8df6e633',
      'name': 'Productivity',
      'icon': 'productivity',
      'color': '#2196F3',
      'created_at': DateTime.now().toIso8601String(),
    });
    batch.insert('categories', {
      'id': 'e1b19115-e123-4e68-e789-e07e8df6e655',
      'name': 'Hobbies',
      'icon': 'hobbies',
      'color': '#9C27B0',
      'created_at': DateTime.now().toIso8601String(),
    });
    await batch.commit(noResult: true);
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

  @override
  Future<List<Tracker>> getTrackers() async {
    final db = await database;
    final result = await db.query(
      'trackers',
      where: 'is_deleted = 0',
      orderBy: 'created_at DESC',
    );
    return result.map((json) => Tracker.fromMap(json)).toList();
  }

  @override
  Future<Tracker?> getTracker(String id) async {
    final db = await database;
    final result = await db.query('trackers', where: 'id = ?', whereArgs: [id]);
    if (result.isNotEmpty) {
      return Tracker.fromMap(result.first);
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
    await db.insert('entries', entry.toMap());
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
  }

  @override
  Future<void> syncEntry(Entry entry) async {
    final db = await database;
    await db.insert('entries', entry.toMap(), conflictAlgorithm: ConflictAlgorithm.replace);
  }

  @override
  Future<void> wipeDatabase() async {
    final db = await database;
    await db.transaction((txn) async {
      await txn.delete('entries');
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
}
