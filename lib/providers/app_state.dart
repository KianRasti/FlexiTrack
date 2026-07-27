import 'dart:math' as math;
import 'package:flutter/foundation.dart' hide Category;
import 'package:shared_preferences/shared_preferences.dart';
import 'dart:convert';
import 'dart:developer' as developer;
import 'package:uuid/uuid.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:flutter/services.dart'; // for HapticFeedback
import 'package:intl/intl.dart'; // for DateFormat
import '../services/database_service.dart';
import '../models/models.dart';
import '../models/user_profile.dart';
import '../models/shop_item.dart';
import '../services/notification_service.dart';
import '../services/telemetry_service.dart';
import '../services/sync_engine.dart';
import '../services/monetization_service.dart';
import '../services/purchases_service.dart';
import '../services/shop_service.dart';
import '../utils/avatar_assets.dart';

class AppState extends ChangeNotifier {
  final DatabaseService _db = DatabaseService.instance;
  final SyncEngine _syncEngine = SyncEngine();
  final ShopService _shopService = ShopService();

  List<Tracker> trackers = [];
  List<Category> categories = [];
  List<Entry> recentEntries = [];
  List<TrackerAnalysis> overallAnalyses = [];
  bool isLoading = true;

  /// Holds the list of apiValues for purchased avatar cosmetics (local cache).
  List<String> unlockedAvatarAssets = [];

  // ── Server-Driven Shop State ─────────────────────────────────────────────

  /// Full catalog of purchasable items fetched from the server `shop_items` table.
  List<ShopItem> shopItems = [];

  /// Set of asset_variant_ids the user has purchased server-side (from user_purchases).
  Set<String> serverUnlockedVariants = {};

  /// True while the shop catalog is being fetched.
  bool isShopLoading = false;

  /// Set to true when Supabase fires a passwordRecovery auth event.
  /// Consumers (e.g. main.dart) observe this and navigate to UpdatePasswordScreen.
  bool passwordRecoveryPending = false;

  /// Call this after the user has successfully updated their password
  /// to clear the flag and dismiss any recovery UI.
  void clearPasswordRecovery() {
    passwordRecoveryPending = false;
    notifyListeners();
  }

  // Monetization Proxy (New Architecture)
  bool get isPro => _profile?.isPro ?? false;
  static int get maxTrackersFree => MonetizationService.maxFreeTrackers;
  
  bool get canCreateTracker {
    return true;
  }
  
  // Settings & Telemetry (General State)
  bool notificationsEnabled = true;
  int failedDeliveries = 0;
  int waitlistSignups = 0;
  bool hasJoinedWaitlist = false;
  int abandonedAtLimit = 0;
  int feedbackCount = 0;
  int customizeNotifClicked = 0;
  int exportJsonClicked = 0;
  
  // High-intent tracking
  Map<String, int> adsWatchedByFeature = {
    'extra_tracker_slot': 0,
    'custom_notification': 0,
    'ai_analysis_bypass': 0,
  };

  // Legacy compatibility / Proxies
  int get bonusTrackers => MonetizationService.instance.bonusTrackers;
  int get freeAnalysesUsed => _profile?.freeAnalysesUsed ?? 0;
  String get userTier => isPro ? 'pro' : 'free';
  int get adsWatchedForBonus => adsWatchedByFeature['extra_tracker_slot'] ?? 0;

  // ── Gamification Computed Properties ────────────────────────────────────

  /// Current coin balance from the user profile.
  int get userCoins => _profile?.coins ?? 0;

  /// Current trophy count from the user profile.
  int get userTrophies => _profile?.trophyCount ?? 0;

  /// Calculates cumulative active logged streak across trackers without zero reset punishment
  int get dailyStreak {
    int maxStreak = 0;
    for (var t in trackers) {
      maxStreak = math.max(maxStreak, t.totalLogs);
      maxStreak = math.max(maxStreak, t.currentStreak);
    }
    return maxStreak;
  }

