import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../utils/theme.dart';
import '../screens/onboarding_screen.dart';
import '../screens/agent_copilot_screen.dart';

class HomeGesturesGuideOverlay extends StatefulWidget {
  final VoidCallback onDismiss;

  const HomeGesturesGuideOverlay({
    super.key,
    required this.onDismiss,
  });

  static const String prefKey = 'has_seen_home_gestures_guide';

  static Future<bool> shouldShow() async {
    final prefs = await SharedPreferences.getInstance();
    return !(prefs.getBool(prefKey) ?? false);
  }

  static Future<void> markSeen() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(prefKey, true);
  }

  static Future<void> resetSeen() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(prefKey);
  }

  @override
  State<HomeGesturesGuideOverlay> createState() => _HomeGesturesGuideOverlayState();
}

class _HomeGesturesGuideOverlayState extends State<HomeGesturesGuideOverlay>
    with SingleTickerProviderStateMixin {
  late AnimationController _animController;
  late Animation<double> _fadeAnimation;
  late Animation<Offset> _slideAnimation;

  int _selectedTab = 0; // 0: Card Gestures, 1: Goals & Trophies, 2: Analytics

  @override
  void initState() {
    super.initState();
    _animController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 400),
    );
    _fadeAnimation = CurvedAnimation(parent: _animController, curve: Curves.easeOut);
    _slideAnimation = Tween<Offset>(
      begin: const Offset(0, 0.1),
      end: Offset.zero,
    ).animate(CurvedAnimation(parent: _animController, curve: Curves.easeOutCubic));

    _animController.forward();
  }

  @override
  void dispose() {
    _animController.dispose();
    super.dispose();
  }

  void _handleDismiss() async {
    await HomeGesturesGuideOverlay.markSeen();
    await _animController.reverse();
    widget.onDismiss();
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).extension<AppThemeColors>()!;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return FadeTransition(
      opacity: _fadeAnimation,
      child: Material(
        color: Colors.black.withValues(alpha: 0.75),
        child: SafeArea(
          child: SlideTransition(
            position: _slideAnimation,
            child: Center(
              child: Container(
                margin: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
                constraints: const BoxConstraints(maxWidth: 480),
                decoration: BoxDecoration(
                  color: isDark ? const Color(0xFF1E1E2C) : Colors.white,
                  borderRadius: BorderRadius.circular(28),
                  border: Border.all(
                    color: colors.primary.withValues(alpha: 0.3),
                    width: 1.5,
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: colors.primary.withValues(alpha: 0.25),
                      blurRadius: 28,
                      offset: const Offset(0, 8),
                    ),
                  ],
                ),
                child: SingleChildScrollView(
                  padding: const EdgeInsets.all(22),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      // Header with Icon & Close
                      Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.all(10),
                            decoration: BoxDecoration(
                              color: colors.primary.withValues(alpha: 0.15),
                              shape: BoxShape.circle,
                            ),
                            child: Icon(Icons.touch_app_rounded, color: colors.primary, size: 24),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Quick Guide & Shortcuts',
                                  style: TextStyle(
                                    fontSize: 18,
                                    fontWeight: FontWeight.w900,
                                    color: colors.onSurface,
                                    letterSpacing: -0.4,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  'Master tracker actions in seconds',
                                  style: TextStyle(
                                    fontSize: 12.5,
                                    color: colors.onSurfaceVariant,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          IconButton(
                            icon: const Icon(Icons.close_rounded),
                            onPressed: _handleDismiss,
                            color: colors.onSurfaceVariant,
                          ),
                        ],
                      ),
                      const SizedBox(height: 18),

                      // Interactive Segment Switcher
                      Container(
                        padding: const EdgeInsets.all(4),
                        decoration: BoxDecoration(
                          color: isDark ? Colors.grey[900] : Colors.grey[100],
                          borderRadius: BorderRadius.circular(16),
                        ),
                        child: Row(
                          children: [
                            _buildTabItem(0, 'Gestures', Icons.swipe_rounded, colors),
                            _buildTabItem(1, 'Goals & 🏆', Icons.emoji_events_rounded, colors),
                            _buildTabItem(2, 'Analytics', Icons.insights_rounded, colors),
                            _buildTabItem(3, 'Felix AI ⚡', Icons.auto_awesome, colors),
                          ],
                        ),
                      ),
                      const SizedBox(height: 18),

                      // Content per selected tab
                      if (_selectedTab == 0) ...[
                        _buildGestureItem(
                          directionLabel: 'SWIPE RIGHT',
                          directionIcon: Icons.arrow_forward_rounded,
                          accentColor: Colors.blue,
                          actions: [
                            _ActionPill(
                              icon: Icons.push_pin_rounded,
                              label: 'Pin / Unpin',
                              desc: 'Locks priority tracker at top of home screen',
                              color: Colors.blue,
                            ),
                            const SizedBox(height: 8),
                            _ActionPill(
                              icon: Icons.copy_rounded,
                              label: 'Copy Tracker',
                              desc: 'Clone schema & customized data fields instantly',
                              color: Colors.amber,
                            ),
                          ],
                        ),
                        const SizedBox(height: 14),
                        _buildGestureItem(
                          directionLabel: 'SWIPE LEFT',
                          directionIcon: Icons.arrow_back_rounded,
                          accentColor: Colors.purple,
                          actions: [
                            _ActionPill(
                              icon: Icons.edit_rounded,
                              label: 'Edit Schema',
                              desc: 'Add, remove, reorder or tweak data field types',
                              color: Colors.purple,
                            ),
                            const SizedBox(height: 8),
                            _ActionPill(
                              icon: Icons.delete_outline_rounded,
                              label: 'Delete Tracker',
                              desc: 'Safely removes tracker and archived entries',
                              color: Colors.redAccent,
                            ),
                          ],
                        ),
                        const SizedBox(height: 14),
                        _buildGestureItem(
                          directionLabel: 'TAP CARD',
                          directionIcon: Icons.touch_app_rounded,
                          accentColor: Colors.teal,
                          actions: [
                            _ActionPill(
                              icon: Icons.add_circle_outline_rounded,
                              label: 'Open & Log Data',
                              desc: 'Add new entries, view charts, and configure goals',
                              color: Colors.teal,
                            ),
                          ],
                        ),
                      ] else if (_selectedTab == 1) ...[
                        _buildFeatureCard(
                          icon: Icons.emoji_events_rounded,
                          color: Colors.amber,
                          title: 'Dynamic Goals & Milestone Trophies 🏆',
                          desc: 'Tap the trophy icon on any tracker to set targets. Goals spanning 7+ days unlock Bronze, Silver & Gold Trophy milestones!',
                        ),
                        const SizedBox(height: 12),
                        _buildFeatureCard(
                          icon: Icons.local_fire_department_rounded,
                          color: Colors.orange,
                          title: 'Weekly Consistency Streaks',
                          desc: 'Logging every day builds real streak multipliers that award bonus trophies on your profile Trophy Road.',
                        ),
                        const SizedBox(height: 12),
                        _buildFeatureCard(
                          icon: Icons.architecture_rounded,
                          color: Colors.teal,
                          title: 'Tracker Architect (+1 🏆)',
                          desc: 'Creating any new custom tracker automatically earns you +1 Trophy on your dashboard.',
                        ),
                      ] else if (_selectedTab == 2) ...[
                        _buildFeatureCard(
                          icon: Icons.psychology_rounded,
                          color: Colors.purpleAccent,
                          title: 'Cross-Habit Correlation AI',
                          desc: 'Navigate to Analytics tab to discover how different habits affect one another (e.g. how sleep quality impacts focus & fitness).',
                        ),
                        const SizedBox(height: 12),
                        _buildFeatureCard(
                          icon: Icons.date_range_rounded,
                          color: Colors.blueAccent,
                          title: 'Flexible Time Period Filters',
                          desc: 'Switch between 7D, 30D, 90D, or All-time to evaluate short-term consistency and long-term health transformations.',
                        ),
                      ] else ...[
                        // Dedicated Felix AI Showcase Tab
                        Container(
                          padding: const EdgeInsets.all(14),
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              colors: isDark
                                  ? [
                                      const Color(0xFF2E1B4E),
                                      const Color(0xFF1B2347),
                                    ]
                                  : [
                                      Colors.purple.shade50,
                                      Colors.indigo.shade50,
                                    ],
                              begin: Alignment.topLeft,
                              end: Alignment.bottomRight,
                            ),
                            borderRadius: BorderRadius.circular(18),
                            border: Border.all(
                              color: colors.primary.withValues(alpha: 0.35),
                              width: 1.2,
                            ),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Container(
                                    padding: const EdgeInsets.all(8),
                                    decoration: BoxDecoration(
                                      color: colors.primary.withValues(alpha: 0.2),
                                      shape: BoxShape.circle,
                                    ),
                                    child: Icon(Icons.smart_toy_rounded, color: colors.primary, size: 22),
                                  ),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          'Meet Felix — AI Habit Co-Pilot',
                                          style: TextStyle(
                                            fontSize: 14.5,
                                            fontWeight: FontWeight.w900,
                                            color: colors.onSurface,
                                            letterSpacing: -0.2,
                                          ),
                                        ),
                                        Text(
                                          'Your intelligent personal habit architect',
                                          style: TextStyle(
                                            fontSize: 11.5,
                                            color: colors.onSurfaceVariant,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 12),
                              _buildFeatureCard(
                                icon: Icons.architecture_rounded,
                                color: Colors.purpleAccent,
                                title: 'Conversational Habit Architect',
                                desc: 'Tell Felix: "Create a marathon training and sleep tracker", and he builds the full schema, metrics & routines instantly.',
                              ),
                              const SizedBox(height: 10),
                              _buildFeatureCard(
                                icon: Icons.psychology_rounded,
                                color: Colors.tealAccent,
                                title: 'Cross-Habit Correlations',
                                desc: 'Felix uncovers hidden connections between your activities, sleep duration, mood, and daily momentum.',
                              ),
                              const SizedBox(height: 10),
                              _buildFeatureCard(
                                icon: Icons.bolt_rounded,
                                color: Colors.amber,
                                title: 'Autonomous Action Execution',
                                desc: 'Log entries, edit schemas, duplicate trackers, or generate deep coaching reviews conversationally.',
                              ),
                              const SizedBox(height: 10),
                              _buildFeatureCard(
                                icon: Icons.history_edu_rounded,
                                color: Colors.blueAccent,
                                title: 'Persistent Memory & Evolution',
                                desc: 'Felix remembers your personal milestones, target numbers, and constraints across sessions.',
                              ),
                              const SizedBox(height: 14),
                              ElevatedButton.icon(
                                onPressed: () {
                                  _handleDismiss();
                                  Navigator.push(
                                    context,
                                    MaterialPageRoute(builder: (_) => const AgentCopilotScreen()),
                                  );
                                },
                                icon: const Icon(Icons.forum_rounded, size: 16),
                                label: const Text('Open Felix AI Chat ⚡', style: TextStyle(fontWeight: FontWeight.bold)),
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: colors.primary,
                                  foregroundColor: Colors.white,
                                  minimumSize: const Size.fromHeight(42),
                                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],

                      const SizedBox(height: 22),

                      // CTA Buttons
                      ElevatedButton(
                        onPressed: _handleDismiss,
                        style: ElevatedButton.styleFrom(
                          backgroundColor: colors.primary,
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(vertical: 15),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(16),
                          ),
                          elevation: 2,
                        ),
                        child: const Text(
                          'Got it, Let\'s Track! 🚀',
                          style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15),
                        ),
                      ),
                      const SizedBox(height: 8),
                      TextButton.icon(
                        onPressed: () {
                          _handleDismiss();
                          Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (_) => const OnboardingScreen(isDemoTour: true),
                            ),
                          );
                        },
                        icon: const Icon(Icons.school_rounded, size: 16),
                        label: const Text(
                          'Explore Interactive Builder & AI Tour',
                          style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
                        ),
                        style: TextButton.styleFrom(
                          foregroundColor: colors.primary,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildTabItem(int index, String label, IconData icon, AppThemeColors colors) {
    final isSelected = _selectedTab == index;
    return Expanded(
      child: GestureDetector(
        onTap: () => setState(() => _selectedTab = index),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          padding: const EdgeInsets.symmetric(vertical: 10),
          decoration: BoxDecoration(
            color: isSelected ? colors.primary : Colors.transparent,
            borderRadius: BorderRadius.circular(12),
            boxShadow: isSelected
                ? [
                    BoxShadow(
                      color: colors.primary.withValues(alpha: 0.3),
                      blurRadius: 8,
                      offset: const Offset(0, 2),
                    )
                  ]
                : null,
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                icon,
                size: 15,
                color: isSelected ? Colors.white : colors.onSurfaceVariant,
              ),
              const SizedBox(width: 6),
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: isSelected ? FontWeight.bold : FontWeight.w600,
                    color: isSelected ? Colors.white : colors.onSurfaceVariant,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildGestureItem({
    required String directionLabel,
    required IconData directionIcon,
    required Color accentColor,
    required List<Widget> actions,
  }) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: isDark ? Colors.grey[900] : Colors.grey[50],
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: accentColor.withValues(alpha: 0.25)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(directionIcon, size: 14, color: accentColor),
              const SizedBox(width: 6),
              Text(
                directionLabel,
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w900,
                  color: accentColor,
                  letterSpacing: 0.8,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          ...actions,
        ],
      ),
    );
  }

  Widget _buildFeatureCard({
    required IconData icon,
    required Color color,
    required String title,
    required String desc,
  }) {
    final colors = Theme.of(context).extension<AppThemeColors>()!;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: isDark ? Colors.grey[900] : Colors.grey[50],
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: color.withValues(alpha: 0.25)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.15),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(icon, color: color, size: 20),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.bold,
                    color: colors.onSurface,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  desc,
                  style: TextStyle(
                    fontSize: 12,
                    height: 1.35,
                    color: colors.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _ActionPill extends StatelessWidget {
  final IconData icon;
  final String label;
  final String desc;
  final Color color;

  const _ActionPill({
    required this.icon,
    required this.label,
    required this.desc,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).extension<AppThemeColors>()!;

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          padding: const EdgeInsets.all(6),
          decoration: BoxDecoration(
            color: color.withValues(alpha: 0.15),
            borderRadius: BorderRadius.circular(8),
          ),
          child: Icon(icon, size: 16, color: color),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                style: TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: 12.5,
                  color: colors.onSurface,
                ),
              ),
              Text(
                desc,
                style: TextStyle(
                  fontSize: 11,
                  color: colors.onSurfaceVariant,
                  height: 1.3,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
