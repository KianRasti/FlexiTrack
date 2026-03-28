import 'package:sqflite/sqflite.dart';
import 'package:path/path.dart';
import 'dart:convert';
import 'package:uuid/uuid.dart';
import '../models/models.dart';

class DatabaseService {
  static final DatabaseService instance = DatabaseService._init();
  static Database? _database;
  final uuid = const Uuid();

  DatabaseService._init();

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
      version: 5,
      onCreate: _createDB,
      onUpgrade: _onUpgrade,
      onConfigure: _onConfigure,
    );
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
  }

  Future _onConfigure(Database db) async {
    await db.execute('PRAGMA foreign_keys = ON');
  }

  Future<List<Tracker>> getAllTrackers() async {
    final db = await database;
    final List<Map<String, dynamic>> maps = await db.query('trackers');
    return List.generate(maps.length, (i) => Tracker.fromMap(maps[i]));
  }

  Future _createDB(Database db, int version) async {
    await db.execute('''
      CREATE TABLE categories (
        id TEXT PRIMARY KEY,
        name TEXT NOT NULL,
        emoji TEXT NOT NULL,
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
        created_at DATETIME DEFAULT CURRENT_TIMESTAMP
      )
    ''');

    await db.execute('''
      CREATE TABLE entries (
        id TEXT PRIMARY KEY,
        tracker_id TEXT NOT NULL,
        data TEXT NOT NULL,
        created_at DATETIME DEFAULT CURRENT_TIMESTAMP,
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

    // Seed Categories (for new installs)
    final batch = db.batch();
    batch.insert('categories', {
      'id': uuid.v4(),
      'name': 'Health',
      'emoji': '🍀', // Updated from 🏥
      'created_at': DateTime.now().toIso8601String(),
    });
    batch.insert('categories', {
      'id': uuid.v4(),
      'name': 'Finance',
      'emoji': '💰',
      'created_at': DateTime.now().toIso8601String(),
    });
    batch.insert('categories', {
      'id': uuid.v4(),
      'name': 'Productivity',
      'emoji': '🎯', // Updated from ⏱️
      'created_at': DateTime.now().toIso8601String(),
    });
    batch.insert('categories', {
      'id': uuid.v4(),
      'name': 'Fitness',
      'emoji': '💪',
      'created_at': DateTime.now().toIso8601String(),
    });
    batch.insert('categories', {
      'id': uuid.v4(),
      'name': 'Hobbies',
      'emoji': '🎨',
      'created_at': DateTime.now().toIso8601String(),
    });
    await batch.commit(noResult: true);

    // Run migration for existing installs to update icons where names match
    await db.update(
      'categories',
      {'emoji': '🍀'},
      where: 'name = ?',
      whereArgs: ['Health'],
    );
    await db.update(
      'categories',
      {'emoji': '🎯'},
      where: 'name = ?',
      whereArgs: ['Productivity'],
    );
  }

  // Categories
  Future<String?> getMetadata(String key) async {
    final db = await instance.database;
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

  Future<void> setMetadata(String key, String value) async {
    final db = await instance.database;
    await db.insert('metadata', {
      'key': key,
      'value': value,
    }, conflictAlgorithm: ConflictAlgorithm.replace);
  }

  Future<List<Category>> getCategories() async {
    final db = await instance.database;
    final result = await db.query('categories', orderBy: 'name ASC');
    return result.map((json) => Category.fromMap(json)).toList();
  }

  Future<Category> addCategory(String name, String emoji) async {
    final db = await instance.database;
    final category = Category(
      id: uuid.v4(),
      name: name,
      emoji: emoji,
      createdAt: DateTime.now(),
    );
    await db.insert('categories', category.toMap());
    return category;
  }

  // ─── ANALYSES ─────────────────────────────────────────────────────────────
  Future<void> saveAnalysis(TrackerAnalysis analysis) async {
    final db = await instance.database;
    await db.insert(
      'tracker_analyses',
      analysis.toMap(),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<List<TrackerAnalysis>> getAnalysesForTracker(String trackerId) async {
    final db = await instance.database;
    final result = await db.query(
      'tracker_analyses',
      where: 'tracker_id = ?',
      whereArgs: [trackerId],
      orderBy: 'created_at DESC',
    );
    return result.map((json) => TrackerAnalysis.fromMap(json)).toList();
  }

  Future<void> saveOverallAnalysis(TrackerAnalysis analysis) async {
    final db = await instance.database;
    await db.insert('overall_analyses', {
      'id': analysis.id,
      'analysis_data': analysis.analysisData,
      'created_at': analysis.createdAt.toIso8601String(),
    }, conflictAlgorithm: ConflictAlgorithm.replace);
  }

  Future<List<TrackerAnalysis>> getOverallAnalyses() async {
    final db = await instance.database;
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

  // Trackers
  Future<List<Tracker>> getTrackers() async {
    final db = await instance.database;
    final result = await db.query('trackers', orderBy: 'created_at DESC');
    return result.map((json) => Tracker.fromMap(json)).toList();
  }

  Future<Tracker?> getTracker(String id) async {
    final db = await instance.database;
    final result = await db.query('trackers', where: 'id = ?', whereArgs: [id]);
    if (result.isNotEmpty) {
      return Tracker.fromMap(result.first);
    }
    return null;
  }

  Future<Tracker> addTracker({
    required String name,
    required String description,
    required String schema,
    String? categoryId,
  }) async {
    final db = await instance.database;
    final tracker = Tracker(
      id: uuid.v4(),
      name: name,
      description: description,
      schema: schema,
      notificationsEnabled: false,
      categoryId: categoryId,
      pinned: false,
      createdAt: DateTime.now(),
    );
    await db.insert('trackers', tracker.toMap());
    return tracker;
  }

  Future<Tracker> updateTracker(Tracker tracker) async {
    final db = await instance.database;
    await db.update(
      'trackers',
      tracker.toMap(),
      where: 'id = ?',
      whereArgs: [tracker.id],
    );
    return tracker;
  }

  Future<void> deleteTracker(String id) async {
    final db = await instance.database;
    await db.delete('trackers', where: 'id = ?', whereArgs: [id]);
  }

  // Entries
  Future<List<Entry>> getEntries(String trackerId) async {
    final db = await instance.database;
    final result = await db.query(
      'entries',
      where: 'tracker_id = ?',
      whereArgs: [trackerId],
      orderBy: 'created_at DESC',
    );
    return result.map((json) => Entry.fromMap(json)).toList();
  }

  Future<List<Entry>> getRecentEntries() async {
    final db = await instance.database;
    final sevenDaysAgo = DateTime.now().subtract(const Duration(days: 7));
    final result = await db.query(
      'entries',
      where: 'created_at >= ?',
      whereArgs: [sevenDaysAgo.toIso8601String()],
      orderBy: 'created_at ASC',
    );
    return result.map((json) => Entry.fromMap(json)).toList();
  }

  Future<Entry> addEntry(String trackerId, String data) async {
    final db = await instance.database;
    final entry = Entry(
      id: uuid.v4(),
      trackerId: trackerId,
      data: data,
      createdAt: DateTime.now(),
    );
    await db.insert('entries', entry.toMap());
    return entry;
  }

  Future<Entry> updateEntry(Entry entry) async {
    final db = await instance.database;
    await db.update(
      'entries',
      entry.toMap(),
      where: 'id = ?',
      whereArgs: [entry.id],
    );
    return entry;
  }

  Future<void> deleteEntry(String id) async {
    final db = await instance.database;
    await db.delete('entries', where: 'id = ?', whereArgs: [id]);
  }
}