  /// Active Goal Achievements cached globally.
  List<TrackerAchievement> activeQuestsAchievements = [];
  List<TrackerAchievement> get activeGoalsAchievements => activeQuestsAchievements;

  Future<void> fetchActiveGoalsAchievements() => fetchActiveQuestsAchievements();
  Future<GoalProgressInfo> getGoalProgressInfo(TrackerGoal goal) => getQuestProgressInfo(goal);

  /// Fetches achievements for all trackers with active goals in parallel.
  Future<void> fetchActiveQuestsAchievements() async {
    try {
      final activeTrackers = trackers.where((t) => t.hasGoal).toList();
      final List<TrackerAchievement> allActive = [];
      for (var t in activeTrackers) {
        final achs = await _db.getTrackerAchievements(t.id);
        allActive.addAll(achs);
      }
      activeQuestsAchievements = allActive;
      notifyListeners();
    } catch (e) {
      developer.log('Error fetching active quests achievements: $e', name: 'AppState');
    }
  }

  /// Calculates the exact goal progress ratio (0.0 to 1.0) and formatted label for a tracker goal.
  Future<QuestProgressInfo> getQuestProgressInfo(TrackerGoal goal) async {
    final parentIdx = trackers.indexWhere((t) => t.id == goal.trackerId);
    if (parentIdx == -1) {
      return QuestProgressInfo(progressRatio: 0.0, currentValueLabel: '0');
    }
    final tracker = trackers[parentIdx];
    final target = goal.endGoal;
    
    if (goal.targetFieldId == null || goal.goalMode == 'log_count') {
      var entries = await getEntries(tracker.id);
      entries = entries.where((e) => e.createdAt.isAfter(goal.goalSetAt) || e.createdAt.isAtSameMomentAs(goal.goalSetAt)).toList();
      final current = goal.startGoal + entries.length;
      final ratio = (current / target).clamp(0.0, 1.0);
      return QuestProgressInfo(
        progressRatio: ratio,
        currentValueLabel: '${current.toInt()} / ${target.toInt()} logs',
      );
    }
    var entries = await getEntries(tracker.id);
    entries = entries.where((e) => e.createdAt.isAfter(goal.goalSetAt) || e.createdAt.isAtSameMomentAs(goal.goalSetAt)).toList();
    
    String label = '';
    try {
      final field = tracker.fields.firstWhere((f) => f.id == goal.targetFieldId);
      label = field.label;
    } catch (_) {
      label = 'Metric';
    }

    final double start = goal.startGoal;
    final double delta = (target - start).abs();
    final bool isLosing = target < start;

    // Helper for formatting duration values (seconds) into human-readable strings
    String formatDurationValue(double secondsDouble) {
      final seconds = secondsDouble.toInt();
      if (seconds <= 0) return '0s';
      if (seconds >= 3600) {
        final h = seconds ~/ 3600;
        final m = (seconds % 3600) ~/ 60;
        return m > 0 ? '${h}h ${m}m' : '${h}h';
      } else if (seconds >= 60) {
        final m = seconds ~/ 60;
        final s = seconds % 60;
        return s > 0 ? '${m}m ${s}s' : '${m}m';
      } else {
        return '${seconds}s';
      }
    }

    bool isDuration = false;
    try {
      final field = tracker.fields.firstWhere((f) => f.id == goal.targetFieldId);
      isDuration = field.type == TrackerFieldType.duration;
    } catch (_) {}

    if (goal.goalMode == 'accumulated_sum') {
      double sum = 0.0;
      for (var entry in entries) {
        sum += double.tryParse(entry.values[goal.targetFieldId]?.toString() ?? '') ?? 0.0;
      }
      final currentVal = isLosing ? (start - sum) : (start + sum);
      double ratio = 0.0;
      if (delta != 0.0) {
        ratio = isLosing 
            ? ((start - currentVal) / delta).clamp(0.0, 1.0)
            : ((currentVal - start) / delta).clamp(0.0, 1.0);
      } else {
        ratio = 1.0;
      }
      
      final formattedVal = isDuration 
          ? formatDurationValue(currentVal)
          : (currentVal % 1 == 0 ? currentVal.toInt().toString() : currentVal.toStringAsFixed(1));
      final formattedTarget = isDuration 
          ? formatDurationValue(target)
          : (target % 1 == 0 ? target.toInt().toString() : target.toStringAsFixed(1));
          
      return QuestProgressInfo(
        progressRatio: ratio,
        currentValueLabel: '$formattedVal / $formattedTarget ($label Total)',
      );
    } else {
      // 'target_value' (Current / Peak target value)
      final hasLog = entries.isNotEmpty && entries.first.values.containsKey(goal.targetFieldId);
      final double latestVal = hasLog 
          ? (double.tryParse(entries.first.values[goal.targetFieldId]?.toString() ?? '') ?? start)
          : start;
          
      double ratio = 0.0;
      if (delta != 0.0) {
        ratio = isLosing 
            ? ((start - latestVal) / delta).clamp(0.0, 1.0)
            : ((latestVal - start) / delta).clamp(0.0, 1.0);
      } else {
        ratio = 1.0;
      }
      
      final formattedVal = isDuration 
          ? formatDurationValue(latestVal)
          : (latestVal % 1 == 0 ? latestVal.toInt().toString() : latestVal.toStringAsFixed(1));
      final formattedTarget = isDuration 
          ? formatDurationValue(target)
          : (target % 1 == 0 ? target.toInt().toString() : target.toStringAsFixed(1));
          
      return QuestProgressInfo(
        progressRatio: ratio,
        currentValueLabel: '$formattedVal / $formattedTarget ($label Current)',
      );
    }
  }

