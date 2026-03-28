import 'package:flutter/foundation.dart' hide Category;
import 'package:shared_preferences/shared_preferences.dart';
import 'dart:convert';
import 'dart:developer' as developer;
import 'package:uuid/uuid.dart';
import '../services/database_service.dart';
import '../models/models.dart';
import '../services/notification_service.dart';
import '../services/telemetry_service.dart';

class AppState extends ChangeNotifier {
  final DatabaseService _db = DatabaseService.instance;

  List<Tracker> trackers = [];
  List<Category> categories = [];
  List<Entry> recentEntries = [];
  List<TrackerAnalysis> overallAnalyses = [];
  bool isLoading = true;

  // Limits & Monetization
  static const int maxTrackers = 3;

  int bonusTrackers = 0;
  int bonusAnalyses = 0;

  int trackerLimitReached = 0;
  int analysisLimitReached = 0;
  int adsWatchedForBonus = 0;
  int waitlistSignups = 0;
  int abandonedAtLimit = 0;
  int feedbackCount = 0;
  bool hasJoinedWaitlist = false;

  // New monetization fields
  int customizeNotifClicked = 0;
  int exportJsonClicked = 0;
  bool notificationsEnabled = true;
  int failedDeliveries = 0;
  String userTier = 'free'; // 'free', 'advanced', 'pro'
 
   // Add this variable to track specific feature bypasses
   Map<String, int> adsWatchedByFeature = {
     'extra_tracker_slot': 0,
     'custom_notification': 0,
     'ai_analysis_bypass': 0,
   };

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

    bonusTrackers = prefs.getInt('bonusTrackers') ?? 0;
    bonusAnalyses = prefs.getInt('bonusAnalyses') ?? 0;
    trackerLimitReached = prefs.getInt('trackerLimitReached') ?? 0;
    analysisLimitReached = prefs.getInt('analysisLimitReached') ?? 0;
    adsWatchedForBonus = prefs.getInt('adsWatchedForBonus') ?? 0;
    waitlistSignups = prefs.getInt('waitlistSignups') ?? 0;

    final joinedStr = await _db.getMetadata('waitlist_joined');
    hasJoinedWaitlist = (joinedStr == 'true');

    abandonedAtLimit = prefs.getInt('abandonedAtLimit') ?? 0;
    feedbackCount = prefs.getInt('feedbackCount') ?? 0;
    customizeNotifClicked = prefs.getInt('customizeNotifClicked') ?? 0;
    exportJsonClicked = prefs.getInt('exportJsonClicked') ?? 0;
    notificationsEnabled = prefs.getBool('notificationsEnabled') ?? true;
    failedDeliveries = prefs.getInt('failedDeliveries') ?? 0;
    userTier = prefs.getString('userTier') ?? 'free';

    final adsRaw = prefs.getString('adsWatchedByFeature');
    if (adsRaw != null) {
      try {
        final decoded = jsonDecode(adsRaw) as Map<String, dynamic>;
        adsWatchedByFeature = decoded.map((k, v) => MapEntry(k, v as int));
      } catch (e) {
        developer.log('Error decoding adsWatchedByFeature: $e');
      }
    }

