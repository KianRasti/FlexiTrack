import 'package:flutter/material.dart';
import 'dart:ui';
import 'dart:developer' as developer;
import 'dart:async';
import 'dart:convert';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:provider/provider.dart';
import 'package:supabase_flutter/supabase_flutter.dart'; // 1. Added Supabase Import
import 'package:google_mobile_ads/google_mobile_ads.dart' hide AppState;
import 'package:app_links/app_links.dart';
import 'env/env.dart';
import 'providers/app_state.dart';
import 'utils/theme.dart';
import 'package:showcaseview/showcaseview.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'screens/home_screen.dart';
import 'screens/profile_screen.dart';
import 'screens/agent_copilot_screen.dart';
import 'screens/analysis_screen.dart';
import 'screens/settings_screen.dart';
import 'screens/update_password_screen.dart';
import 'screens/tracker_view_screen.dart';
import 'screens/onboarding_screen.dart';
import 'widgets/felix_animations.dart';
import 'services/telemetry_service.dart';
import 'services/acquisition_service.dart';
import 'services/notification_service.dart';
import 'services/remote_broadcast_service.dart';
import 'services/navigation_service.dart';
import 'services/sync_engine.dart';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';
import 'services/ad_service.dart';
import 'package:workmanager/workmanager.dart';
import 'services/purchases_service.dart';

@pragma('vm:entry-point')
void callbackDispatcher() {
  Workmanager().executeTask((task, inputData) async {
    // A dummy task to satisfy any lingering job requests in Android OS.
    return true;
  });
}

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  
  // Clear any old/corrupt Workmanager jobs stuck in the OS.
  Workmanager().initialize(callbackDispatcher);
  Workmanager().cancelAll();
  
  // Initialize AdMob
  await MobileAds.instance.initialize();
  await Supabase.initialize(
    url: Env.supabaseUrl,
    // ignore: deprecated_member_use
    anonKey: Env.supabaseAnonKey,
  );

  await NotificationService().init();
  await PurchasesService.init();

  runApp(
    ChangeNotifierProvider(
      create: (context) => AppState(),
      child: const FlexiTrackApp(),
    ),
  );
}

class FlexiTrackApp extends StatelessWidget {
  const FlexiTrackApp({super.key});

  @override
  Widget build(BuildContext context) {
    return Consumer<AppState>(
      builder: (context, appState, child) {
        ThemeMode themeMode = ThemeMode.system;
        ThemeData themeData = AppTheme.lightTheme;

        if (appState.activeTheme == 'light') {
          themeMode = ThemeMode.light;
          themeData = AppTheme.lightTheme;
        } else if (appState.activeTheme == 'dark') {
          themeMode = ThemeMode.dark;
          themeData = AppTheme.darkTheme;
        } else if (appState.activeTheme == 'blossom') {
          themeMode = ThemeMode.light;
          themeData = AppTheme.blossomTheme;
        }

        return MaterialApp(
          navigatorKey: NavigationService.navigatorKey,
          title: 'FlexiTrack',
          debugShowCheckedModeBanner: false,
          theme: themeData,
          darkTheme: AppTheme.darkTheme,
          themeMode: themeMode,
          scrollBehavior: const AppScrollBehavior(),
          builder: (context, child) {
            final mediaQueryData = MediaQuery.of(context);
            final clampedScale = mediaQueryData.textScaler.scale(1.0).clamp(0.85, 1.25);
            return MediaQuery(
              data: mediaQueryData.copyWith(
                textScaler: TextScaler.linear(clampedScale),
              ),
              child: child!,
            );
          },
          // ignore: deprecated_member_use
          home: ShowCaseWidget(builder: (context) => const MainLayout()),
        );
      },
    );
  }
}

class AppScrollBehavior extends MaterialScrollBehavior {
  const AppScrollBehavior();

  @override
  Set<PointerDeviceKind> get dragDevices => {
        PointerDeviceKind.touch,
        PointerDeviceKind.mouse,
        PointerDeviceKind.stylus,
        PointerDeviceKind.trackpad,
      };
}

class MainLayout extends StatefulWidget {
  const MainLayout({super.key});

  @override
  State<MainLayout> createState() => _MainLayoutState();
}