  bool canGenerateRoutine(Tracker tracker) {
    if (isPro) return true;
    // Free tier: 2 routines per tracker
    return tracker.freeRoutinesGenerated < 2;
  }

  Future<List<Entry>> getEntries(String trackerId) async {
    return await _db.getEntries(trackerId);
  }

  Future<List<Entry>> getEntriesSorted({
    required String trackerId,
    required String fieldId,
    bool ascending = false,
  }) async {
    return await _db.getEntriesSorted(
      trackerId: trackerId,
      fieldId: fieldId,
      ascending: ascending,
    );
  }

  // Active theme management
  String _activeTheme = 'system';
  String get activeTheme => _activeTheme;

  Future<void> setActiveTheme(String theme) async {
    _activeTheme = theme;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('activeTheme', theme);
    notifyListeners();
  }

  // Profile management
  UserProfile? _profile;
  UserProfile? get profile => _profile;

  AppState() {
    _init();
  }

  Future<void> _init() async {
    final prefs = await SharedPreferences.getInstance();
    _activeTheme = prefs.getString('activeTheme') ?? 'system';
    
    // Load local unlocked cosmetics backup
    unlockedAvatarAssets = prefs.getStringList('unlockedAvatarAssets') ?? [];
    
    // Wire up RevenueCat entitlement changes
    PurchasesService.instance.addCustomerInfoUpdateListener((customerInfo) {
      final isProNow = customerInfo.entitlements.active.containsKey('pro');
      if (_profile != null && _profile!.isPro != isProNow) {
        _profile = _profile!.copyWith(isPro: isProNow);
        notifyListeners();
      }
    });

    // Wire up Supabase Auth state listener for Realtime Cloud Sync & Password Recovery
    Supabase.instance.client.auth.onAuthStateChange.listen((data) async {
      final AuthChangeEvent event = data.event;
      developer.log('Auth state event fired: $event', name: 'AppState');
      
      if (event == AuthChangeEvent.passwordRecovery) {
        passwordRecoveryPending = true;
        notifyListeners();
      } else if (event == AuthChangeEvent.signedIn) {
        // Trigger automated Cloud Pull on sign-in
        final userId = Supabase.instance.client.auth.currentUser?.id;
        if (userId != null) {
          developer.log('User signed in. Initiating SyncEngine upgrade & pull for: $userId', name: 'AppState');
          try {
            await _syncEngine.executeUpgrade(userId);
            await _syncEngine.pullCloudToLocal();
            await fetchData(); // Refresh state from local database
          } catch (e) {
            developer.log('Error during auto-sync on sign-in: $e', name: 'AppState');
          }
        }
      }
    });

    await fetchData();
  }

