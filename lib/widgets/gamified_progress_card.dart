import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../providers/app_state.dart';
import 'sakura_background.dart';
import '../screens/tracker_view_screen.dart';
import '../screens/profile_screen.dart';
import '../screens/create_tracker_screen.dart';
import '../utils/theme.dart';

class GamifiedProgressCard extends StatefulWidget {
  const GamifiedProgressCard({Key? key}) : super(key: key);

  @override
  State<GamifiedProgressCard> createState() => _GamifiedProgressCardState();
}

class _GamifiedProgressCardState extends State<GamifiedProgressCard> {
  bool _isExpanded = false;

  @override
  void initState() {
    super.initState();
    _loadCollapsedState();
  }

  Future<void> _loadCollapsedState() async {
    final prefs = await SharedPreferences.getInstance();
    setState(() {
      _isExpanded = prefs.getBool('quest_analytics_expanded') ?? false;
    });
  }

  Future<void> _toggleExpanded() async {
    final prefs = await SharedPreferences.getInstance();
    setState(() {
      _isExpanded = !_isExpanded;
      prefs.setBool('quest_analytics_expanded', _isExpanded);
    });
  }

  String _getPrestigeTier(int trophies) {
    if (trophies < 10) return 'Casual Tier';
    if (trophies < 26) return 'Bronze Tier 🛡️';
    if (trophies < 56) return 'Silver Tier ⚔️';
    if (trophies < 100) return 'Gold Tier 🏆';
    return 'Elite Tier 🌌';
  }