    notifyListeners();
  }

  Future<void> logHighIntentClick(String feature) async {
    final prefs = await SharedPreferences.getInstance();
    if (feature == 'customize_notif') {
      customizeNotifClicked++;
      await prefs.setInt('customizeNotifClicked', customizeNotifClicked);
    } else if (feature == 'export_json') {
      exportJsonClicked++;
      await prefs.setInt('exportJsonClicked', exportJsonClicked);
    }
    notifyListeners();
  }

  Future<void> setNotificationStatus(bool enabled) async {
    notificationsEnabled = enabled;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('notificationsEnabled', enabled);
    notifyListeners();
  }

  Future<void> logAdWatched(String featureId) async {
    adsWatchedByFeature[featureId] = (adsWatchedByFeature[featureId] ?? 0) + 1;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('adsWatchedByFeature', jsonEncode(adsWatchedByFeature));
    notifyListeners();
  }

  Future<void> setUserTier(String tier) async {
    userTier = tier;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('userTier', tier);
    notifyListeners();
  }

  Future<void> joinWaitlist(String email, String tier) async {
    await TelemetryService().joinWaitlist(email, tier);

    waitlistSignups += 1;
    hasJoinedWaitlist = true;

    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt('waitlistSignups', waitlistSignups);
    await _db.setMetadata('waitlist_joined', 'true');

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
    overallAnalyses = await _db.getOverallAnalyses();

    isLoading = false;
    notifyListeners();
  }

  Future<void> saveAnalysisResult(Map<String, dynamic> analysisData) async {
    final analysis = TrackerAnalysis(
      id: const Uuid().v4(),
      trackerId: 'OVERALL',
      analysisData: jsonEncode(analysisData),
      createdAt: DateTime.now(),
    );
    await _db.saveOverallAnalysis(analysis);
    await fetchData();
  }

  Future<void> addTracker({
    required String name,
    required String description,
    required String schema,
    String? categoryId,
  }) async {
    if (trackers.length >= maxTrackers + bonusTrackers) {
      await NotificationService().triggerLimitReachedNotification();
      throw Exception('MAX_TRACKERS_REACHED');
    }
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
    // 🗑️ Cancel any existing alarms for this tracker ID first
    await NotificationService().cancelTrackerNotifications(id);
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

  Future<bool> canPerformAnalysis() async {
    if (userTier != 'free') return true;
    if (bonusAnalyses > 0) return true;

    if (_lastAnalysisTime != null) {
      if (DateTime.now().difference(_lastAnalysisTime!).inDays < 3) {
        return false;
      }
    }
    return true;
  }

  Future<bool> consumeAnalysisToken() async {
    if (userTier != 'free') return true;

    final prefs = await SharedPreferences.getInstance();
    bool freeSlotReady = true;

    if (_lastAnalysisTime != null) {
      if (DateTime.now().difference(_lastAnalysisTime!).inDays < 3) {
        freeSlotReady = false;
      }
    }

    if (freeSlotReady) {
      // Consume free slot and start 3-day cooldown
      final now = DateTime.now();
      _lastAnalysisTime = now;
      await prefs.setString('lastAnalysisTime', now.toIso8601String());

      // Schedule the unlock notification
      await NotificationService().scheduleAnalysisUnlockNotification(
        now.add(const Duration(days: 3)),
      );
      notifyListeners();
      return true;
    } else if (bonusAnalyses > 0) {
      // Consume bonus ad token
      bonusAnalyses--;
      await prefs.setInt('bonusAnalyses', bonusAnalyses);
      notifyListeners();
      return true;
    }

    return false;
  }

  // Telemetry Mutators

  Future<void> grantBonusTracker() async {
    final prefs = await SharedPreferences.getInstance();
    bonusTrackers++;
    adsWatchedForBonus++;
    await prefs.setInt('bonusTrackers', bonusTrackers);
    await prefs.setInt('adsWatchedForBonus', adsWatchedForBonus);
    notifyListeners();
  }

  Future<void> grantBonusAnalysis() async {
    final prefs = await SharedPreferences.getInstance();
    bonusAnalyses++;
    adsWatchedForBonus++;
    await prefs.setInt('bonusAnalyses', bonusAnalyses);
    await prefs.setInt('adsWatchedForBonus', adsWatchedForBonus);
    notifyListeners();
  }

  Future<void> incrementTrackerLimitReached() async {
    final prefs = await SharedPreferences.getInstance();
    trackerLimitReached++;
    await prefs.setInt('trackerLimitReached', trackerLimitReached);
    notifyListeners();
  }

  Future<void> incrementAnalysisLimitReached() async {
    final prefs = await SharedPreferences.getInstance();
    analysisLimitReached++;
    await prefs.setInt('analysisLimitReached', analysisLimitReached);
    notifyListeners();
  }

  Future<void> incrementWaitlistSignups() async {
    final prefs = await SharedPreferences.getInstance();
    waitlistSignups++;
    await prefs.setInt('waitlistSignups', waitlistSignups);
    notifyListeners();
  }

  Future<void> incrementAbandonedAtLimit() async {
    final prefs = await SharedPreferences.getInstance();
    abandonedAtLimit++;
    await prefs.setInt('abandonedAtLimit', abandonedAtLimit);
    notifyListeners();
  }

  String getActiveApiKey() {
    return apiKeys[defaultProvider] ?? '';
  }

  Future<void> incrementFeedbackCount() async {
    final prefs = await SharedPreferences.getInstance();
    feedbackCount++;
    await prefs.setInt('feedbackCount', feedbackCount);
    notifyListeners();
  }
}
