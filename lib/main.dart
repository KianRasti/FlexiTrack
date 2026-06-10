import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:supabase_flutter/supabase_flutter.dart'; // 1. Added Supabase Import
import 'package:google_mobile_ads/google_mobile_ads.dart' hide AppState;
import 'env/env.dart';
import 'providers/app_state.dart';
import 'utils/theme.dart';
import 'package:showcaseview/showcaseview.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'screens/home_screen.dart';
import 'screens/profile_screen.dart';
import 'screens/create_tracker_screen.dart';
import 'screens/analysis_screen.dart';
import 'screens/settings_screen.dart';
import 'services/telemetry_service.dart';
import 'services/notification_service.dart';
import 'services/database_service.dart';
import 'screens/privacy_policy_screen.dart';
import 'services/ad_service.dart';
import 'package:workmanager/workmanager.dart';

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
    anonKey: Env.supabaseAnonKey,
  );

  await NotificationService().init();

  runApp(
    ChangeNotifierProvider(
      create: (context) => AppState(),
      child: const PromptTrackApp(),
    ),
  );
}

class PromptTrackApp extends StatelessWidget {
  const PromptTrackApp({Key? key}) : super(key: key);

  @override
  Widget build(BuildContext context) {
    return Consumer<AppState>(
      builder: (context, appState, child) {
        ThemeMode themeMode = ThemeMode.system;
        if (appState.activeTheme == 'light') themeMode = ThemeMode.light;
        if (appState.activeTheme == 'dark') themeMode = ThemeMode.dark;

        return MaterialApp(
          title: 'FlexiTrack',
          debugShowCheckedModeBanner: false,
          theme: AppTheme.lightTheme,
          darkTheme: AppTheme.darkTheme,
          themeMode: themeMode,
          home: ShowCaseWidget(builder: (context) => const MainLayout()),
        );
      },
    );
  }
}

class MainLayout extends StatefulWidget {
  const MainLayout({Key? key}) : super(key: key);

  @override
  State<MainLayout> createState() => _MainLayoutState();
}

class _MainLayoutState extends State<MainLayout> {
  int _selectedIndex = 0;
  final GlobalKey _one = GlobalKey();
  final GlobalKey _two = GlobalKey();

  final List<Widget> _screens = [
    const HomeScreen(),
    const ProfileScreen(),
    const AnalysisScreen(),
    const SettingsScreen(),
  ];

  void _onItemTapped(int index) {
    setState(() {
      _selectedIndex = index;
    });
  }

  @override
  void initState() {
    super.initState();
    AdService.instance.loadRewardedAd();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final state = context.read<AppState>();
      TelemetryService().triggerDailyPulse(state);
      _checkFirstLaunch();
    });
  }

  Future<void> _checkFirstLaunch() async {
    final accepted = await DatabaseService.instance.getMetadata(
      'legal_accepted',
    );
    if (accepted != 'true' && mounted) {
      await Navigator.of(context).push(
        MaterialPageRoute(
          builder: (ctx) => const PrivacyPolicyScreen(),
          fullscreenDialog: true,
        ),
      );
    }

    final prefs = await SharedPreferences.getInstance();
    final isFirstLaunch = prefs.getBool('is_first_launch') ?? true;

    if (isFirstLaunch && mounted) {
      ShowCaseWidget.of(context).startShowCase([_one, _two]);
      await prefs.setBool('is_first_launch', false);
    }
  }

  @override
  Widget build(BuildContext context) {
    // If not manually checked or explicitly true, let it stay null/false
    final colors = Theme.of(context).extension<AppThemeColors>()!;
    
    return Scaffold(
      extendBody: true, // required for floating nav bar overlap
      body: _screens[_selectedIndex],
      floatingActionButton: Showcase(
        key: _one,
        description: 'Create a new tracker or start an activity',
        child: FloatingActionButton(
          onPressed: () {
            Navigator.push(
              context,
              MaterialPageRoute(
                builder: (context) => const CreateTrackerScreen(),
              ),
            );
          },
          backgroundColor: colors.primary,
          foregroundColor: colors.onPrimary,
          shape: const CircleBorder(),
          elevation: 8,
          child: const Icon(Icons.add, size: 28),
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
              key: _two,
              description:
                  'This is your KITECH hub. Monitor your streaks and settings here.',
              child: _buildNavItem(Icons.person, 'Profile', 1, colors),
            ),
            const SizedBox(width: 48), // Space for FAB
            _buildNavItem(Icons.analytics, 'Analysis', 2, colors),
            _buildNavItem(Icons.settings, 'Settings', 3, colors),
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
