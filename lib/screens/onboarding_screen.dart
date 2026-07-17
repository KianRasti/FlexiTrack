import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../providers/app_state.dart';
import '../utils/theme.dart';
import 'login_screen.dart';
import 'schema_editor_screen.dart';
import 'create_tracker_screen.dart';

class OnboardingScreen extends StatefulWidget {
  final Function(int)? onNavigateToTab;
  const OnboardingScreen({Key? key, this.onNavigateToTab}) : super(key: key);

  @override
  State<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends State<OnboardingScreen> {
  final PageController _pageController = PageController();
  int _currentPage = 0;
  final int _totalPages = 7;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).extension<AppThemeColors>()!;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Scaffold(
      backgroundColor: colors.background,
      body: SafeArea(
        child: Column(
          children: [
            // Top Bar
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 8.0),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  // Logo/Title
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(6),
                        decoration: BoxDecoration(
                          color: colors.primary.withValues(alpha: 0.1),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Icon(Icons.track_changes_rounded, color: colors.primary, size: 20),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        'FlexiTrack',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w900,
                          color: colors.onSurface,
                          letterSpacing: -0.5,
                        ),
                      ),
                    ],
                  ),
                  // Skip Button
                  if (_currentPage < _totalPages - 1)
                    TextButton(
                      onPressed: _finishOnboarding,
                      child: Text(
                        'Skip',
                        style: TextStyle(color: colors.onSurfaceVariant, fontWeight: FontWeight.w600),
                      ),
                    ),
                ],
              ),
            ),

            // Onboarding Pages
            Expanded(
              child: PageView(
                controller: _pageController,
                onPageChanged: (int page) {
                  setState(() {
                    _currentPage = page;
                  });
                },
                children: [
                  _buildPage(
                    icon: Icons.track_changes_rounded,
                    iconColor: colors.primary,
                    title: 'Welcome to FlexiTrack',
                    description: 'Track any habit, metric, or goal. The ultimate self-tracking companion powered by customizable fields.',
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
                      decoration: BoxDecoration(
                        color: colors.surfaceContainerLow,
                        borderRadius: BorderRadius.circular(16),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.auto_awesome, color: Colors.amber[700], size: 16),
                          const SizedBox(width: 8),
                          const Text('Personalized & Intelligent', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
                        ],
                      ),
                    ),
                  ),
                  _buildPage(
                    icon: Icons.auto_awesome,
                    iconColor: Colors.purple,
                    title: 'AI Tracker Generation',
                    description: 'Just describe your goal in natural language (e.g. "Track my coffee intake and sleep quality") and let our AI engine create a tailored tracker schema in seconds.',
                    ctaLabel: 'Try AI Schema Builder',
                    onCtaPressed: () {
                      Navigator.pop(context);
                      Navigator.push(
                        context,
                        MaterialPageRoute(builder: (_) => const CreateTrackerScreen()),
                      );
                    },
                  ),
                  _buildPage(
                    icon: Icons.star_rounded,
                    iconColor: Colors.amber,
                    title: 'Focus vs Flex Trackers',
                    description: 'Star trackers to make them Focus items with mandated logging schedules to earn major Jackpot bonuses. Leave them unstarred as Flex items to log voluntarily for standard rewards.',
                    child: Column(
                      children: [
                        _buildComparisonRow(Icons.star_rounded, Colors.amber, 'Focus Trackers', 'Mandated frequency, daily & weekly jackpots'),
                        const SizedBox(height: 8),
                        _buildComparisonRow(Icons.star_outline_rounded, colors.onSurfaceVariant, 'Flex Trackers', 'Voluntary logging, +1 coin per log'),
                      ],
                    ),
                  ),
                  _buildPage(
                    icon: Icons.monetization_on_rounded,
                    iconColor: Colors.amber,
                    title: 'Coin & Avatar Shop',
                    description: 'Earn coins for completing logs and maintaining streaks. Spend them in the shop to unlock premium styles, background customization, and custom profile badges.',
                    ctaLabel: 'Visit Profile & Shop',
                    onCtaPressed: () {
                      Navigator.pop(context);
                      if (widget.onNavigateToTab != null) {
                        widget.onNavigateToTab!(1);
                      }
                    },
                  ),
                  _buildPage(
                    icon: Icons.analytics_rounded,
                    iconColor: Colors.blue,
                    title: 'AI Analytics & Correlations',
                    description: 'Combine multiple parameters in correlation charts. Discover how your habits impact your productivity, sleep, or mood over time with automatic AI monthly summaries.',
                    ctaLabel: 'View Analytics',
                    onCtaPressed: () {
                      Navigator.pop(context);
                      if (widget.onNavigateToTab != null) {
                        widget.onNavigateToTab!(2);
                      }
                    },
                  ),
                  _buildPage(
                    icon: Icons.notifications_active_rounded,
                    iconColor: Colors.green,
                    title: 'Unified Smart Alerts',
                    description: 'Configure reminder alerts. Customize the reminder time and message, or let AI generate a motivational push notification tailored to your tracker.',
                    ctaLabel: 'Configure Settings',
                    onCtaPressed: () {
                      Navigator.pop(context);
                      if (widget.onNavigateToTab != null) {
                        widget.onNavigateToTab!(3);
                      }
                    },
                  ),
                  _buildPage(
                    icon: Icons.cloud_done_rounded,
                    iconColor: Colors.teal,
                    title: 'Secure Cloud Sync',
                    description: 'Back up your logs to the cloud. Access your personal analytics and custom avatar variants seamlessly across all your devices.',
                    ctaLabel: 'Create Backup Account',
                    onCtaPressed: () {
                      Navigator.pop(context);
                      Navigator.push(
                        context,
                        MaterialPageRoute(builder: (_) => const LoginScreen()),
                      );
                    },
                  ),
                ],
              ),
            ),

            // Bottom Navigation Indicators & Buttons
            Padding(
              padding: const EdgeInsets.all(24.0),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  // Indicators
                  Row(
                    children: List.generate(
                      _totalPages,
                      (index) => AnimatedContainer(
                        duration: const Duration(milliseconds: 200),
                        margin: const EdgeInsets.only(right: 6.0),
                        height: 8.0,
                        width: _currentPage == index ? 24.0 : 8.0,
                        decoration: BoxDecoration(
                          color: _currentPage == index ? colors.primary : colors.onSurfaceVariant.withValues(alpha: 0.3),
                          borderRadius: BorderRadius.circular(4.0),
                        ),
                      ),
                    ),
                  ),
                  // Next/Get Started Button
                  ElevatedButton(
                    onPressed: () {
                      if (_currentPage < _totalPages - 1) {
                        _pageController.nextPage(
                          duration: const Duration(milliseconds: 300),
                          curve: Curves.easeInOut,
                        );
                      } else {
                        _finishOnboarding();
                      }
                    },
                    style: ElevatedButton.styleFrom(
                      backgroundColor: colors.primary,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 14),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(16),
                      ),
                      elevation: 2,
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          _currentPage == _totalPages - 1 ? 'Get Started' : 'Next',
                          style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
                        ),
                        const SizedBox(width: 6),
                        const Icon(Icons.arrow_forward_rounded, size: 16),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildPage({
    required IconData icon,
    required Color iconColor,
    required String title,
    required String description,
    String? ctaLabel,
    VoidCallback? onCtaPressed,
    Widget? child,
  }) {
    final colors = Theme.of(context).extension<AppThemeColors>()!;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 24.0, vertical: 8.0),
      child: Center(
        child: SingleChildScrollView(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              // Icon Badge
              Container(
                padding: const EdgeInsets.all(24),
                decoration: BoxDecoration(
                  color: iconColor.withValues(alpha: 0.1),
                  shape: BoxShape.circle,
                ),
                child: Icon(icon, color: iconColor, size: 64),
              ),
              const SizedBox(height: 32),
              // Title
              Text(
                title,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 24,
                  fontWeight: FontWeight.w800,
                  color: colors.onSurface,
                  letterSpacing: -0.5,
                ),
              ),
              const SizedBox(height: 16),
              // Description
              Text(
                description,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 14,
                  height: 1.5,
                  color: colors.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 24),
              // Custom slots
              if (child != null) ...[
                child,
                const SizedBox(height: 24),
              ],
              // CTA Button if applicable
              if (ctaLabel != null && onCtaPressed != null)
                OutlinedButton.icon(
                  onPressed: onCtaPressed,
                  icon: const Icon(Icons.open_in_new, size: 16),
                  label: Text(ctaLabel),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: colors.primary,
                    side: BorderSide(color: colors.primary, width: 1.5),
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildComparisonRow(IconData icon, Color color, String label, String desc) {
    final colors = Theme.of(context).extension<AppThemeColors>()!;
    return Row(
      children: [
        Icon(icon, color: color, size: 20),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(label, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
              Text(desc, style: TextStyle(color: colors.onSurfaceVariant, fontSize: 11.5)),
            ],
          ),
        ),
      ],
    );
  }

  void _finishOnboarding() {
    Navigator.pop(context);
  }

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }
}
