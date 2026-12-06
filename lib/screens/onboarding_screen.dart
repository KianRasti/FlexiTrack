import 'package:flutter/material.dart';
import '../utils/theme.dart';
import 'create_tracker_screen.dart';
import 'analysis_screen.dart';
import 'agent_copilot_screen.dart';

class OnboardingScreen extends StatefulWidget {
  final Function(int)? onNavigateToTab;
  final bool isDemoTour;

  const OnboardingScreen({
    super.key,
    this.onNavigateToTab,
    this.isDemoTour = false,
  });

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

    return Scaffold(
      backgroundColor: colors.background,
      body: SafeArea(
        child: Column(
          children: [
            // Top Header Bar
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20.0, vertical: 12.0),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(6),
                        decoration: BoxDecoration(
                          color: colors.primary.withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Icon(Icons.track_changes_rounded, color: colors.primary, size: 22),
                      ),
                      const SizedBox(width: 10),
                      Text(
                        'FlexiTrack Demo Tour',
                        style: TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.w900,
                          color: colors.onSurface,
                          letterSpacing: -0.5,
                        ),
                      ),
                    ],
                  ),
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

            // Main Page Flow
            Expanded(
              child: PageView(
                controller: _pageController,
                onPageChanged: (int page) {
                  setState(() {
                    _currentPage = page;
                  });
                },
                children: [
                  // Page 1: Welcome & Greeting
                  _buildPage(
                    icon: Icons.waving_hand_rounded,
                    iconColor: colors.primary,
                    title: 'Welcome to FlexiTrack! 👋',
                    description: 'Your ultimate AI-powered personal data tracking companion. Build custom trackers for any habit, metric, or goal.',
                    child: Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: colors.surfaceContainerLow,
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: colors.primary.withValues(alpha: 0.2)),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.auto_awesome, color: Colors.amber[700], size: 18),
                          const SizedBox(width: 10),
                          const Text(
                            'Interactive Guided App Tour',
                            style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold),
                          ),
                        ],
                      ),
                    ),
                  ),

                  // Page 2: Meet Felix 🤖
                  _buildPage(
                    icon: Icons.auto_awesome_rounded,
                    iconColor: Colors.deepPurpleAccent,
                    title: 'Meet Felix 🤖',
                    description: 'Your autonomous AI companion. Build systems, log multiple trackers at once, and attach photo logs:',
                    child: Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: colors.surfaceContainerLow,
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: Colors.deepPurpleAccent.withValues(alpha: 0.3)),
                      ),
                      child: Column(
                        children: [
                          _buildFeatureRow(Icons.architecture_rounded, Colors.deepPurpleAccent, 'Habit Architect', 'Designs custom fields, reminders & goals from simple text'),
                          const SizedBox(height: 8),
                          _buildFeatureRow(Icons.checklist_rtl_rounded, Colors.teal, 'Multi-Tracker Logging', 'Log running, water & reading in a single quick sentence'),
                          const SizedBox(height: 8),
                          _buildFeatureRow(Icons.photo_camera_rounded, Colors.amber, 'Multimodal Photos (Pro)', 'Snap meals, gym whiteboards & smartwatch summaries'),
                          const SizedBox(height: 12),
                          ElevatedButton.icon(
                            onPressed: () async {
                              await Navigator.push(
                                context,
                                MaterialPageRoute(
                                  builder: (_) => const AgentCopilotScreen(),
                                ),
                              );
                              if (mounted) {
                                _pageController.nextPage(
                                  duration: const Duration(milliseconds: 300),
                                  curve: Curves.easeInOut,
                                );
                              }
                            },
                            icon: const Icon(Icons.auto_awesome, size: 18),
                            label: const Text('⚡ Say Hi to Felix', style: TextStyle(fontWeight: FontWeight.bold)),
                            style: ElevatedButton.styleFrom(
                              backgroundColor: Colors.deepPurpleAccent,
                              foregroundColor: Colors.white,
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),

                  // Page 3: Interactive Tracker Creation Demo
                  _buildPage(
                    icon: Icons.build_circle_rounded,
                    iconColor: Colors.purple,
                    title: 'Interactive Tracker Builder',
                    description: 'Build custom trackers with sliders, checkboxes, ratings, or durations. Experience the seamless creation process right now!',
                    child: Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: colors.surfaceContainerLow,
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: Colors.purple.withValues(alpha: 0.3)),
                      ),
                      child: Column(
                        children: [
                          Row(
                            children: [
                              const Icon(Icons.auto_awesome, color: Colors.amber, size: 18),
                              const SizedBox(width: 8),
                              const Expanded(
                                child: Text(
                                  'Step-by-Step Tracker Creation Tour',
                                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 12),
                          ElevatedButton.icon(
                            onPressed: () async {
                              final result = await Navigator.push(
                                context,
                                MaterialPageRoute(
                                  builder: (_) => const CreateTrackerScreen(isDemoMode: true),
                                ),
                              );
                              if (result == true && mounted) {
                                _pageController.nextPage(
                                  duration: const Duration(milliseconds: 300),
                                  curve: Curves.easeInOut,
                                );
                              }
                            },
                            icon: const Icon(Icons.rocket_launch_rounded, size: 18),
                            label: const Text('⚡ Try Interactive Tracker Builder', style: TextStyle(fontWeight: FontWeight.bold)),
                            style: ElevatedButton.styleFrom(
                              backgroundColor: colors.primary,
                              foregroundColor: Colors.white,
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),

                  // Page 4: Useful Log Tracking & Goal Setup Explanation
                  _buildPage(
                    icon: Icons.edit_calendar_rounded,
                    iconColor: Colors.blue,
                    title: 'Log Tracking & Goal Milestones',
                    description: 'Learn how daily logging fuels your progress and unlocks milestone rewards:',
                    child: Column(
                      children: [
                        _buildFeatureRow(Icons.push_pin_rounded, Colors.amber, 'Pinned Priority Trackers', 'Pin your most active trackers to keep them right at the top of your home screen for quick access!'),
                        const SizedBox(height: 10),
                        _buildFeatureRow(Icons.emoji_events_rounded, Colors.amber, 'Target Goal Milestones', 'Set custom target goals (e.g. 7 entries or 50km distance) to unlock Golden Trophies 🏆 on your dashboard!'),
                        const SizedBox(height: 10),
                        _buildFeatureRow(Icons.local_fire_department_rounded, Colors.orange, 'Streak Multipliers', 'Maintain daily logs to grow your logging streak and level up on the Trophy Road.'),
                      ],
                    ),
                  ),

                  // Page 5: Interactive AI Insights Demo
                  _buildPage(
                    icon: Icons.psychology_rounded,
                    iconColor: Colors.purpleAccent,
                    title: 'AI Correlation Analytics',
                    description: 'Discover how different habits impact your performance over time. Explore how multi-metric correlation works:',
                    child: Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: colors.surfaceContainerLow,
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: Colors.purple.withValues(alpha: 0.3)),
                      ),
                      child: Column(
                        children: [
                          Row(
                            children: [
                              const Icon(Icons.psychology_rounded, color: Colors.purpleAccent, size: 18),
                              const SizedBox(width: 8),
                              const Expanded(
                                child: Text(
                                  'Intelligent Habit Correlation Tour',
                                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 12),
                          ElevatedButton.icon(
                            onPressed: () async {
                              final result = await Navigator.push(
                                context,
                                MaterialPageRoute(
                                  builder: (_) => const AnalysisScreen(isDemoMode: true),
                                ),
                              );
                              if (result == true && mounted) {
                                _pageController.nextPage(
                                  duration: const Duration(milliseconds: 300),
                                  curve: Curves.easeInOut,
                                );
                              }
                            },
                            icon: const Icon(Icons.analytics_rounded, size: 18),
                            label: const Text('⚡ Explore AI Correlation Insights', style: TextStyle(fontWeight: FontWeight.bold)),
                            style: ElevatedButton.styleFrom(
                              backgroundColor: Colors.purple[700],
                              foregroundColor: Colors.white,
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),

                  // Page 6: Quests & Avatar Studio
                  _buildPage(
                    icon: Icons.face_rounded,
                    iconColor: colors.primary,
                    title: 'Quests & Avatar Studio',
                    description: 'Maintain your logging streak to progress along the Blossom Garden / Galaxy Quest Trophy Road and customize your avatar look!',
                    child: Column(
                      children: [
                        _buildFeatureRow(Icons.emoji_events_rounded, Colors.amber, 'Trophy Road Milestones', 'Unlock prestige trophies every 7 days'),
                        const SizedBox(height: 8),
                        _buildFeatureRow(Icons.face_rounded, colors.primary, 'Vector Avatar Cosmetics', 'Equip unique hairstyles, outfits & styles anytime'),
                      ],
                    ),
                  ),

                  // Page 7: Completion & Start Tracking
                  _buildPage(
                    icon: Icons.rocket_launch_rounded,
                    iconColor: Colors.teal,
                    title: 'Ready to Start Tracking!',
                    description: 'You are all set to build your custom trackers and achieve your goals. Tap below to launch your dashboard!',
                    ctaLabel: 'Go to Dashboard',
                    onCtaPressed: _finishOnboarding,
                  ),
                ],
              ),
            ),

            // Page Indicator Dots & Next Button
            Padding(
              padding: const EdgeInsets.all(24.0),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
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
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          _currentPage == _totalPages - 1 ? 'Start FlexiTrack' : 'Next',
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
              Container(
                padding: const EdgeInsets.all(22),
                decoration: BoxDecoration(
                  color: iconColor.withValues(alpha: 0.12),
                  shape: BoxShape.circle,
                ),
                child: Icon(icon, color: iconColor, size: 56),
              ),
              const SizedBox(height: 24),
              Text(
                title,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.w800,
                  color: colors.onSurface,
                  letterSpacing: -0.5,
                ),
              ),
              const SizedBox(height: 12),
              Text(
                description,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 14,
                  height: 1.45,
                  color: colors.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 20),
              if (child != null) ...[
                child,
                const SizedBox(height: 16),
              ],
              if (ctaLabel != null && onCtaPressed != null)
                ElevatedButton.icon(
                  onPressed: onCtaPressed,
                  icon: const Icon(Icons.rocket_launch_rounded, size: 18),
                  label: Text(ctaLabel, style: const TextStyle(fontWeight: FontWeight.bold)),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: colors.primary,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 14),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildFeatureRow(IconData icon, Color color, String label, String desc) {
    final colors = Theme.of(context).extension<AppThemeColors>()!;
    return Row(
      children: [
        Icon(icon, color: color, size: 22),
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