class _MainLayoutState extends State<MainLayout> with WidgetsBindingObserver {
  int _selectedIndex = 0;
  final GlobalKey _one = GlobalKey(); // Summary Card
  final GlobalKey _two = GlobalKey(); // FAB Add Tracker
  final GlobalKey _three = GlobalKey(); // Profile Nav Item
  final GlobalKey _four = GlobalKey(); // Analysis Nav Item
  final GlobalKey _five = GlobalKey(); // Settings Nav Item
  StreamSubscription<Uri>? _deepLinkSub;
  StreamSubscription<String>? _notifSub;
  StreamSubscription<List<ConnectivityResult>>? _connectivitySub;
  VoidCallback? _appStateListener;

  late final List<Widget> _screens;

  void _onItemTapped(int index) {
    setState(() {
      _selectedIndex = index;
    });
  }

  void _openUpdatePassword() {
    if (!mounted) return;
    Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => const UpdatePasswordScreen()),
    );
  }

  void _initDeepLinks() {
    final appLinks = AppLinks();

    // Handle the case where the app was launched cold from the reset link
    appLinks.getInitialLink().then((uri) {
      if (uri != null) {
        developer.log('Deep link (cold start): $uri', name: 'DeepLink');
        if (uri.scheme == 'flexitrack' && uri.host == 'reset-password') {
          _openUpdatePassword();
        }
      }
    });

    // Handle deep links while the app is already running / in background
    _deepLinkSub = appLinks.uriLinkStream.listen((uri) {
      developer.log('Deep link (warm): $uri', name: 'DeepLink');
      if (uri.scheme == 'flexitrack' && uri.host == 'reset-password') {
        _openUpdatePassword();
      }
    }, onError: (e) {
      developer.log('Deep link stream error: $e', name: 'DeepLink');
    });
  }

  void _startShowcase() {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => OnboardingScreen(
          onNavigateToTab: (index) {
            setState(() {
              _selectedIndex = index;
            });
          },
        ),
      ),
    );
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _screens = [
      HomeScreen(
        summaryCardKey: _one,
        onStartShowcase: _startShowcase,
      ),
      const ProfileScreen(),
      const AnalysisScreen(),
      const SettingsScreen(),
    ];
    AdService.instance.loadRewardedAd();
    _initDeepLinks();
    
    // Listen to notification taps when the app is in foreground/background
    _notifSub = NotificationService().selectNotificationStream.stream.listen((trackerId) {
      developer.log('Notification tapped stream event received. Redirecting to tracker: $trackerId', name: 'Notif');
      _redirectToTracker(trackerId);
    });

    // Drain outbox and pull delta whenever network connection is restored
    _connectivitySub = Connectivity().onConnectivityChanged.listen((results) {
      if (results.any((r) => r != ConnectivityResult.none)) {
        developer.log('NETWORK: Connection restored. Flushing outbox & pulling delta...', name: 'Sync');
        SyncEngine().drainOutbox();
        SyncEngine().pullIncrementalDelta();
      }
    });

    WidgetsBinding.instance.addPostFrameCallback((_) {
      final state = context.read<AppState>();
      TelemetryService().triggerDailyPulse(state);
      AcquisitionService().init();
      RemoteBroadcastService.instance.init(context, state);
      _checkFirstLaunch();

      // Listen for AppState.passwordRecoveryPending changes
      // (set by AppState when the passwordRecovery auth event fires).
      _appStateListener = () {
        if (state.passwordRecoveryPending) {
          _openUpdatePassword();
        }
      };
      state.addListener(_appStateListener!);
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    super.didChangeAppLifecycleState(state);
    if (state == AppLifecycleState.resumed) {
      developer.log('LIFECYCLE: App resumed. Flushing outbox and checking remote delta...', name: 'Sync');
      SyncEngine().drainOutbox();
      SyncEngine().pullIncrementalDelta();
      if (mounted) {
        final appState = context.read<AppState>();
        RemoteBroadcastService.instance.init(context, appState);
      }
    } else if (state == AppLifecycleState.paused) {
      developer.log('LIFECYCLE: App paused. Suspending realtime channels to preserve battery...', name: 'Sync');
      RemoteBroadcastService.instance.dispose();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _deepLinkSub?.cancel();
    _notifSub?.cancel();
    _connectivitySub?.cancel();
    RemoteBroadcastService.instance.dispose();
    // Remove the provider listener to avoid leaks
    final state = context.read<AppState>();
    if (_appStateListener != null) state.removeListener(_appStateListener!);
    super.dispose();
  }

  void _redirectToTracker(String trackerId) {
    if (!mounted) return;
    final appState = context.read<AppState>();
    
    // Search the user's trackers list for this specific trackerId
    try {
      final tracker = appState.trackers.firstWhere(
        (t) => t.id == trackerId,
      );
      
      developer.log('Redirecting user to TrackerViewScreen for tracker: ${tracker.name}', name: 'Notif');
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (context) => TrackerViewScreen(tracker: tracker),
        ),
      );
    } catch (e) {
      developer.log('Could not redirect to tracker: tracker ID $trackerId not found or not loaded yet. Error: $e', name: 'Notif');
    }
  }

  Future<void> _checkFirstLaunch() async {
    final prefs = await SharedPreferences.getInstance();
    final accepted = prefs.getBool('legal_accepted') ?? false;
    if (!accepted && mounted) {
      await _showTermsAcceptanceDialog();
    }

    // Check if the app was launched by tapping on a notification (Cold Start)
    try {
      final FlutterLocalNotificationsPlugin plugin = FlutterLocalNotificationsPlugin();
      final NotificationAppLaunchDetails? launchDetails = await plugin.getNotificationAppLaunchDetails();
      if (launchDetails?.didNotificationLaunchApp ?? false) {
        final payload = launchDetails?.notificationResponse?.payload;
        if (payload != null && payload.isNotEmpty) {
          final data = jsonDecode(payload);
          final trackerId = data['tracker_id'] as String?;
          if (trackerId != null) {
            developer.log('App launched from notification. Scheduling redirect for tracker: $trackerId', name: 'Notif');
            WidgetsBinding.instance.addPostFrameCallback((_) {
              _redirectToTracker(trackerId);
            });
          }
        }
      }
    } catch (e) {
      developer.log('Error checking notification app launch: $e', name: 'Notif');
    }

    final hasPromptedName = prefs.getBool('has_prompted_user_name') ?? false;
    if (!hasPromptedName && mounted) {
      await _showInitialNamePromptDialog();
      await prefs.setBool('has_prompted_user_name', true);
    }

    final hasChosenTheme = prefs.getBool('has_chosen_initial_theme') ?? false;
    if (!hasChosenTheme && mounted) {
      await _showThemeSelectionDialog();
      await prefs.setBool('has_chosen_initial_theme', true);
    }

    final isFirstLaunch = prefs.getBool('is_first_launch') ?? true;
    if (isFirstLaunch) {
      // Direct initial launch straight to HomeScreen with Quick Guide & Shortcuts overlay
      await prefs.setBool('is_first_launch', false);
    }
  }

  Future<void> _showInitialNamePromptDialog() async {
    final appState = Provider.of<AppState>(context, listen: false);
    final prefs = await SharedPreferences.getInstance();
    final nameController = TextEditingController();

    final currentName = appState.getDisplayName();
    if (!currentName.toLowerCase().startsWith('user') && currentName != 'Guest User' && currentName != 'Guest') {
      nameController.text = currentName;
    }

    if (!mounted) return;
    await showDialog(
      context: context,
      barrierDismissible: false,
      builder: (BuildContext dialogContext) {
        final colors = Theme.of(context).extension<AppThemeColors>()!;
        final isDark = Theme.of(context).brightness == Brightness.dark;

        return PopScope(
          canPop: false,
          child: Dialog(
            backgroundColor: isDark ? const Color(0xFF1E1E2E) : Colors.white,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
            child: Padding(
              padding: const EdgeInsets.all(24.0),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: colors.primary.withValues(alpha: 0.12),
                      shape: BoxShape.circle,
                    ),
                    child: Icon(Icons.waving_hand_rounded, size: 36, color: colors.primary),
                  ),
                  const SizedBox(height: 16),
                  const Text(
                    'Welcome to FlexiTrack! 👋',
                    style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold, letterSpacing: -0.5),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'What should we call you?',
                    style: TextStyle(fontSize: 14, color: isDark ? Colors.grey[400] : Colors.grey[600]),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 20),
                  TextField(
                    controller: nameController,
                    autofocus: true,
                    textCapitalization: TextCapitalization.words,
                    decoration: InputDecoration(
                      hintText: 'Enter your name (e.g. Alex)',
                      filled: true,
                      fillColor: isDark ? Colors.white.withValues(alpha: 0.05) : Colors.grey[100],
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(16),
                        borderSide: BorderSide.none,
                      ),
                      prefixIcon: const Icon(Icons.person_rounded),
                    ),
                  ),
                  const SizedBox(height: 24),
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton(
                      onPressed: () async {
                        final input = nameController.text.trim();
                        final finalName = input.isNotEmpty ? input : 'Friend';
                        await appState.updateProfile(newDisplayName: finalName);
                        await prefs.setBool('has_prompted_user_name', true);
                        if (dialogContext.mounted) {
                          Navigator.pop(dialogContext);
                        }
                      },
                      style: ElevatedButton.styleFrom(
                        backgroundColor: colors.primary,
                        foregroundColor: Colors.white,
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                        padding: const EdgeInsets.symmetric(vertical: 14),
                      ),
                      child: const Text('Save & Continue', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Future<void> _showThemeSelectionDialog() async {
    final appState = Provider.of<AppState>(context, listen: false);
    String selectedTheme = appState.activeTheme;

    await showDialog(
      context: context,
      barrierDismissible: false,
      builder: (BuildContext context) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            final colors = Theme.of(context).extension<AppThemeColors>()!;
            final isDark = Theme.of(context).brightness == Brightness.dark;

            Widget buildThemeOption({
              required String themeValue,
              required String title,
              required String description,
              required IconData icon,
              required Color accentColor,
            }) {
              final isSelected = selectedTheme == themeValue;
              return Container(
                margin: const EdgeInsets.only(bottom: 12),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(16),
                  boxShadow: [
                    if (isSelected)
                      BoxShadow(
                        color: accentColor.withValues(alpha: 0.15),
                        blurRadius: 12,
                        offset: const Offset(0, 4),
                      ),
                  ],
                ),
                child: Material(
                  color: isSelected
                      ? accentColor.withValues(alpha: 0.08)
                      : colors.surfaceContainerLow,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                    side: BorderSide(
                      color: isSelected ? accentColor : (isDark ? Colors.grey[800]! : Colors.grey[200]!),
                      width: isSelected ? 2.0 : 1.0,
                    ),
                  ),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(16),
                    onTap: () {
                      setDialogState(() {
                        selectedTheme = themeValue;
                      });
                      // Update the theme instantly in the background for live preview
                      appState.setTheme(themeValue);
                    },
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                      child: Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.all(10),
                            decoration: BoxDecoration(
                              color: isSelected
                                  ? accentColor.withValues(alpha: 0.15)
                                  : (isDark ? Colors.grey[800] : Colors.grey[100]),
                              shape: BoxShape.circle,
                            ),
                            child: Icon(
                              icon,
                              color: isSelected ? accentColor : (isDark ? Colors.grey[400] : Colors.grey[600]),
                              size: 20,
                            ),
                          ),
                          const SizedBox(width: 14),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  title,
                                  style: TextStyle(
                                    fontSize: 15,
                                    fontWeight: FontWeight.bold,
                                    color: isSelected ? accentColor : null,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  description,
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: isDark ? Colors.grey[400] : Colors.grey[600],
                                  ),
                                ),
                              ],
                            ),
                          ),
                          if (isSelected)
                            Icon(
                              Icons.check_circle,
                              color: accentColor,
                              size: 20,
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
              );
            }

            return PopScope(
              canPop: false,
              child: Dialog(
                backgroundColor: colors.surfaceContainerLowest,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(24),
                ),
                child: SingleChildScrollView(
                  child: Padding(
                    padding: const EdgeInsets.all(20.0),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Text(
                          'Choose Your Theme',
                          style: TextStyle(
                            fontSize: 22,
                            fontWeight: FontWeight.bold,
                            letterSpacing: -0.5,
                          ),
                          textAlign: TextAlign.center,
                        ),
                        const SizedBox(height: 6),
                        Text(
                          'Select a visual style. You can change this later in Settings at any time.',
                          style: TextStyle(
                            fontSize: 13,
                            color: isDark ? Colors.grey[400] : Colors.grey[600],
                          ),
                          textAlign: TextAlign.center,
                        ),
                        const SizedBox(height: 20),
                        buildThemeOption(
                          themeValue: 'system',
                          title: 'System Default',
                          description: 'Follow your device\'s light/dark settings',
                          icon: Icons.phone_android,
                          accentColor: colors.primary,
                        ),
                        buildThemeOption(
                          themeValue: 'light',
                          title: 'Light Theme',
                          description: 'Clean, bright, and classic design',
                          icon: Icons.light_mode,
                          accentColor: const Color(0xFF2563EB),
                        ),
                        buildThemeOption(
                          themeValue: 'dark',
                          title: 'Dark Theme',
                          description: 'Comfortable on eyes in dark rooms',
                          icon: Icons.dark_mode,
                          accentColor: const Color(0xFF6366F1),
                        ),
                        buildThemeOption(
                          themeValue: 'blossom',
                          title: 'Blossom Pink Theme 🌸',
                          description: 'Stunning, custom cherry blossom theme',
                          icon: Icons.spa,
                          accentColor: const Color(0xFFFF85A7),
                        ),
                        const SizedBox(height: 16),
                        Container(
                          width: double.infinity,
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(16),
                            boxShadow: [
                              BoxShadow(
                                color: colors.primary.withValues(alpha: 0.3),
                                blurRadius: 12,
                                offset: const Offset(0, 4),
                              ),
                            ],
                          ),
                          child: ElevatedButton(
                            onPressed: () {
                              Navigator.pop(context);
                            },
                            style: ElevatedButton.styleFrom(
                              backgroundColor: colors.primary,
                              foregroundColor: Colors.white,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(16),
                              ),
                              padding: const EdgeInsets.symmetric(vertical: 14),
                            ),
                            child: const Text(
                              'Save & Continue',
                              style: TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            );
          },
        );
      },
    );
  }

  Future<void> _showTermsAcceptanceDialog() async {
    final colors = Theme.of(context).extension<AppThemeColors>()!;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    await showDialog(
      context: context,
      barrierDismissible: false,
      builder: (BuildContext context) {
        return PopScope(
          canPop: false, // Prevent dismissing via back button on Android
          child: Dialog(
            backgroundColor: colors.surfaceContainerLowest,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(24),
            ),
            child: SingleChildScrollView(
              child: Padding(
                padding: const EdgeInsets.all(16.0),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    // App Icon Container with sleek shadow
                    Container(
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(20),
                        boxShadow: [
                          BoxShadow(
                            color: colors.primary.withValues(alpha: 0.15),
                            blurRadius: 20,
                            offset: const Offset(0, 8),
                          ),
                        ],
                      ),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(20),
                        child: Image.asset(
                          'assets/icons/icon.png',
                          width: 64,
                          height: 64,
                          fit: BoxFit.cover,
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    // Title
                    const Text(
                      'Welcome to FlexiTrack',
                      style: TextStyle(
                        fontSize: 22,
                        fontWeight: FontWeight.bold,
                        letterSpacing: -0.5,
                      ),
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'INTELLIGENT PERFORMANCE ENGINE',
                      style: TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.w900,
                        color: colors.primary,
                        letterSpacing: 1.0,
                      ),
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 12),
                    // Description
                    Text(
                      'Before we begin setting up your trackers and AI analytics, please read and agree to our Terms of Service & Privacy Policy.',
                      style: TextStyle(
                        fontSize: 13,
                        height: 1.5,
                        color: isDark ? Colors.grey[400] : Colors.grey[600],
                      ),
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 12),
                    // Sleek URL Link Widget
                    Material(
                      color: Colors.transparent,
                      child: InkWell(
                        borderRadius: BorderRadius.circular(12),
                        onTap: () async {
                          final url = Uri.parse('https://kianrasti.github.io/FlexiTrackTerms_Privacy/');
                          if (!await launchUrl(url, mode: LaunchMode.externalApplication)) {
                            if (context.mounted) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(content: Text('Could not open Terms & Privacy website.')),
                              );
                            }
                          }
                        },
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.description_outlined,
                                size: 18,
                                color: colors.primary,
                              ),
                              const SizedBox(width: 6),
                              Flexible(
                                child: Text(
                                  'Read Terms & Privacy Policy',
                                  style: TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.bold,
                                    color: colors.primary,
                                    decoration: TextDecoration.underline,
                                  ),
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                              const SizedBox(width: 4),
                              Icon(
                                Icons.open_in_new,
                                size: 14,
                                color: colors.primary,
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),
                    // Sleek Acceptance Buttons
                    Row(
                      children: [
                        // Decline Button
                        Expanded(
                          child: OutlinedButton(
                            onPressed: () {
                              SystemChannels.platform.invokeMethod('SystemNavigator.pop');
                            },
                            style: OutlinedButton.styleFrom(
                              side: BorderSide(color: isDark ? Colors.grey[800]! : Colors.grey[300]!),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(16),
                              ),
                              padding: const EdgeInsets.symmetric(vertical: 12),
                            ),
                            child: Text(
                              'Decline',
                              style: TextStyle(
                                color: isDark ? Colors.grey[400] : Colors.grey[700],
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 12),
                        // Accept Button
                        Expanded(
                          child: Container(
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(16),
                              boxShadow: [
                                BoxShadow(
                                  color: colors.primary.withValues(alpha: 0.3),
                                  blurRadius: 12,
                                  offset: const Offset(0, 4),
                                ),
                              ],
                            ),
                            child: ElevatedButton(
                              onPressed: () async {
                                 final prefs = await SharedPreferences.getInstance();
                                 await prefs.setBool('legal_accepted', true);
                                 if (context.mounted) {
                                   Navigator.pop(context);
                                 }
                               },
                              style: ElevatedButton.styleFrom(
                                backgroundColor: colors.primary,
                                foregroundColor: Colors.white,
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(16),
                                ),
                                padding: const EdgeInsets.symmetric(vertical: 12),
                                elevation: 0,
                              ),
                              child: const Text(
                                'I Agree',
                                style: TextStyle(
                                  fontWeight: FontWeight.bold,
                                  fontSize: 15,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    // If not manually checked or explicitly true, let it stay null/false
    final colors = Theme.of(context).extension<AppThemeColors>()!;
    
    return Scaffold(
      extendBody: true, // required for floating nav bar overlap
      body: _screens[_selectedIndex],
      floatingActionButton: Showcase(
        key: _two,
        title: 'Felix',
        description: 'Chat with Felix to build trackers, log activities across multiple habits at once, analyze streaks, or attach photos for smart logging.',
        child: FloatingActionButton(
          tooltip: 'Felix',
          onPressed: () {
            HapticFeedback.lightImpact();
            Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const AgentCopilotScreen()),
            );
          },
          backgroundColor: Colors.transparent,
          foregroundColor: Colors.white,
          elevation: 6,
          shape: const CircleBorder(),
          child: FelixAmbientPulse(
            glowColor: colors.primary,
            maxScale: 1.05,
            child: Container(
              width: 56,
              height: 56,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: LinearGradient(
                  colors: [colors.primary, colors.secondary],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
                boxShadow: [
                  BoxShadow(
                    color: colors.primary.withValues(alpha: 0.35),
                    blurRadius: 8,
                    offset: const Offset(0, 3),
                  ),
                ],
              ),
              child: const Icon(Icons.auto_awesome, size: 26, color: Colors.white),
            ),
          ),
        ),
      ),
      floatingActionButtonLocation: FloatingActionButtonLocation.centerDocked,
      bottomNavigationBar: BottomAppBar(
        color: colors.surfaceContainerLowest,
        shape: const CircularNotchedRectangle(),
        notchMargin: 8.0,
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceAround,
          children: <Widget>[
            _buildNavItem(Icons.list_alt, 'Trackers', 0, colors),
            Showcase(
              key: _three,
              title: 'FlexiTrack Profile',
              description:
                  'Monitor your daily log streaks, customize avatars, modify display usernames, and register a sync account.',
              child: _buildNavItem(Icons.person, 'Profile', 1, colors),
            ),
            const SizedBox(width: 48), // Space for FAB
            Showcase(
              key: _four,
              title: 'AI Insights & Trends',
              description: 'Select logged parameters to render multi-variable correlation charts and trigger AI-generated deep reports.',
              child: _buildNavItem(Icons.analytics, 'Analysis', 2, colors),
            ),
            Showcase(
              key: _five,
              title: 'Settings & Billing',
              description: 'Configure reminders, toggle preferences, wipe data local-storage, and manage Pro subscriptions.',
              child: _buildNavItem(Icons.settings, 'Settings', 3, colors),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildNavItem(IconData icon, String label, int index, AppThemeColors colors) {
    final isSelected = _selectedIndex == index;
    final color = isSelected ? colors.primary : colors.onSurfaceVariant;

    return InkWell(
      onTap: () => _onItemTapped(index),
      borderRadius: BorderRadius.circular(12),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 4.0),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, color: color),
            const SizedBox(height: 2),
            Flexible(
              child: Text(
                label,
                style: TextStyle(
                  color: color,
                  fontSize: 10,
                  fontWeight: isSelected ? FontWeight.w600 : FontWeight.normal,
                ),
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
