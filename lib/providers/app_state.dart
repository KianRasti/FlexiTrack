import 'package:flutter/foundation.dart' hide Category;
import 'package:shared_preferences/shared_preferences.dart';
import 'dart:convert';
import 'dart:developer' as developer;
import 'package:uuid/uuid.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../services/database_service.dart';
import '../models/models.dart';
import '../models/user_profile.dart';
import '../services/notification_service.dart';
import '../services/telemetry_service.dart';
import '../services/sync_engine.dart';
import '../services/monetization_service.dart';
import '../services/purchases_service.dart';

class AppState extends ChangeNotifier {
  final DatabaseService _db = DatabaseService.instance;
  final SyncEngine _syncEngine = SyncEngine();

  List<Tracker> trackers = [];
  List<Category> categories = [];
  List<Entry> recentEntries = [];
  List<TrackerAnalysis> overallAnalyses = [];
  bool isLoading = true;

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
    await loadSettings();
    await fetchData();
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
      } else {
        developer.log('Profile not found, waiting for DB trigger to finish...', name: 'Auth');
        // The PostgreSQL trigger should create it instantly via handle_new_user
      }
    } catch (e) {
      developer.log('Fetch profile failed: $e', name: 'Auth');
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
    userAvatar =
        prefs.getString('userAvatar') ?? _randomAvatarUrl();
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

    // Optimistically update in-memory profile for instant UI feedback
    if (_profile != null) {
      _profile = UserProfile(
        id: _profile!.id,
        email: _profile!.email,
        displayName: newDisplayName ?? _profile!.displayName,
        fullName: _profile!.fullName,
        username: _profile!.username,
        avatarUrl: newUserAvatar ?? _profile!.avatarUrl,
        streakCount: _profile!.streakCount,
        lastActiveDate: _profile!.lastActiveDate,
        isPro: _profile!.isPro,
        freeAnalysesUsed: _profile!.freeAnalysesUsed,
        lastAnalysisReset: _profile!.lastAnalysisReset,
        avatarState: newAvatarState ?? _profile!.avatarState,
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
    _profile = null;
    waitlistSignups = 0;
    abandonedAtLimit = 0;
    feedbackCount = 0;
    hasJoinedWaitlist = false;
    _userNameFallback = 'Guest User';
    userAvatar = _randomAvatarUrl();
    userStatus = 'Data Enthusiast';
    notificationsEnabled = true;
    adsWatchedByFeature = {
      'extra_tracker_slot': 0,
      'custom_notification': 0,
      'ai_analysis_bypass': 0,
    };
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

    await deduplicateCategories();

    isLoading = false;
    notifyListeners();

    // Background Cleanup for Pro Users
    if (isPro) {
      _syncEngine.syncDeletions().then((_) {
        developer.log('SYNC: Background deletion sync completed.', name: 'AppState');
      });
    }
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

  Future<void> addTracker({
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
      notifyListeners();
    } catch (e) {
      trackers.removeWhere((t) => t.id == tracker.id);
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

  /// Priority 5: Safe Append-to-State Pattern
  /// Adds a daily entry and updates the local state immediately for reactivity.
  Future<void> logDailyEntry(String trackerId, Map<String, dynamic> values, {DateTime? entryDate}) async {
    try {
      final entry = await _db.addEntry(trackerId, values, createdAt: entryDate);
      
      // Append to the local list immediately for UI reactivity (e.g., Profile Streak)
      recentEntries.insert(0, entry);
      // Keep only last 50 for performance
      if (recentEntries.length > 50) {
        recentEntries = recentEntries.sublist(0, 50);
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
            // Async background update
            Supabase.instance.client.from('profiles').update({
               'streak_count': newStreak,
               'last_active_date': now.toIso8601String(),
            }).eq('id', user.id).then((_) {
               // Re-fetch profile quietly
               fetchUserProfile(user.id);
            });
            
            // Instantly mutate local profile object for UI freshness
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
            );
          }
        }
      }

      notifyListeners();

      // Log Telemetry Event
      await TelemetryService().logEvent('daily_entry_logged', payload: {
        'tracker_id': trackerId,
        'entry_id': entry.id,
      });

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

  Future<void> incrementRoutineCount(Tracker tracker) async {
    final updated = Tracker(
      id: tracker.id,
      name: tracker.name,
      description: tracker.description,
      fields: tracker.fields,
      notificationRoutine: tracker.notificationRoutine,
      notificationsEnabled: tracker.notificationsEnabled,
      categoryId: tracker.categoryId,
      pinned: tracker.pinned,
      notificationType: tracker.notificationType,
      customMsgText: tracker.customMsgText,
      scheduledTime: tracker.scheduledTime,
      sharableId: tracker.sharableId,
      routinesGenerated: tracker.routinesGenerated,
      freeRoutinesGenerated: tracker.freeRoutinesGenerated + 1,
      createdAt: tracker.createdAt,
    );
    await _updateTrackerInStateAndDb(updated);
  }

  Future<void> pinTracker(Tracker tracker) async {
    final updated = Tracker(
      id: tracker.id,
      name: tracker.name,
      description: tracker.description,
      fields: tracker.fields,
      notificationRoutine: tracker.notificationRoutine,
      notificationsEnabled: tracker.notificationsEnabled,
      categoryId: tracker.categoryId,
      pinned: !tracker.pinned,
      createdAt: tracker.createdAt,
    );
    await _updateTrackerInStateAndDb(updated);
  }

  Future<void> toggleTrackerNotification(Tracker tracker, bool enabled) async {
    final updated = Tracker(
      id: tracker.id,
      name: tracker.name,
      description: tracker.description,
      fields: tracker.fields,
      notificationRoutine: tracker.notificationRoutine,
      notificationsEnabled: enabled,
      categoryId: tracker.categoryId,
      pinned: tracker.pinned,
      createdAt: tracker.createdAt,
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
        final updated = Tracker(
          id: tracker.id,
          name: tracker.name,
          description: tracker.description,
          fields: tracker.fields,
          notificationRoutine: null, // Wipe the routine
          notificationsEnabled: false, // Turn off notifications
          categoryId: tracker.categoryId,
          pinned: tracker.pinned,
          createdAt: tracker.createdAt,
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
