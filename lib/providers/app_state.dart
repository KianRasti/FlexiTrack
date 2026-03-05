import 'package:flutter/foundation.dart' hide Category;
import 'package:shared_preferences/shared_preferences.dart';
import '../services/database_service.dart';
import '../models/models.dart';

class AppState extends ChangeNotifier {
  final DatabaseService _db = DatabaseService.instance;

  List<Tracker> trackers = [];
  List<Category> categories = [];
  List<Entry> recentEntries = [];
  bool isLoading = true;

  Future<List<Entry>> getEntriesForTracker(String trackerId) async {
    return await _db.getEntries(trackerId);
  }

  // Settings
  String _activeTheme = 'system';
  DateTime? _lastAnalysisTime;
  String userName =
      'User'; // Retained as it's used elsewhere and not explicitly removed from the class, only from the initial declaration in the diff.
  String userAvatar = 'assets/images/avatars/avatar_1.png';
  String userStatus = 'Data Enthusiast';
  String defaultProvider = 'google';
  String defaultModel = 'gemini-3.1-pro-preview';

  // API Keys
  Map<String, String> apiKeys = {
    'google': '',
    'openai': '',
    'grok': '',
    'openrouter': '',
  };

  AppState() {
    _init();
  }

  Future<void> _init() async {
    await loadSettings();
    await fetchData();
  }

  Future<void> loadSettings() async {
    final prefs = await SharedPreferences.getInstance();
    _activeTheme = prefs.getString('theme') ?? 'system';

    final lastAnalysisRaw = prefs.getString('lastAnalysisTime');
    if (lastAnalysisRaw != null) {
      _lastAnalysisTime = DateTime.tryParse(lastAnalysisRaw);
    }
    userName = prefs.getString('userName') ?? 'User';
    userAvatar =
        prefs.getString('userAvatar') ?? 'assets/images/avatars/avatar_1.png';
    userStatus = prefs.getString('userStatus') ?? 'Data Enthusiast';
    defaultProvider = prefs.getString('defaultProvider') ?? 'google';
    defaultModel = prefs.getString('defaultModel') ?? 'gemini-3.1-pro-preview';

    apiKeys['google'] = prefs.getString('geminiApiKey') ?? '';
    apiKeys['openai'] = prefs.getString('openaiApiKey') ?? '';
    apiKeys['grok'] = prefs.getString('grokApiKey') ?? '';
    apiKeys['openrouter'] = prefs.getString('openrouterApiKey') ?? '';

    notifyListeners();
  }

  Future<void> updateProfile({
    String? newUserName,
    String? newUserAvatar,
    String? newUserStatus,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    if (newUserName != null) {
      userName = newUserName;
      await prefs.setString('userName', userName);
    }
    if (newUserAvatar != null) {
      userAvatar = newUserAvatar;
      await prefs.setString('userAvatar', userAvatar);
    }
    if (newUserStatus != null) {
      userStatus = newUserStatus;
      await prefs.setString('userStatus', userStatus);
    }
    notifyListeners();
  }

  Future<void> updateSettings(String provider, String model) async {
    final prefs = await SharedPreferences.getInstance();
    defaultProvider = provider;
    defaultModel = model;
    await prefs.setString('defaultProvider', defaultProvider);
    await prefs.setString('defaultModel', defaultModel);
    notifyListeners();
  }

  Future<void> setApiKey(String provider, String key) async {
    final prefs = await SharedPreferences.getInstance();
    apiKeys[provider] = key;

    if (provider == 'google') await prefs.setString('geminiApiKey', key);
    if (provider == 'openai') await prefs.setString('openaiApiKey', key);
    if (provider == 'grok') await prefs.setString('grokApiKey', key);
    if (provider == 'openrouter')
      await prefs.setString('openrouterApiKey', key);

    notifyListeners();
  }

  Future<void> fetchData() async {
    isLoading = true;
    notifyListeners();

    trackers = await _db.getTrackers();
    categories = await _db.getCategories();
    recentEntries = await _db.getRecentEntries();

    isLoading = false;
    notifyListeners();
  }

  Future<void> addTracker({
    required String name,
    required String description,
    required String schema,
    String? categoryId,
  }) async {
    await _db.addTracker(
      name: name,
      description: description,
      schema: schema,
      categoryId: categoryId,
    );
    await fetchData();
  }

  Future<void> pinTracker(Tracker tracker) async {
    final updated = Tracker(
      id: tracker.id,
      name: tracker.name,
      description: tracker.description,
      schema: tracker.schema,
      notificationRoutine: tracker.notificationRoutine,
      notificationsEnabled: tracker.notificationsEnabled,
      categoryId: tracker.categoryId,
      pinned: !tracker.pinned,
      createdAt: tracker.createdAt,
    );
    await _db.updateTracker(updated);
    await fetchData();
  }

  Future<void> copyTracker(Tracker tracker) async {
    await _db.addTracker(
      name: '${tracker.name} (Copy)',
      description: tracker.description,
      schema: tracker.schema,
      categoryId: tracker.categoryId,
    );
    await fetchData();
  }

  Future<void> deleteTracker(String id) async {
    await _db.deleteTracker(id);
    await fetchData();
  }

  Future<void> deleteEntry(String id) async {
    await _db.deleteEntry(id);
    await fetchData();
  }

  // Chart Preferences
  Future<String> getChartType(String trackerId) async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString('chart_type_$trackerId') ?? 'line';
  }

  Future<void> setChartType(String trackerId, String type) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('chart_type_$trackerId', type);
    notifyListeners();
  }

  Future<String> getChartGrouping(String trackerId) async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString('chart_grouping_$trackerId') ?? 'daily';
  }

  Future<void> setChartGrouping(String trackerId, String grouping) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('chart_grouping_$trackerId', grouping);
    notifyListeners();
  }

  String get activeTheme => _activeTheme;
  DateTime? get lastAnalysisTime => _lastAnalysisTime;

  Future<void> setLastAnalysisTime(DateTime? time) async {
    final prefs = await SharedPreferences.getInstance();
    _lastAnalysisTime = time;
    if (time != null) {
      await prefs.setString('lastAnalysisTime', time.toIso8601String());
    } else {
      await prefs.remove('lastAnalysisTime');
    }
    notifyListeners();
  }

  String getActiveApiKey() {
    return apiKeys[defaultProvider] ?? '';
  }
}
