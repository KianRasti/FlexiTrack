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

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  
  // Initialize AdMob
  await MobileAds.instance.initialize();
  await Supabase.initialize(
    url: Env.supabaseUrl,
    anonKey: Env.supabaseAnonKey,
  );

  await TelemetryService().init();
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
    return MaterialApp(
      title: 'FlexiTrack',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.lightTheme,
      darkTheme: AppTheme.darkTheme,
      themeMode: ThemeMode.system,
      home: ShowCaseWidget(builder: (context) => const MainLayout()),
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
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Scaffold(
      body: _screens[_selectedIndex],
      floatingActionButton: Showcase(
        key: _one,
        description:
            'Create your first Omni-Tracker. Describe anything to the AI.',
        child: FloatingActionButton(
          onPressed: () {
            Navigator.push(
              context,
              MaterialPageRoute(
                builder: (context) => const CreateTrackerScreen(),
              ),
            );
          },
          backgroundColor: AppTheme.primary,
          foregroundColor: Colors.white,
          shape: const CircleBorder(),
          elevation: 8,
          child: const Icon(Icons.add, size: 28),
        ),
      ),
      floatingActionButtonLocation: FloatingActionButtonLocation.centerDocked,
      bottomNavigationBar: BottomAppBar(
        color: isDark ? AppTheme.surfaceDark : AppTheme.surfaceLight,
        shape: const CircularNotchedRectangle(),
        notchMargin: 8.0,
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceAround,
          children: <Widget>[
            _buildNavItem(Icons.list_alt, 'Trackers', 0),
            Showcase(
              key: _two,
              description:
                  'This is your KITECH hub. Monitor your streaks and settings here.',
              child: _buildNavItem(Icons.person, 'Profile', 1),
            ),
            const SizedBox(width: 48), // Space for FAB
            _buildNavItem(Icons.analytics, 'Analysis', 2),
            _buildNavItem(Icons.settings, 'Settings', 3),
          ],
        ),
      ),
    );
  }

  Widget _buildNavItem(IconData icon, String label, int index) {
    final isSelected = _selectedIndex == index;
    final color = isSelected
        ? AppTheme.primary
        : (Theme.of(context).brightness == Brightness.dark
              ? AppTheme.textMutedDark
              : AppTheme.textMutedLight);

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