  Future<void> fetchData() async {
    isLoading = true;
    notifyListeners();

    try {
      trackers = await _db.getTrackers();
      categories = await _db.getCategories();
      recentEntries = await _db.getRecentEntries(limit: 100);
      _profile = await _db.getUserProfile();
      overallAnalyses = await _db.getOverallAnalyses();

      // Refresh RevenueCat status if available
      try {
        final isProRC = await PurchasesService.instance.isProUser();
        if (_profile != null && _profile!.isPro != isProRC) {
          _profile = _profile!.copyWith(isPro: isProRC);
          await _db.saveUserProfile(_profile!);
        }
      } catch (e) {
        developer.log('Error checking RevenueCat pro status: $e', name: 'AppState');
      }

      // Automatically fetch server-driven shop catalog & purchases asynchronously
      fetchShopItems();
      fetchActiveQuestsAchievements();
    } catch (e) {
      developer.log('Error fetching data in AppState: $e', name: 'AppState');
    } finally {
      isLoading = false;
      notifyListeners();
    }
  }

  // ── Server-Driven Shop Methods ──────────────────────────────────────────

  /// Fetches shop items and server unlocked items from Supabase / SQLite.
  Future<void> fetchShopItems() async {
    isShopLoading = true;
    notifyListeners();
    try {
      shopItems = await _shopService.getShopItems();
      serverUnlockedVariants = await _shopService.getUnlockedVariants();
    } catch (e) {
      developer.log('Error fetching shop items: $e', name: 'AppState');
    } finally {
      isShopLoading = false;
      notifyListeners();
    }
  }

  /// Purchases a shop item using coins.
  Future<bool> buyShopItem(ShopItem item) async {
    final success = await _shopService.purchaseItem(item, userCoins);
    if (success) {
      // Deduct coins locally and refresh profile
      await addCoins(-item.costCoins);
      serverUnlockedVariants.add(item.assetVariantId);

      // Also unlock in local asset cache for DiceBear helper
      if (!unlockedAvatarAssets.contains(item.assetVariantId)) {
        unlockedAvatarAssets.add(item.assetVariantId);
        final prefs = await SharedPreferences.getInstance();
        await prefs.setStringList('unlockedAvatarAssets', unlockedAvatarAssets);
      }
      notifyListeners();
    }
    return success;
  }

  // Profile Mutations
  Future<void> updateProfile({
    String? name,
    String? avatarStyle,
    String? avatarColor,
  }) async {
    if (_profile == null) return;
    
    // Construct new DiceBear URL if avatar properties changed
    final newStyle = avatarStyle ?? _profile!.avatarStyle;
    final newColor = avatarColor ?? _profile!.avatarColor;
    final seed = name ?? _profile!.name;
    final newAvatarUrl = AvatarAssets.buildDiceBearUrl(
      style: newStyle,
      seed: seed,
      backgroundColor: newColor,
    );

    _profile = _profile!.copyWith(
      name: name,
      avatarStyle: newStyle,
      avatarColor: newColor,
      avatarUrl: newAvatarUrl,
    );
    await _db.saveUserProfile(_profile!);
    notifyListeners();
  }

