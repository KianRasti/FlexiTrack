import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart' hide Category;
import 'package:shared_preferences/shared_preferences.dart';
import 'dart:convert';
import 'dart:developer' as developer;
import 'package:uuid/uuid.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:flutter/services.dart'; // for HapticFeedback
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

  /// Rigid persistent quest tracking (monotonic unique logged days)
  int _cachedTotalActiveLoggedDays = 0;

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
    final double start = goal.startGoal;
    final double delta = (target - start).abs();
    final bool isLosing = target < start;

    var entries = await getEntries(tracker.id);
    entries = entries.where((e) => e.createdAt.isAfter(goal.goalSetAt)).toList();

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

    if (goal.targetFieldId == null || goal.goalMode == 'log_count') {
      final current = start + entries.length;
      final ratio = delta == 0.0 ? 1.0 : ((current - start) / delta).clamp(0.0, 1.0);
      return QuestProgressInfo(
        progressRatio: ratio,
        currentValueLabel: '${current.toInt()} / ${target.toInt()} logs',
      );
    }
    
    String label = '';
    bool isDuration = false;
    try {
      final field = tracker.fields.firstWhere((f) => f.id == goal.targetFieldId);
      label = field.label;
      isDuration = field.type == TrackerFieldType.duration;
    } catch (_) {
      label = 'Metric';
    }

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
      final relevantEntries = entries.where((e) => e.values.containsKey(goal.targetFieldId)).toList();
      final double latestVal = relevantEntries.isNotEmpty 
          ? (double.tryParse(relevantEntries.first.values[goal.targetFieldId]?.toString() ?? '') ?? start)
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

  // Profile & Auth
  UserProfile? _profile;
  UserProfile? get profile => _profile;
  bool get isAuthenticated => Supabase.instance.client.auth.currentUser != null;

  // ── Dynamic Goal & Achievement State ───────────────────────────
  List<TrackerAchievement> trackerAchievements = [];

  Future<void> fetchTrackerAchievements(String trackerId) async {
    try {
      final list = await _db.getTrackerAchievements(trackerId);
      trackerAchievements = list;
      notifyListeners();
    } catch (e) {
      developer.log('Error fetching achievements: $e', name: 'AppState');
    }
  }

  Future<void> setTrackerGoal(
    String trackerId,
    String? targetFieldId,
    String goalMode,
    double endGoal,
    double? startGoal,
    String activityType,
    int finalTimeDays,
  ) async {
    try {
      await _db.setTrackerGoal(
        trackerId: trackerId,
        targetFieldId: targetFieldId,
        goalMode: goalMode,
        endGoal: endGoal,
        startGoal: startGoal,
        activityType: activityType,
        finalTimeDays: finalTimeDays,
      );
      
      // Reload all trackers to sync multi-goal states
      await fetchData();
      await fetchTrackerAchievements(trackerId);
      await fetchActiveQuestsAchievements();
      await syncTrophyCount();
      notifyListeners();
    } catch (e) {
      developer.log('Error setting goal: $e', name: 'AppState');
      rethrow;
    }
  }

  Future<void> deleteTrackerGoal(String trackerId, String? targetFieldId) async {
    try {
      await _db.deleteTrackerGoal(trackerId, targetFieldId);
      await fetchData();
      await fetchTrackerAchievements(trackerId);
      await fetchActiveQuestsAchievements();
      await syncTrophyCount();
      notifyListeners();
    } catch (e) {
      developer.log('Error deleting goal: $e', name: 'AppState');
      rethrow;
    }
  }

  // Settings & Profile (Legacy/Local)
  String _activeTheme = 'system';
  DateTime? _lastAnalysisTime;
  String _userNameFallback = 'Guest User';
  String userAvatar = _randomAvatarUrl();
  String userStatus = 'Data Enthusiast';

  /// Generates a random DiceBear avataaars URL using a randomly chosen seed
  /// so every guest / signed-out session gets a unique avatar look.
  static String _randomAvatarUrl() {
    const seeds = [
      'pixel', 'nova', 'flux', 'orbit', 'zenith', 'echo', 'prism',
      'vega', 'quark', 'storm', 'atlas', 'byte', 'cipher', 'delta',
      'ember', 'frost', 'glyph', 'halo', 'indie', 'jade',
    ];
    final seed = seeds[(DateTime.now().millisecondsSinceEpoch) % seeds.length];
    return 'https://api.dicebear.com/9.x/avataaars/png?seed=$seed&size=340';
  }

  /// Extracts the seed parameter from a DiceBear avatar URL, or returns a deterministic fallback.
  static String extractSeedFromAvatarUrl(String url) {
    try {
      final uri = Uri.tryParse(url);
      final seed = uri?.queryParameters['seed'];
      if (seed != null && seed.isNotEmpty) {
        return seed;
      }
    } catch (_) {}
    return 'pixel';
  }

  int get dailyStreak {
    int activeLoggedDays = 0;
    if (_profile != null && _profile!.streakCount > 0) {
      activeLoggedDays = _profile!.streakCount;
    }
    for (var t in trackers) {
      activeLoggedDays = math.max(activeLoggedDays, t.totalLogs);
      activeLoggedDays = math.max(activeLoggedDays, t.currentStreak);
    }
    return math.max(1, activeLoggedDays);
  }

  /// Returns the total number of unique calendar days on which the user has actually logged input.
  /// Rigidly guards against data loss across cold starts, cloud syncs, or network reconnections.
  int get totalActiveLoggedDays {
    final Set<String> uniqueDays = {};
    for (final entry in recentEntries) {
      final dt = entry.effectiveInputDate;
      final key = '${dt.year}-${dt.month.toString().padLeft(2, '0')}-${dt.day.toString().padLeft(2, '0')}';
      uniqueDays.add(key);
    }
    final inMemoryCount = uniqueDays.length;
    final profileStreak = _profile?.streakCount ?? 0;
    return math.max(_cachedTotalActiveLoggedDays, math.max(inMemoryCount, profileStreak));
  }

  String getDisplayName() {
    // Display name is the user-chosen in-app identity — always checked first
    if (_profile?.displayName != null && _profile!.displayName!.isNotEmpty) {
      return _profile!.displayName!;
    }
    if (_profile?.fullName != null && _profile!.fullName!.isNotEmpty) {
      return _profile!.fullName!;
    }
    if (_userNameFallback.isNotEmpty && _userNameFallback != 'Guest User') {
      return _userNameFallback;
    }
    return 'Guest';
  }

  String getFirstName() {
    final name = getDisplayName().trim();
    if (name.isEmpty || name.toLowerCase().startsWith('user') || name == 'Guest User' || name == 'Guest') {
      return 'Friend';
    }
    return name.split(' ').first;
  }

  // profile getter is already defined at line 56

  // Monetization checks are now performed via MonetizationService.instance.canAccessFeature(...)

  AppState() {
    _init();
  }

  Future<void> _init() async {
    // Priority 1: Auth State Listener (Solves 'Login Data Void')
    Supabase.instance.client.auth.onAuthStateChange.listen((data) async {
      final AuthChangeEvent event = data.event;
      if (event == AuthChangeEvent.signedIn) {
        final user = Supabase.instance.client.auth.currentUser;
        developer.log('AUTH: User signed in (${user?.id}). Starting sync...', name: 'AppState');

        if (user != null) {
          await PurchasesService.bindUser(user.id);
          // Fetch profile instantly in background so avatar and name are loaded immediately
          fetchUserProfile(user.id).catchError((e) {
            developer.log('AUTH ERROR: Quick profile fetch failed: $e', name: 'AppState');
          });

          // Step 1: Push any offline (orphaned) local trackers UP to the cloud,
          // claiming them under this user's account BEFORE we pull down.
          await _syncEngine.executeUpgrade(user.id);

          // Step 2: Merge cloud data into local SQLite (no wipe).
          await _syncEngine.pullCloudToLocal();

          // Step 3: Fetch the latest Profile / Pro Status
          await fetchUserProfile(user.id);
        }

        // Step 4: Rebuild UI with fresh local SQLite data
        await fetchData();

        // Step 5: Load server-driven shop catalog (non-blocking background)
        fetchShopCatalog().ignore();
        notifyListeners();

      } else if (event == AuthChangeEvent.passwordRecovery) {
        // Supabase has authenticated the user via the recovery link.
        // Signal all listeners (main.dart) to navigate to UpdatePasswordScreen.
        developer.log('AUTH: passwordRecovery event — signalling UI.', name: 'AppState');
        passwordRecoveryPending = true;
        notifyListeners();

      } else if (event == AuthChangeEvent.signedOut) {
        await PurchasesService.unbindUser();
      }
    });

    await _initializeAuth();
    await _loadUnopenedTrackerIds();
    await loadSettings();
    await fetchData();
    // Load shop catalog in background after cold start
    fetchShopCatalog().ignore();
  }


  Future<void> _initializeAuth() async {
    try {
      final session = Supabase.instance.client.auth.currentSession;
      if (session == null) {
        developer.log('No session found. Signing in anonymously...', name: 'Auth');
        await Supabase.instance.client.auth.signInAnonymously();
      }

      final user = Supabase.instance.client.auth.currentUser;
      if (user != null) {
        // Set the correct DB backend at cold start before any data fetch.
        // Signed-in (non-anonymous) users get cloud sync; guests stay local.
        final isSignedIn = !user.isAnonymous;
        if (isSignedIn) {
          DatabaseService.instance.useSupabase();
          developer.log('Auth: Signed-in user detected at cold start. Using Supabase.', name: 'Auth');
        }
        developer.log('User ID: ${user.id}, isSignedIn: $isSignedIn', name: 'Auth');
        await PurchasesService.bindUser(user.id);
        await fetchUserProfile(user.id);
      }
    } catch (e) {
      developer.log('Auth initialization failed: $e', name: 'Auth');
    }
  }

  Future<void> fetchUserProfile(String userId) async {
    try {
      final response = await Supabase.instance.client
          .from('profiles')
          .select()
          .eq('id', userId)
          .maybeSingle();

      Map<String, dynamic>? finalResponse = response;
      if (finalResponse == null) {
        final user = Supabase.instance.client.auth.currentUser;
        if (user != null) {
          final emailPrefix = user.email?.split('@').first ?? 'user_${DateTime.now().millisecondsSinceEpoch}';
          final newProfile = {
            'id': user.id,
            'email': user.email,
            'full_name': user.userMetadata?['full_name'] ?? emailPrefix,
            'display_name': user.userMetadata?['full_name'] ?? emailPrefix,
            'username': emailPrefix,
            'is_pro': false,
            'free_analyses_used': 0,
            'last_analysis_reset': DateTime.now().toIso8601String(),
            'created_at': DateTime.now().toIso8601String(),
          };
          await Supabase.instance.client.from('profiles').insert(newProfile);
          
          finalResponse = await Supabase.instance.client
              .from('profiles')
              .select()
              .eq('id', userId)
              .maybeSingle();
        }
      } else {
        // Self-Repair Mechanism: If row exists in Supabase but is missing email or display_name
        final user = Supabase.instance.client.auth.currentUser;
        if (user != null && !user.isAnonymous) {
          final dbEmail = finalResponse['email'];
          final dbDisplayName = finalResponse['display_name'];
          final dbFullName = finalResponse['full_name'];
          
          final Map<String, dynamic> updates = {};
          if (dbEmail == null && user.email != null) {
            updates['email'] = user.email;
          }
          if (dbDisplayName == null && (dbFullName != null || user.email != null)) {
            updates['display_name'] = dbFullName ?? user.email!.split('@').first;
          }
          
          if (updates.isNotEmpty) {
            developer.log('AUTH: Self-repairing missing profile columns: $updates', name: 'AppState');
            await Supabase.instance.client
                .from('profiles')
                .update(updates)
                .eq('id', user.id);
            
            // Re-fetch the updated profile row
            final refreshed = await Supabase.instance.client
                .from('profiles')
                .select()
                .eq('id', user.id)
                .maybeSingle();
            if (refreshed != null) {
              finalResponse = refreshed;
            }
          }
        }
      }

      if (finalResponse != null) {
        final prefs = await SharedPreferences.getInstance();
        final wasProLastSession = prefs.getBool('was_pro_last_session') ?? false;
        
        _profile = UserProfile.fromJson(finalResponse);
        final currentIsPro = _profile?.isPro ?? false;
        
        // Pro-Tier Streak System
        if (currentIsPro) {
          final now = DateTime.now();
          final today = DateTime(now.year, now.month, now.day);
          
          int newStreak = _profile!.streakCount;
          DateTime? lastActive = _profile!.lastActiveDate;
          bool needsUpdate = false;
          
          if (lastActive != null) {
            final lastDate = DateTime(lastActive.year, lastActive.month, lastActive.day);
            final diff = today.difference(lastDate).inDays;
            
            if (diff == 1) {
              newStreak += 1;
              needsUpdate = true;
            } else if (diff > 1) {
              newStreak = 0;
              needsUpdate = true;
            }
          } else {
            // First time active tracking for streak
            newStreak = 0;
            needsUpdate = true;
          }
          
          if (needsUpdate || lastActive == null || today.difference(DateTime(lastActive.year, lastActive.month, lastActive.day)).inDays != 0) {
             await Supabase.instance.client.from('profiles').update({
               'streak_count': newStreak,
               'last_active_date': now.toIso8601String(),
             }).eq('id', userId);
             
             // Re-fetch profile to have the updated standard data
             final updatedResponse = await Supabase.instance.client
                .from('profiles')
                .select()
                .eq('id', userId)
                .maybeSingle();
             if (updatedResponse != null) {
               _profile = UserProfile.fromJson(updatedResponse);
             }
          }
        }
        
        // Register Pro status in centralized MonetizationService
        MonetizationService.instance.updateProStatus(currentIsPro, _profile?.freeAnalysesUsed ?? 0);
        
        // 1. Detect Downgrade (Cloud check)
        if (wasProLastSession && !currentIsPro) {
          developer.log('SYNC: Downgrade detected. Rescuing data for offline use...', name: 'SyncEngine');
          isLoading = true;
          notifyListeners();
          
          await _syncEngine.pullCloudToLocal();
          
          isLoading = false;
          developer.log('SYNC: Rescue complete.', name: 'SyncEngine');
        }

        // 2. Configure Database Source
        // Cloud sync is a benefit of being signed in, NOT a Pro exclusive.
        // Pro vs Free only determines usage limits (tracker count, ad-free AI).
        // Anonymous/guest users always stay on local SQLite.
        final currentUser = Supabase.instance.client.auth.currentUser;
        final isSignedIn = currentUser != null && !currentUser.isAnonymous;
        if (isSignedIn) {
          DatabaseService.instance.useSupabase();
          developer.log('DB: Using Supabase (signed-in user: $userId).', name: 'AppState');
        } else {
          DatabaseService.instance.useLocal();
          developer.log('DB: Using local SQLite (anonymous/guest user).', name: 'AppState');
        }

        // 3. Update persistent state
        await prefs.setBool('was_pro_last_session', currentIsPro);
        await prefs.setBool('isPro', currentIsPro); // Legacy support
        
        if (_profile?.avatarUrl != null && _profile!.avatarUrl!.isNotEmpty) {
          userAvatar = _profile!.avatarUrl!;
          await prefs.setString('userAvatar', userAvatar);
        }
        
        await fetchData();

        // 4. Automatic Upgrade Migration (Local -> Cloud)
        if (currentIsPro) {
          final migrationKey = 'migration_done_$userId';
          final isMigrationDone = prefs.getBool(migrationKey) ?? false;
          
          if (!isMigrationDone) {
            developer.log('SYNC: New Pro user. Triggering upgrade migration...', name: 'SyncEngine');
            try {
              final success = await _syncEngine.executeUpgrade(userId);
              if (success) {
                await prefs.setBool(migrationKey, true);
                developer.log('SYNC: Upgrade migration successful.', name: 'SyncEngine');
                await fetchData(); // Refresh from Supabase
              }
            } catch (e) {
              developer.log('SYNC ERROR (Auto-Upgrade): $e', name: 'SyncEngine');
            }
          }
        }

        notifyListeners();
      }
    } catch (e) {
      developer.log('Fetch profile failed: $e', name: 'Auth');
    }
  }

  Future<void> checkAndPromptLocalDataSync(BuildContext context, String userId) async {
    try {
      final localTrackers = await _db.getTrackers();
      if (localTrackers.isNotEmpty && context.mounted) {
        final bool shouldSync = await showDialog<bool>(
          context: context,
          builder: (ctx) => AlertDialog(
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
            title: const Row(
              children: [
                Icon(Icons.cloud_upload_rounded, color: Colors.blue),
                SizedBox(width: 8),
                Text('Sync Local Data?', style: TextStyle(fontWeight: FontWeight.bold)),
              ],
            ),
            content: const Text(
              'You have local offline trackers and logs on this device.\n\nWould you like to sync your existing local trackers to your cloud account?',
              style: TextStyle(fontSize: 14, height: 1.4),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: const Text('Skip Local Sync'),
              ),
              ElevatedButton(
                onPressed: () => Navigator.pop(ctx, true),
                child: const Text('Sync to Account'),
              ),
            ],
          ),
        ) ?? false;

        if (shouldSync) {
          await _syncEngine.executeUpgrade(userId);
        }
      }
      await _syncEngine.pullCloudToLocal();
      await fetchData();
    } catch (e) {
      developer.log('Error in checkAndPromptLocalDataSync: $e', name: 'SyncEngine');
    }
  }

  Future<void> syncTrophyCount() async {
    try {
      final total = await _db.getCalculatedTrophyCount();
      
      // Update local profile representation
      if (_profile != null) {
        _profile = _profile!.copyWith(trophyCount: total);
      }
      
      // Update SharedPreferences cached value
      final prefs = await SharedPreferences.getInstance();
      await prefs.setInt('cached_trophies', total);
      
      // Sync to Supabase cloud if signed in (direct update + RPC fallback)
      final currentUser = Supabase.instance.client.auth.currentUser;
      if (currentUser != null && !currentUser.isAnonymous) {
        try {
          await Supabase.instance.client
              .from('profiles')
              .update({'trophy_count': total})
              .eq('id', currentUser.id);
        } catch (_) {
          try {
            await Supabase.instance.client.rpc('sync_user_gamification', params: {
              'p_trophy_count': total,
            });
          } catch (rpcErr) {
            developer.log('RPC trophy sync warning: $rpcErr', name: 'AppState');
          }
        }
      }
      notifyListeners();
    } catch (e) {
      developer.log('Failed to sync trophy count: $e', name: 'AppState');
    }
  }


  Future<void> loadSettings() async {
    final prefs = await SharedPreferences.getInstance();
    _activeTheme = prefs.getString('theme') ?? 'system';

    final lastAnalysisRaw = prefs.getString('lastAnalysisTime');
    if (lastAnalysisRaw != null) {
      _lastAnalysisTime = DateTime.tryParse(lastAnalysisRaw);
    }
    _userNameFallback = prefs.getString('userName') ?? 'Guest User';
    
    final storedAvatar = prefs.getString('userAvatar');
    if (storedAvatar != null && storedAvatar.isNotEmpty) {
      userAvatar = storedAvatar;
    } else {
      userAvatar = _randomAvatarUrl();
      await prefs.setString('userAvatar', userAvatar);
    }
    userStatus = prefs.getString('userStatus') ?? 'Data Enthusiast';

    notificationsEnabled = prefs.getBool('notificationsEnabled') ?? true;
    failedDeliveries = prefs.getInt('failedDeliveries') ?? 0;
    waitlistSignups = prefs.getInt('waitlistSignups') ?? 0;
    
    final joinedStr = await _db.getMetadata('waitlist_joined');
    hasJoinedWaitlist = (joinedStr == 'true');

    abandonedAtLimit = prefs.getInt('abandonedAtLimit') ?? 0;
    feedbackCount = prefs.getInt('feedbackCount') ?? 0;
    customizeNotifClicked = prefs.getInt('customizeNotifClicked') ?? 0;
    exportJsonClicked = prefs.getInt('exportJsonClicked') ?? 0;

    // Load cached gamification metrics for instant offline UI reactivity
    final localTrophies = prefs.getInt('cached_trophies') ?? 0;
    _cachedTotalActiveLoggedDays = prefs.getInt('cached_quest_active_days') ?? 0;

    final savedAvatarStateStr = prefs.getString('avatarState');
    Map<String, dynamic>? savedAvatarState;
    if (savedAvatarStateStr != null) {
      try {
        savedAvatarState = jsonDecode(savedAvatarStateStr) as Map<String, dynamic>;
      } catch (_) {}
    }
    if (savedAvatarState == null) {
      final seed = extractSeedFromAvatarUrl(userAvatar);
      savedAvatarState = {'seed': seed};
      await prefs.setString('avatarState', jsonEncode(savedAvatarState));
    }
    _profile ??= UserProfile(
      id: Supabase.instance.client.auth.currentUser?.id ?? 'local_user',
      displayName: _userNameFallback,
      avatarUrl: userAvatar,
      avatarState: savedAvatarState,
      lastAnalysisReset: DateTime.now(),
      trophyCount: localTrophies,
      streakCount: _cachedTotalActiveLoggedDays,
    );

    notifyListeners();
  }

  /// Checks if an avatar customization asset is unlocked for the current user.
  /// Free items are always unlocked. Pro users get everything unlocked for free.
  /// Merges server-validated purchases (serverUnlockedVariants) with local cache.
  bool isAvatarAssetUnlocked(AvatarAsset asset) {
    if (!asset.isPremium && asset.coinPrice == 0) return true;
    if (isPro) return true;
    // Check server-validated purchases first (source of truth)
    if (serverUnlockedVariants.contains(asset.apiValue)) return true;
    // Fallback to local cache for offline access
    return unlockedAvatarAssets.contains(asset.apiValue);
  }

  /// Purchases an avatar asset via the server-side RPC.
  /// Returns true on success, false with an optional error message on failure.
  /// Throws [ShopPurchaseException] on server validation errors.
  Future<bool> purchaseAvatarAsset(AvatarAsset asset) async {
    // Find the matching server-side ShopItem for this asset
    ShopItem? matchingItem;
    try {
      matchingItem = shopItems.firstWhere(
        (item) => item.assetVariantId == asset.apiValue,
      );
    } catch (_) {
      matchingItem = null;
    }

    if (matchingItem != null) {
      // ── Server-validated purchase via RPC ──────────────────────────────
      await _shopService.purchaseItem(matchingItem.id); // throws ShopPurchaseException on failure
      
      // On success, update local unlocks from server
      serverUnlockedVariants.add(asset.apiValue);
      if (!unlockedAvatarAssets.contains(asset.apiValue)) {
        unlockedAvatarAssets.add(asset.apiValue);
        final prefs = await SharedPreferences.getInstance();
        await prefs.setStringList('unlockedAvatarAssets', unlockedAvatarAssets);
      }

      // Refresh the coin balance from server (RPC already deducted server-side)
      final user = Supabase.instance.client.auth.currentUser;
      if (user != null) await fetchUserProfile(user.id);
      
      developer.log('SHOP RPC: Unlocked "${asset.label}" via server RPC.', name: 'AppState');
    } else {
      // ── Fallback: local-only (free item or catalog not yet loaded) ─────
      if (userCoins < asset.coinPrice) return false;
      await _updateCoinsLocally(-asset.coinPrice);
      if (!unlockedAvatarAssets.contains(asset.apiValue)) {
        unlockedAvatarAssets.add(asset.apiValue);
        final prefs = await SharedPreferences.getInstance();
        await prefs.setStringList('unlockedAvatarAssets', unlockedAvatarAssets);
      }
      developer.log('SHOP LOCAL: Unlocked "${asset.label}" (fallback, no server item found).', name: 'AppState');
    }

    notifyListeners();
    return true;
  }

  /// Returns the list of custom ShopItems equipped in the profile avatarState.
  List<ShopItem> getEquippedCustomItems() {
    final List<ShopItem> equippedCustoms = [];
    final state = profile?.avatarState;
    if (state != null) {
      for (final value in state.values) {
        final strVal = value.toString();
        bool found = false;
        for (final shopItem in shopItems) {
          if (shopItem.assetVariantId == strVal && shopItem.isCustom) {
            equippedCustoms.add(shopItem);
            found = true;
            break;
          }
        }
        if (!found && strVal == 'cyberpunk_glasses_01') {
          equippedCustoms.add(ShopItem(
            id: 'cyberpunk_glasses_01',
            assetCategory: 'accessories',
            assetVariantId: 'cyberpunk_glasses_01',
            name: 'Cyberpunk Glasses',
            priceCoins: 0,
            isProExclusive: false,
            createdAt: DateTime.now(),
            isCustom: true,
            customSvgUrl: 'https://xpcrkseelgwcbfqzkjzm.supabase.co/storage/v1/object/public/shop_items/item_cyber_visor_02.svg',
            layerPriority: 6,
          ));
        }
      }
    }
    return equippedCustoms;
  }

  /// Fetches the server shop catalog and the user's existing purchases.
  /// Called after sign-in and on demand (e.g. when Profile screen opens).
  Future<void> fetchShopCatalog() async {
    isShopLoading = true;
    notifyListeners();
    try {
      final results = await Future.wait([
        _shopService.fetchShopItems(),
        _shopService.fetchUserPurchasedVariantIds(),
      ]);
      shopItems = results[0] as List<ShopItem>;
      serverUnlockedVariants = results[1] as Set<String>;

      // Merge server unlocks into local cache
      for (final variantId in serverUnlockedVariants) {
        if (!unlockedAvatarAssets.contains(variantId)) {
          unlockedAvatarAssets.add(variantId);
        }
      }
      // Persist merged list locally for offline access
      final prefs = await SharedPreferences.getInstance();
      await prefs.setStringList('unlockedAvatarAssets', unlockedAvatarAssets);

      developer.log(
        'SHOP: Fetched ${shopItems.length} items, ${serverUnlockedVariants.length} owned.',
        name: 'AppState',
      );
    } catch (e) {
      developer.log('SHOP: fetchShopCatalog error: $e', name: 'AppState');
    } finally {
      isShopLoading = false;
      notifyListeners();
    }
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
    // This is mostly for telemetry/local display as MonetizationService is the source of truth
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('userTier', tier);
    notifyListeners();
  }

  Future<void> toggleProStatus([bool? force]) async {
    if (!kDebugMode && force == null) {
      developer.log('Manual toggleProStatus() bypass is disabled in release builds', name: 'AppState');
      return;
    }
    // Debug method used in settings
    final newPro = force ?? !isPro;
    if (_profile != null) {
      final updated = UserProfile(
        id: _profile!.id,
        email: _profile!.email,
        isPro: newPro,
        freeAnalysesUsed: _profile!.freeAnalysesUsed,
        lastAnalysisReset: _profile!.lastAnalysisReset,
      );
      _profile = updated;
      MonetizationService.instance.updateProStatus(newPro, updated.freeAnalysesUsed);
      
      // Update persistent pro state
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool('isPro', newPro);
      await prefs.setBool('was_pro_last_session', newPro);
      
      notifyListeners();
    }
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
    String? newDisplayName,
    String? newUserAvatar,
    Map<String, dynamic>? newAvatarState,
  }) async {
    final prefs = await SharedPreferences.getInstance();

    // Update local fallback with display name
    if (newDisplayName != null && newDisplayName.isNotEmpty) {
      _userNameFallback = newDisplayName;
      await prefs.setString('userName', _userNameFallback);
    }

    if (newUserAvatar != null) {
      userAvatar = newUserAvatar;
      await prefs.setString('userAvatar', userAvatar);
    }

    if (newAvatarState != null) {
      await prefs.setString('avatarState', jsonEncode(newAvatarState));
    }

    // Optimistically update in-memory profile for instant UI feedback
    if (_profile != null) {
      _profile = _profile!.copyWith(
        displayName: newDisplayName ?? _profile!.displayName,
        avatarUrl: newUserAvatar ?? _profile!.avatarUrl,
        avatarState: newAvatarState ?? _profile!.avatarState,
      );
    } else {
      _profile = UserProfile(
        id: Supabase.instance.client.auth.currentUser?.id ?? 'local_user',
        displayName: newDisplayName ?? _userNameFallback,
        avatarUrl: newUserAvatar ?? userAvatar,
        avatarState: newAvatarState,
        lastAnalysisReset: DateTime.now(),
      );
    }

    // Persist to cloud
    try {
      final user = Supabase.instance.client.auth.currentUser;
      if (user != null) {
        final Map<String, dynamic> updates = {};
        if (newDisplayName != null) updates['display_name'] = newDisplayName;
        if (newUserAvatar != null) updates['avatar_url'] = newUserAvatar;
        if (newAvatarState != null) updates['avatar_state'] = newAvatarState;

        if (updates.isNotEmpty) {
          await Supabase.instance.client
              .from('profiles')
              .update(updates)
              .eq('id', user.id);

          await fetchUserProfile(user.id);
        }
      }
    } catch (e) {
      developer.log('Cloud Profile Update Error: $e', name: 'Auth');
    } finally {
      notifyListeners();
    }
  }

  void resetState() {
    trackers = [];
    categories = [];
    recentEntries = [];
    overallAnalyses = [];
    _userNameFallback = 'Guest User';
    userAvatar = _randomAvatarUrl();
    userStatus = 'Data Enthusiast';
    final seed = extractSeedFromAvatarUrl(userAvatar);
    final initialAvatarState = {'seed': seed};
    _profile = UserProfile(
      id: 'local_user',
      displayName: _userNameFallback,
      avatarUrl: userAvatar,
      avatarState: initialAvatarState,
      lastAnalysisReset: DateTime.now(),
    );
    waitlistSignups = 0;
    abandonedAtLimit = 0;
    feedbackCount = 0;
    hasJoinedWaitlist = false;
    notificationsEnabled = true;
    adsWatchedByFeature = {
      'extra_tracker_slot': 0,
      'custom_notification': 0,
      'ai_analysis_bypass': 0,
    };
    SharedPreferences.getInstance().then((prefs) {
      prefs.setString('userAvatar', userAvatar);
      prefs.setString('avatarState', jsonEncode(initialAvatarState));
    }).catchError((_) {});
    notifyListeners();
  }

  Future<void> clearLocalData() async {
    await NotificationService().cancelAllNotifications();
    await _db.clearAllData();
  }

  Future<void> deduplicateCategories() async {
    if (categories.isEmpty) return;

    final Map<String, List<Category>> nameToCats = {};
    for (var cat in categories) {
      final key = cat.name.trim().toLowerCase();
      nameToCats.putIfAbsent(key, () => []).add(cat);
    }

    bool changed = false;

    for (var entry in nameToCats.entries) {
      final cats = entry.value;
      if (cats.length > 1) {
        final canonical = cats.firstWhere(
          (c) => c.id == 'd3b07384-d113-4956-a5cc-e07e8ef6e611' ||
                 c.id == 'a2b25112-a123-4b68-b789-f07a8df6e622' ||
                 c.id == 'c1b18113-c123-4c68-c789-d07c8df6e633' ||
                 c.id == 'b1b17114-b123-4d68-d789-b07b8df6e644' ||
                 c.id == 'e1b19115-e123-4e68-e789-e07e8df6e655',
          orElse: () => cats.first,
        );

        for (var cat in cats) {
          if (cat.id != canonical.id) {
            developer.log('DEDUPLICATE: Merging duplicate category "${cat.name}" (${cat.id}) into canonical (${canonical.id})', name: 'AppState');
            
            for (int i = 0; i < trackers.length; i++) {
              if (trackers[i].categoryId == cat.id) {
                final updated = trackers[i].copyWith(categoryId: canonical.id);
                trackers[i] = updated;
                await _db.updateTracker(updated);
              }
            }
            
            await _db.deleteCategory(cat.id);
            changed = true;
          }
        }
      }
    }

    if (changed) {
      categories = await _db.getCategories();
      trackers = await _db.getTrackers();
      notifyListeners();
    }
  }

  Future<void> fetchData() async {
    isLoading = true;
    notifyListeners();

    trackers = await _db.getTrackers();
    categories = await _db.getCategories();
    recentEntries = await _db.getRecentEntries();
    overallAnalyses = await _db.getOverallAnalyses();

    // Rigid Quest Data Sync: Read total unique logged days directly from SQLite
    try {
      final dbDays = await _db.getTotalUniqueLoggedDays();
      if (dbDays > _cachedTotalActiveLoggedDays) {
        _cachedTotalActiveLoggedDays = dbDays;
        final prefs = await SharedPreferences.getInstance();
        await prefs.setInt('cached_quest_active_days', _cachedTotalActiveLoggedDays);
      }
    } catch (e) {
      developer.log('Error refreshing unique logged days: $e', name: 'AppState');
    }

    await deduplicateCategories();
    await fetchActiveQuestsAchievements();
    await syncTrophyCount();

    isLoading = false;
    notifyListeners();

    // Background Cleanup for Pro Users
    if (isPro) {
      _syncEngine.syncDeletions().then((_) {
        developer.log('SYNC: Background deletion sync completed.', name: 'AppState');
      });
    }
  }

  Future<TrackerAnalysis> saveAnalysisResult(
    Map<String, dynamic> analysisData, {
    String type = 'period',
    String? timeRange,
  }) async {
    final Map<String, dynamic> enrichedData = Map<String, dynamic>.from(analysisData);
    enrichedData['analysis_type'] = type;
    if (timeRange != null) {
      enrichedData['time_range'] = timeRange;
    }
    final analysis = TrackerAnalysis(
      id: const Uuid().v4(),
      trackerId: 'OVERALL',
      analysisData: jsonEncode(enrichedData),
      createdAt: DateTime.now(),
    );
    await _db.saveOverallAnalysis(analysis);
    overallAnalyses = await _db.getOverallAnalyses();
    notifyListeners();
    return analysis;
  }

  Future<void> deleteOverallAnalysis(String id) async {
    await _db.deleteOverallAnalysis(id);
    overallAnalyses = await _db.getOverallAnalyses();
    notifyListeners();
  }

  Future<void> consumeAnalysisToken() async {
    if (isPro) return;
    
    final user = Supabase.instance.client.auth.currentUser;
    if (user != null) {
      final newVal = freeAnalysesUsed + 1;
      await Supabase.instance.client.from('profiles').update({
        'free_analyses_used': newVal,
      }).eq('id', user.id);
      await fetchUserProfile(user.id);
    }
  }

  String? newlyCreatedTrackerId;
  Set<String> unopenedTrackerIds = {};

  Future<void> _loadUnopenedTrackerIds() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      unopenedTrackerIds = (prefs.getStringList('unopened_tracker_ids') ?? []).toSet();
    } catch (e) {
      developer.log('Error loading unopened tracker IDs: $e', name: 'AppState');
    }
  }

  Future<void> _saveUnopenedTrackerIds() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setStringList('unopened_tracker_ids', unopenedTrackerIds.toList());
    } catch (e) {
      developer.log('Error saving unopened tracker IDs: $e', name: 'AppState');
    }
  }

  bool isTrackerUnopened(String trackerId) {
    return unopenedTrackerIds.contains(trackerId);
  }

  Future<void> markTrackerAsOpened(String trackerId) async {
    bool changed = false;
    if (unopenedTrackerIds.contains(trackerId)) {
      unopenedTrackerIds.remove(trackerId);
      changed = true;
    }
    if (newlyCreatedTrackerId == trackerId) {
      newlyCreatedTrackerId = null;
      changed = true;
    }
    if (changed) {
      await _saveUnopenedTrackerIds();
      notifyListeners();
    }
  }

  void clearNewlyCreatedTracker() {
    newlyCreatedTrackerId = null;
    notifyListeners();
  }

  Future<Tracker> addTracker({
    required String name,
    required String description,
    required List<TrackerField> fields,
    String? categoryId,
  }) async {
    final tracker = Tracker(
      id: const Uuid().v4(),
      name: name,
      description: description,
      fields: fields,
      notificationsEnabled: false,
      categoryId: categoryId,
      pinned: false,
      createdAt: DateTime.now(),
    );

    trackers.insert(0, tracker);
    newlyCreatedTrackerId = tracker.id;
    unopenedTrackerIds.add(tracker.id);
    _saveUnopenedTrackerIds().ignore();
    notifyListeners();

    try {
      final dbTracker = await _db.addTracker(
        name: name,
        description: description,
        fields: fields,
        categoryId: categoryId,
      );
      final index = trackers.indexWhere((t) => t.id == tracker.id);
      if (index != -1) {
        trackers[index] = dbTracker;
      } else {
        trackers.insert(0, dbTracker);
      }
      newlyCreatedTrackerId = dbTracker.id;
      unopenedTrackerIds.add(dbTracker.id);
      _saveUnopenedTrackerIds().ignore();
      HapticFeedback.mediumImpact().ignore();
      await syncTrophyCount();
      notifyListeners();
      return dbTracker;
    } catch (e) {
      trackers.removeWhere((t) => t.id == tracker.id);
      unopenedTrackerIds.remove(tracker.id);
      if (newlyCreatedTrackerId == tracker.id) {
        newlyCreatedTrackerId = null;
      }
      _saveUnopenedTrackerIds().ignore();
      notifyListeners();
      developer.log('Failed to add tracker: $e', name: 'AppState');
      rethrow;
    }
  }

  Future<Category> addCategory(String name, String icon, String color) async {
    final userId = Supabase.instance.client.auth.currentUser?.id;
    final tempCat = Category(
      id: const Uuid().v4(),
      userId: userId,
      name: name,
      icon: icon,
      color: color,
      createdAt: DateTime.now(),
    );

    categories.add(tempCat);
    notifyListeners();

    try {
      final dbCat = await _db.addCategory(name, icon, color);
      final index = categories.indexWhere((c) => c.id == tempCat.id || c.name == name);
      if (index != -1) {
        categories[index] = dbCat;
      } else {
        categories.add(dbCat);
      }
      HapticFeedback.mediumImpact().ignore();
      notifyListeners();
      return dbCat;
    } catch (e) {
      categories.removeWhere((c) => c.id == tempCat.id || c.name == name);
      notifyListeners();
      developer.log('Failed to add category: $e', name: 'AppState');
      rethrow;
    }
  }

  Map<String, List<Tracker>> get groupedTrackers {
    final map = <String, List<Tracker>>{};
    
    // Create sections for all active categories first to ensure they exist
    for (var cat in categories) {
      map[cat.name] = [];
    }
    map['Uncategorized'] = [];

    for (var tracker in trackers) {
      final cat = categories.firstWhere(
        (c) => c.id == tracker.categoryId,
        orElse: () => Category(id: '', name: 'Uncategorized', icon: 'other', color: '#9E9E9E', createdAt: DateTime.now())
      );
      final catName = cat.name.isEmpty ? 'Uncategorized' : cat.name;
      if (!map.containsKey(catName)) {
        map[catName] = [];
      }
      map[catName]!.add(tracker);
    }
    
    // Clean up empty category lists (except Uncategorized if it has trackers)
    map.removeWhere((key, value) => value.isEmpty && key != 'Uncategorized');
    if (map['Uncategorized']!.isEmpty) {
      map.remove('Uncategorized');
    }
    
    return map;
  }

  /// Adds a daily entry and updates the local state immediately for reactivity.
  Future<List<TrackerAchievement>> logDailyEntry(String trackerId, Map<String, dynamic> values, {DateTime? entryDate}) async {
    try {
      HapticFeedback.lightImpact().ignore();
      final entry = await _db.addEntry(trackerId, values, createdAt: entryDate);
      
      // Append to the local list immediately for UI reactivity
      recentEntries.insert(0, entry);

      // Evaluate achievements
      List<TrackerAchievement> newlyUnlocked = [];
      try {
        newlyUnlocked = await _db.evaluateTrackerAchievements(trackerId, entry.id);
        if (newlyUnlocked.isNotEmpty) {
          final user = Supabase.instance.client.auth.currentUser;
          if (user != null) {
            await fetchUserProfile(user.id);
          } else {
            final prefs = await SharedPreferences.getInstance();
            final localCoins = prefs.getInt('cached_coins') ?? 0;
            final localTrophies = prefs.getInt('cached_trophies') ?? 0;
            if (_profile != null) {
              _profile = UserProfile(
                id: _profile!.id,
                email: _profile!.email,
                displayName: _profile!.displayName,
                fullName: _profile!.fullName,
                username: _profile!.username,
                avatarUrl: _profile!.avatarUrl,
                streakCount: _profile!.streakCount,
                lastActiveDate: _profile!.lastActiveDate,
                isPro: _profile!.isPro,
                freeAnalysesUsed: _profile!.freeAnalysesUsed,
                lastAnalysisReset: _profile!.lastAnalysisReset,
                coins: localCoins,
                equippedIconId: _profile!.equippedIconId,
                trophyCount: localTrophies,
              );
            }
          }
          await fetchTrackerAchievements(trackerId);
          await fetchActiveQuestsAchievements();
        }
      } catch (e) {
        developer.log('Error evaluating achievements: $e', name: 'AppState');
      }

      // Re-fetch tracker from DB to sync streaks/logs count
      final dbTracker = await _db.getTracker(trackerId);
      if (dbTracker != null) {
        final trackerIdx = trackers.indexWhere((t) => t.id == trackerId);
        if (trackerIdx != -1) {
          trackers[trackerIdx] = dbTracker;
        }
      }
      
      // Streak Sync Logic
      if (_profile != null && isAuthenticated) {
        final now = DateTime.now();
        final today = DateTime(now.year, now.month, now.day);
        final lastActive = _profile!.lastActiveDate;
        
        bool needsStreakUpdate = false;
        int newStreak = _profile!.streakCount;

        if (lastActive == null) {
          needsStreakUpdate = true;
          newStreak = 1;
        } else {
          final lastDate = DateTime(lastActive.year, lastActive.month, lastActive.day);
          final diff = today.difference(lastDate).inDays;
          
          if (diff == 1) {
            needsStreakUpdate = true;
            newStreak += 1;
          } else if (diff > 1) {
            needsStreakUpdate = true;
            newStreak = 1;
          } else if (diff == 0 && newStreak == 0) {
             needsStreakUpdate = true;
             newStreak = 1;
          }
        }
        
        if (needsStreakUpdate) {
          final user = Supabase.instance.client.auth.currentUser;
          if (user != null) {
            Supabase.instance.client.from('profiles').update({
               'streak_count': newStreak,
               'last_active_date': now.toIso8601String(),
            }).eq('id', user.id).then((_) {
               fetchUserProfile(user.id);
            });
            
            _profile = UserProfile(
               id: _profile!.id,
               email: _profile!.email,
               displayName: _profile!.displayName,
               fullName: _profile!.fullName,
               username: _profile!.username,
               avatarUrl: _profile!.avatarUrl,
               streakCount: newStreak,
               lastActiveDate: now,
               isPro: _profile!.isPro,
               freeAnalysesUsed: _profile!.freeAnalysesUsed,
               lastAnalysisReset: _profile!.lastAnalysisReset,
               coins: _profile!.coins,
               equippedIconId: _profile!.equippedIconId,
               trophyCount: _profile!.trophyCount,
            );
          }
        }
      }

      // Recalculate & cache rigid Quest Progress
      try {
        final updatedDays = await _db.getTotalUniqueLoggedDays();
        if (updatedDays > _cachedTotalActiveLoggedDays) {
          _cachedTotalActiveLoggedDays = updatedDays;
          final prefs = await SharedPreferences.getInstance();
          await prefs.setInt('cached_quest_active_days', _cachedTotalActiveLoggedDays);
        }
      } catch (_) {}

      // Always sync trophy count (including Quest stage milestone trophies: totalDays ~/ 7)
      await syncTrophyCount();

      notifyListeners();

      // Log Telemetry Event
      await TelemetryService().logEvent('daily_entry_logged', payload: {
        'tracker_id': trackerId,
        'entry_id': entry.id,
      });

      return newlyUnlocked;

    } catch (e) {
      developer.log('SYNC ERROR (logDailyEntry): $e', name: 'AppState');
      rethrow;
    }
  }

  Future<void> _updateTrackerInStateAndDb(Tracker updated) async {
    final idx = trackers.indexWhere((t) => t.id == updated.id);
    if (idx != -1) {
      trackers[idx] = updated;
      notifyListeners();
    }
    try {
      await _db.updateTracker(updated);
    } catch (e) {
      developer.log('Failed to update tracker: $e', name: 'AppState');
      await fetchData(); // Rollback local state
      rethrow;
    }
  }

  Future<void> updateTracker(Tracker updated) async {
    await _updateTrackerInStateAndDb(updated);
  }

  // ── Gamification Methods ───────────────────────────────────────────────────

  /// Toggles the [isCore] flag on a tracker (optimistic UI + DB write).
  Future<void> toggleCoreStatus(Tracker tracker) async {
    final updated = tracker.copyWith(isCore: !tracker.isCore);
    await _updateTrackerInStateAndDb(updated);
    // Sync to cloud if signed in
    final user = Supabase.instance.client.auth.currentUser;
    if (user != null) {
      Supabase.instance.client
          .from('trackers')
          .update({'is_core': updated.isCore})
          .eq('id', tracker.id)
          .then((_) {})
          .catchError((e) { developer.log('Cloud core toggle failed: $e', name: 'AppState'); return null; });
    }
    developer.log(
      'GAMIFY: Tracker "${tracker.name}" is now ${updated.isCore ? "Core" : "Flex"}',
      name: 'AppState',
    );
  }

  /// Sets a tracker as Focus with a specific frequency, target, and notification routine.
  Future<void> enableFocusMode(
    Tracker tracker,
    String frequencyType,
    int targetLogsPerPeriod,
    String? notificationRoutine,
  ) async {
    final updated = tracker.copyWith(
      isCore: true,
      frequencyType: frequencyType,
      targetLogsPerPeriod: targetLogsPerPeriod,
      notificationsEnabled: notificationRoutine != null,
      notificationRoutine: notificationRoutine,
    );
    await _updateTrackerInStateAndDb(updated);

    // Sync to cloud if signed in
    final user = Supabase.instance.client.auth.currentUser;
    if (user != null) {
      Supabase.instance.client.from('trackers').update({
        'is_core': true,
        'frequency_type': frequencyType,
        'target_logs_per_period': targetLogsPerPeriod,
        'notifications_enabled': notificationRoutine != null,
        'notification_routine': notificationRoutine,
      }).eq('id', tracker.id).ignore();
    }

    // Sync local notifications
    if (notificationRoutine != null) {
      await NotificationService().syncTrackerNotifications(updated);
    }
  }

  /// Updates a tracker’s scheduling frequency and log target.
  Future<void> setTrackerFrequency(
    Tracker tracker,
    String frequencyType,
    int targetLogsPerPeriod,
  ) async {
    final updated = tracker.copyWith(
      frequencyType: frequencyType,
      targetLogsPerPeriod: targetLogsPerPeriod,
    );
    await _updateTrackerInStateAndDb(updated);
    // Sync to cloud if signed in
    final user = Supabase.instance.client.auth.currentUser;
    if (user != null) {
      Supabase.instance.client.from('trackers').update({
        'frequency_type': frequencyType,
        'target_logs_per_period': targetLogsPerPeriod,
      }).eq('id', tracker.id).ignore();
    }
  }

  // ── Coin Engine ────────────────────────────────────────────────────────────

  /// Called after every [logDailyEntry]. Determines and awards coins.
  ///
  /// Rules:
  /// • Flex tracker log → +1 coin, capped at 5 per calendar day.
  /// • All daily Core trackers completed → Jackpot once per calendar day.
  ///   Jackpot formula: 10 + (coreTrackers.length * 3)

  /// The most recent jackpot amount (non-zero means celebrate).
  /// UI reads this once and then clears it via [clearJackpot].
  int _jackpotEarned = 0;
  int get jackpotEarned => _jackpotEarned;
  void clearJackpot() {
    _jackpotEarned = 0;
  }

  int _weeklyJackpotEarned = 0;
  int get weeklyJackpotEarned => _weeklyJackpotEarned;
  void clearWeeklyJackpot() {
    _weeklyJackpotEarned = 0;
  }

  int _focusCompletedEarned = 0;
  int get focusCompletedEarned => _focusCompletedEarned;
  void clearFocusCompletedEarned() {
    _focusCompletedEarned = 0;
  }

  /// Increments the local [UserProfile.coins] and persists to Supabase.
  Future<void> _updateCoinsLocally(int delta) async {
    if (_profile == null) return;
    final newCoins = (_profile!.coins + delta).clamp(0, 999999);
    _profile = UserProfile(
      id: _profile!.id,
      email: _profile!.email,
      displayName: _profile!.displayName,
      fullName: _profile!.fullName,
      username: _profile!.username,
      avatarUrl: _profile!.avatarUrl,
      streakCount: _profile!.streakCount,
      lastActiveDate: _profile!.lastActiveDate,
      isPro: _profile!.isPro,
      freeAnalysesUsed: _profile!.freeAnalysesUsed,
      lastAnalysisReset: _profile!.lastAnalysisReset,
      avatarState: _profile!.avatarState,
      proStartedDate: _profile!.proStartedDate,
      nextPaymentDueDate: _profile!.nextPaymentDueDate,
      proEndDate: _profile!.proEndDate,
      coins: newCoins,
      equippedIconId: _profile!.equippedIconId,
    );
    notifyListeners();

    // Persist to Supabase
    final user = Supabase.instance.client.auth.currentUser;
    if (user != null) {
      Supabase.instance.client
          .from('profiles')
          .update({'coins': newCoins})
          .eq('id', user.id)
          .then((_) {})
          .catchError((e) { developer.log('GAMIFY: Coin sync failed: $e', name: 'AppState'); return null; });
    }
  }

  Future<void> incrementRoutineCount(Tracker tracker) async {
    final updated = tracker.copyWith(
      freeRoutinesGenerated: tracker.freeRoutinesGenerated + 1,
    );
    await _updateTrackerInStateAndDb(updated);
  }

  Future<void> pinTracker(Tracker tracker) async {
    final updated = tracker.copyWith(
      pinned: !tracker.pinned,
    );
    await _updateTrackerInStateAndDb(updated);
  }

  Future<void> toggleTrackerNotification(Tracker tracker, bool enabled) async {
    final updated = tracker.copyWith(
      notificationsEnabled: enabled,
    );
    await _updateTrackerInStateAndDb(updated);
    
    // Sync with OS Notification system
    if (enabled && tracker.notificationRoutine != null) {
      await NotificationService().syncTrackerNotifications(updated);
    } else {
      await NotificationService().cancelTrackerNotifications(tracker.id);
    }
  }

  Future<void> eraseAllSchedules() async {
    for (int i = 0; i < trackers.length; i++) {
      final tracker = trackers[i];
      if (tracker.notificationRoutine != null || tracker.notificationsEnabled) {
        final updated = tracker.copyWith(
          notificationRoutine: null, // Wipe the routine
          notificationsEnabled: false, // Turn off notifications
        );
        trackers[i] = updated;
        try {
          await _db.updateTracker(updated);
        } catch (e) {
          developer.log('Failed to erase schedules: $e', name: 'AppState');
        }
        await NotificationService().cancelTrackerNotifications(tracker.id);
      }
    }
    notifyListeners();
  }

  Future<void> copyTracker(Tracker tracker) async {
    final copy = Tracker(
      id: const Uuid().v4(),
      name: '${tracker.name} (Copy)',
      description: tracker.description,
      fields: tracker.fields,
      notificationsEnabled: false,
      categoryId: tracker.categoryId,
      pinned: false,
      createdAt: DateTime.now(),
    );

    trackers.insert(0, copy);
    notifyListeners();

    try {
      final dbCopy = await _db.addTracker(
        name: '${tracker.name} (Copy)',
        description: tracker.description,
        fields: tracker.fields,
        categoryId: tracker.categoryId,
      );
      final index = trackers.indexWhere((t) => t.id == copy.id);
      if (index != -1) {
        trackers[index] = dbCopy;
      } else {
        trackers.insert(0, dbCopy);
      }
      notifyListeners();
    } catch (e) {
      trackers.removeWhere((t) => t.id == copy.id);
      notifyListeners();
      developer.log('Failed to copy tracker: $e', name: 'AppState');
      rethrow;
    }
  }

  Future<void> deleteTracker(String id) async {
    await NotificationService().cancelTrackerNotifications(id);
    final previousTrackers = List<Tracker>.from(trackers);
    trackers.removeWhere((t) => t.id == id);
    notifyListeners();

    try {
      await _db.deleteTracker(id);
      await syncTrophyCount();
    } catch (e) {
      developer.log('Failed to delete tracker: $e', name: 'AppState');
      trackers = previousTrackers;
      notifyListeners();
      rethrow;
    }
  }

  Future<void> deleteEntry(String id) async {
    final previousEntries = List<Entry>.from(recentEntries);
    recentEntries.removeWhere((e) => e.id == id);
    notifyListeners();

    try {
      await _db.deleteEntry(id);
      try {
        final updatedDays = await _db.getTotalUniqueLoggedDays();
        _cachedTotalActiveLoggedDays = updatedDays;
        final prefs = await SharedPreferences.getInstance();
        await prefs.setInt('cached_quest_active_days', _cachedTotalActiveLoggedDays);
      } catch (_) {}
      await syncTrophyCount();
    } catch (e) {
      developer.log('Failed to delete entry: $e', name: 'AppState');
      recentEntries = previousEntries;
      notifyListeners();
      rethrow;
    }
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

  Future<void> setTheme(String themeStr) async {
    final prefs = await SharedPreferences.getInstance();
    _activeTheme = themeStr;
    await prefs.setString('theme', themeStr);
    notifyListeners();
  }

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


  // Telemetry Mutators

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

  Future<void> incrementFeedbackCount() async {
    final prefs = await SharedPreferences.getInstance();
    feedbackCount++;
    await prefs.setInt('feedbackCount', feedbackCount);
    notifyListeners();
  }

  // Monetization Proxies for UI compatibility
  void grantBonusTracker() {
    MonetizationService.instance.grantBonusTracker();
    notifyListeners();
  }



  Future<void> incrementTrackerLimitReached() async {
    await TelemetryService().logEvent('tracker_limit_reached');
  }

  Future<void> incrementAnalysisLimitReached() async {
    await TelemetryService().logEvent('analysis_limit_reached');
  }
}

class GoalProgressInfo {
  final double progressRatio;
  final String currentValueLabel;
  GoalProgressInfo({required this.progressRatio, required this.currentValueLabel});
}
typedef QuestProgressInfo = GoalProgressInfo;