  @override
  Widget build(BuildContext context) {
    final appState = Provider.of<AppState>(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final colors = Theme.of(context).extension<AppThemeColors>()!;

    final activeGoals = appState.trackers.where((t) => t.hasGoal).toList();
    final achievements = appState.activeQuestsAchievements;

    final int achievedTrophies = achievements
        .where((a) => a.isUnlocked)
        .fold(0, (sum, a) => sum + a.trophyReward);
    final int totalTrophies = achievements
        .fold(0, (sum, a) => sum + a.trophyReward);

    final double progressPercent = totalTrophies > 0 
        ? (achievedTrophies / totalTrophies).clamp(0.0, 1.0)
        : 0.0;

    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [
            isDark ? const Color(0xFF1E1E2E) : const Color(0xFFFFFDF5),
            isDark ? const Color(0xFF161622) : const Color(0xFFFFF9E6),
          ],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(24),
        border: Border.all(
          color: Colors.amber.withValues(alpha: isDark ? 0.3 : 0.5),
          width: 1.5,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.amber.withValues(alpha: isDark ? 0.05 : 0.08),
            blurRadius: 16,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: SakuraCardBackground(
        isEnabled: appState.activeTheme == 'blossom',
        flowerColor: Colors.amber,
        stamenColor: Colors.orange,
        borderRadius: BorderRadius.circular(24),
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Header Toggle Row
              InkWell(
                onTap: _toggleExpanded,
                borderRadius: BorderRadius.circular(12),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Row(
                    children: [
                      ShaderMask(
                        shaderCallback: (bounds) => const LinearGradient(
                          colors: [Colors.amber, Colors.orangeAccent],
                        ).createShader(bounds),
                        child: const Icon(
                          Icons.emoji_events_rounded,
                          size: 28,
                          color: Colors.white,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Trophy Achievements & Analytics',
                              style: TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.w900,
                                  color: isDark ? Colors.white : Colors.black87,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              activeGoals.isEmpty
                                  ? 'No Active Goals'
                                  : '🏆 $achievedTrophies / $totalTrophies Trophies  ·  🎯 ${activeGoals.length} Goals',
                              style: TextStyle(
                                fontSize: 12,
                                color: isDark ? Colors.grey[400] : Colors.grey[600],
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                        ),
                      ),
                      Icon(
                        _isExpanded ? Icons.expand_less_rounded : Icons.expand_more_rounded,
                        color: isDark ? Colors.amber[300] : Colors.amber[800],
                      ),
                    ],
                  ),
                ),
              ),

              // Expanded Details Dashboard
              if (_isExpanded) ...[
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 12),
                  child: Divider(height: 1),
                ),

                // Trophy Progress Bar
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      _getPrestigeTier(achievedTrophies),
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.bold,
                        color: isDark ? Colors.amber[300] : Colors.amber[800],
                      ),
                    ),
                    Text(
                      totalTrophies > 0
                          ? '${(progressPercent * 100).round()}% Completed'
                          : '0% Goal Progress',
                      style: TextStyle(
                        fontSize: 12,
                        color: isDark ? Colors.grey[400] : Colors.grey[600],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                ClipRRect(
                  borderRadius: BorderRadius.circular(8),
                  child: LinearProgressIndicator(
                    value: progressPercent,
                    minHeight: 8,
                    backgroundColor: isDark ? Colors.grey[800] : Colors.grey[200],
                    valueColor: AlwaysStoppedAnimation<Color>(
                      progressPercent >= 1.0 ? Colors.green : Colors.amber,
                    ),
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  'Earned $achievedTrophies out of $totalTrophies available trophies in active goal timelines.',
                  style: TextStyle(
                    fontSize: 11,
                    color: isDark ? Colors.grey[400] : Colors.grey[600],
                  ),
                ),

                const SizedBox(height: 20),

                // Active Goals Dashboard
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      'ACTIVE GOALS',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.bold,
                        color: colors.primary,
                        letterSpacing: 1.1,
                      ),
                    ),
                    GestureDetector(
                      onTap: () => _showRewardInfoBottomSheet(context, appState, isDark),
                      child: Row(
                        children: [
                          Icon(Icons.help_outline_rounded, size: 14, color: colors.primary),
                          const SizedBox(width: 4),
                          Text(
                            'Goal Rules',
                            style: TextStyle(fontSize: 11, color: colors.primary, fontWeight: FontWeight.bold),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),

                if (activeGoals.isEmpty)
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: isDark ? Colors.grey[900]!.withValues(alpha: 0.5) : Colors.grey[100]!,
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: Column(
                      children: [
                        Icon(Icons.auto_awesome, size: 28, color: Colors.amber.withValues(alpha: 0.5)),
                        const SizedBox(height: 8),
                        Text(
                          'No Active Goals',
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.bold,
                            color: isDark ? Colors.grey[300] : Colors.grey[700],
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          'Tap the trophy icon on any tracker to set a Goal and start earning Trophies!',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 11,
                            color: isDark ? Colors.grey[500] : Colors.grey[600],
                          ),
                        ),
                      ],
                    ),
                  )
                else
                  Column(
                    children: activeGoals.expand((tracker) {
                      return tracker.activeGoals.map((goal) {
                        final elapsed = DateTime.now().difference(tracker.createdAt).inDays;
                        final remaining = (goal.finalTimeDays - elapsed).clamp(0, goal.finalTimeDays);

                        return FutureBuilder<QuestProgressInfo>(
                          future: appState.getQuestProgressInfo(goal),
                          builder: (context, snapshot) {
                            final info = snapshot.data;
                            final double goalRatio = info?.progressRatio ?? 0.0;
                            final String valueLabel = info?.currentValueLabel ?? 'Loading progress...';

                          return Card(
                            elevation: 0,
                            margin: const EdgeInsets.only(bottom: 8),
                            color: isDark ? Colors.white.withValues(alpha: 0.02) : Colors.black.withValues(alpha: 0.02),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                            child: InkWell(
                              onTap: () {
                                Navigator.push(
                                  context,
                                  MaterialPageRoute(
                                    builder: (_) => TrackerViewScreen(tracker: tracker),
                                  ),
                                );
                              },
                              borderRadius: BorderRadius.circular(16),
                              child: Padding(
                                padding: const EdgeInsets.all(12),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                      children: [
                                        Text(
                                          tracker.name,
                                          style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13.5),
                                        ),
                                        Text(
                                          remaining > 0 ? '$remaining days left' : 'Goal ended',
                                          style: TextStyle(
                                            fontSize: 11,
                                            color: remaining > 0 ? Colors.green : Colors.grey,
                                            fontWeight: FontWeight.w600,
                                          ),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 6),
                                    ClipRRect(
                                      borderRadius: BorderRadius.circular(4),
                                      child: LinearProgressIndicator(
                                        value: goalRatio,
                                        minHeight: 5,
                                        backgroundColor: isDark ? Colors.grey[800] : Colors.grey[200],
                                        valueColor: AlwaysStoppedAnimation<Color>(colors.primary),
                                      ),
                                    ),
                                    const SizedBox(height: 6),
                                    Text(
                                      valueLabel,
                                      style: TextStyle(
                                        fontSize: 11,
                                        color: isDark ? Colors.grey[400] : Colors.grey[600],
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          );
                        },
                      );
                    }).toList();
                  }).toList(),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  void _showRewardInfoBottomSheet(BuildContext context, AppState appState, bool isDark) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      backgroundColor: isDark ? const Color(0xFF151922) : Colors.white,
      builder: (ctx) {
        return SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Center(
                  child: Container(
                    width: 40,
                    height: 5,
                    decoration: BoxDecoration(
                      color: isDark ? Colors.grey[700] : Colors.grey[300],
                      borderRadius: BorderRadius.circular(10),
                    ),
                  ),
                ),
                const SizedBox(height: 20),
                Row(
                  children: [
                    const Icon(Icons.stars_rounded, color: Colors.amber, size: 28),
                    const SizedBox(width: 8),
                    Text(
                      'Goal Milestone Rules',
                      style: TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.bold,
                        color: isDark ? Colors.white : Colors.black87,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                Text(
                  'Set a personal target and timeline for any tracker to unlock milestones. Achieve these milestones in time to win coins and exclusive trophies!',
                  style: TextStyle(
                    fontSize: 13.5,
                    color: isDark ? Colors.grey[350] : Colors.grey[700],
                    height: 1.4,
                  ),
                ),
                const SizedBox(height: 20),

                _buildRuleRow(
                  icon: Icons.emoji_events_rounded,
                  iconColor: Colors.amber,
                  title: 'Goal Milestones (Bronze, Silver, Gold)',
                  description:
                      'Unlock milestones at 35% (Bronze), 70% (Silver), and 100% (Gold) of your Goal target. Each milestone awards 1 specific Trophy.',
                  isDark: isDark,
                ),
                const SizedBox(height: 14),

                _buildRuleRow(
                  icon: Icons.calendar_today_rounded,
                  iconColor: Colors.orange,
                  title: 'Weekly Consistency Trophies',
                  description:
                      'Earn 1 Weekly Consistency Trophy for each complete 7-day daily log streak in real-time.',
                  isDark: isDark,
                ),
                const SizedBox(height: 14),

                _buildRuleRow(
                  icon: Icons.construction_rounded,
                  iconColor: Colors.teal,
                  title: 'Tracker Builder Trophies',
                  description:
                      'Earn 1 Tracker Builder Trophy instantly when you create a new tracker to start logging your habits.',
                  isDark: isDark,
                ),
                const SizedBox(height: 14),

                _buildRuleRow(
                  icon: Icons.lock_outline_rounded,
                  iconColor: Colors.blueAccent,
                  title: 'Anti-Farming Safeguard',
                  description:
                      'To prevent exploit farming, Goals must have a timeline of at least 7 days and expect at least 10 entries to yield Trophies.',
                  isDark: isDark,
                ),
                const SizedBox(height: 14),

                _buildRuleRow(
                  icon: Icons.shopping_bag_outlined,
                  iconColor: Colors.purple,
                  title: 'Avatar Shop Cosmetics',
                  description:
                      'Spend your hard-earned milestone coins to customize and equip unique profile pictures and avatar borders!',
                  isDark: isDark,
                ),

                const SizedBox(height: 28),

                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: () {
                          Navigator.pop(ctx);
                          Navigator.push(
                            context,
                            MaterialPageRoute(builder: (_) => const CreateTrackerScreen()),
                          );
                        },
                        icon: const Icon(Icons.add_circle_outline_rounded, size: 18),
                        label: const Text('Add Tracker'),
                        style: OutlinedButton.styleFrom(
                          padding: const EdgeInsets.symmetric(vertical: 12),
                          side: BorderSide(color: Colors.amber.shade600),
                          foregroundColor: Colors.amber.shade700,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: ElevatedButton.icon(
                        onPressed: () {
                          Navigator.pop(ctx);
                          Navigator.push(
                            context,
                            MaterialPageRoute(builder: (_) => const ProfileScreen()),
                          );
                        },
                        icon: const Icon(Icons.shopping_bag_outlined, size: 18),
                        label: const Text('Avatar Shop'),
                        style: ElevatedButton.styleFrom(
                          padding: const EdgeInsets.symmetric(vertical: 12),
                          backgroundColor: Colors.amber.shade600,
                          foregroundColor: Colors.white,
                          elevation: 0,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                SizedBox(
                  width: double.infinity,
                  child: TextButton(
                    onPressed: () => Navigator.pop(ctx),
                    child: Text(
                      'Close Guide',
                      style: TextStyle(
                        color: isDark ? Colors.grey[400] : Colors.grey[600],
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildRuleRow({
    required IconData icon,
    required Color iconColor,
    required String title,
    required String description,
    required bool isDark,
  }) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(
            color: iconColor.withValues(alpha: 0.12),
            shape: BoxShape.circle,
          ),
          child: Icon(icon, color: iconColor, size: 20),
        ),
        const SizedBox(width: 14),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: 14.5,
                  color: isDark ? Colors.white : Colors.black87,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                description,
                style: TextStyle(
                  fontSize: 12.5,
                  height: 1.35,
                  color: isDark ? Colors.grey[400] : Colors.grey[600],
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