  Future<void> addCoins(int amount) async {
    if (_profile == null) return;
    _profile = _profile!.copyWith(coins: math.max(0, _profile!.coins + amount));
    await _db.saveUserProfile(_profile!);
    notifyListeners();
  }

  Future<void> addTrophies(int amount) async {
    if (_profile == null) return;
    _profile = _profile!.copyWith(trophyCount: math.max(0, _profile!.trophyCount + amount));
    await _db.saveUserProfile(_profile!);
    notifyListeners();
  }

  /// Increments free analyses used count.
  Future<void> consumeAnalysisToken() async {
    if (_profile == null || isPro) return;
    _profile = _profile!.copyWith(freeAnalysesUsed: _profile!.freeAnalysesUsed + 1);
    await _db.saveUserProfile(_profile!);
    notifyListeners();
  }

  // Tracker CRUD
  Future<void> addTracker({
    required String name,
    required String description,
    required List<TrackerField> fields,
    String? categoryId,
  }) async {
    final newTracker = Tracker(
      id: const Uuid().v4(),
      name: name,
      description: description,
      fields: fields,
      categoryId: categoryId,
      createdAt: DateTime.now(),
      updatedAt: DateTime.now(),
    );
    await _db.insertTracker(newTracker);
    await fetchData();
  }

  Future<void> updateTracker(Tracker tracker) async {
    await _db.updateTracker(tracker);
    await fetchData();
  }

  Future<void> deleteTracker(String trackerId) async {
    await _db.deleteTracker(trackerId);
    await fetchData();
  }

  // Entry CRUD
  Future<void> addEntry({
    required String trackerId,
    required Map<String, dynamic> values,
  }) async {
    final entry = Entry(
      id: const Uuid().v4(),
      trackerId: trackerId,
      values: values,
      createdAt: DateTime.now(),
    );
    await _db.insertEntry(entry);
    
    // Check goal progression
    await _checkGoalProgressOnEntry(trackerId);
    
    await fetchData();
  }

  Future<void> deleteEntry(String entryId) async {
    await _db.deleteEntry(entryId);
    await fetchData();
  }

  // ── Goal / Quest Progression Internal Trigger ─────────────────────────────

  Future<void> _checkGoalProgressOnEntry(String trackerId) async {
    try {
      final tIdx = trackers.indexWhere((t) => t.id == trackerId);
      if (tIdx == -1) return;
      final tracker = trackers[tIdx];
      if (!tracker.hasGoal || tracker.goal == null) return;
      
      final goal = tracker.goal!;
      final progress = await getQuestProgressInfo(goal);
      
      if (progress.progressRatio >= 1.0) {
        // Award Coins & Trophies for Goal completion!
        await addCoins(goal.rewardCoins);
        await addTrophies(10);
        
        // Log Achievement Milestone
        final ach = TrackerAchievement(
          id: const Uuid().v4(),
          trackerId: trackerId,
          title: 'Goal Achieved: ${goal.endGoal.toInt()} ${goal.goalMode}',
          description: 'Completed goal on ${DateFormat('MMM d, y').format(DateTime.now())}',
          achievedAt: DateTime.now(),
          rewardCoins: goal.rewardCoins,
        );
        await _db.insertTrackerAchievement(ach);
        await fetchActiveQuestsAchievements();
      }
    } catch (e) {
      developer.log('Error checking goal progress: $e', name: 'AppState');
    }
  }

  // Analysis Saving
  Future<void> saveAnalysisResult(Map<String, dynamic> analysisData) async {
    final newAnalysis = TrackerAnalysis(
      id: const Uuid().v4(),
      trackerId: 'overall',
      analysisData: jsonEncode(analysisData),
      createdAt: DateTime.now(),
    );
    await _db.insertOverallAnalysis(newAnalysis);
    await fetchData();
  }

  // Ad slot logging
  void logAdWatched(String feature) {
    adsWatchedByFeature[feature] = (adsWatchedByFeature[feature] ?? 0) + 1;
    notifyListeners();
  }
}
