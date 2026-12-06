import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../providers/app_state.dart';
import '../models/models.dart';
import '../utils/theme.dart';
import 'tracker_view_screen.dart';

class TrophyAnalyticsScreen extends StatelessWidget {
  const TrophyAnalyticsScreen({super.key});

  String _getGoalTierName(TrackerGoal goal) {
    final days = goal.finalTimeDays;
    final endGoal = goal.endGoal;
    final int expectedLogs = (goal.targetFieldId == null || goal.goalMode == 'log_count') ? endGoal.toInt() : days;

    String typeLabel = '';
    switch (goal.activityType) {
      case 'finance_savings':
      case 'finance':
        typeLabel = '💰 Financial Savings';
        break;
      case 'finance_debt':
        typeLabel = '📉 Debt Cutback';
        break;
      case 'weight':
        typeLabel = '⚖️ Weight Target';
        break;
      case 'muscle':
        typeLabel = '🏋️ Muscle Building';
        break;
      case 'cardio':
        typeLabel = '🏃 Endurance & Distance';
        break;
      case 'study':
        typeLabel = '📚 Study & Learning';
        break;
      case 'mindfulness':
        typeLabel = '🧘 Mindfulness & Sleep';
        break;
      case 'time_reduction':
        typeLabel = '⏱️ Screen Time Cutback';
        break;
      case 'health':
        typeLabel = '💧 Health & Hydration';
        break;
      case 'business':
        typeLabel = '🚀 Business & Career';
        break;
      case 'creative':
        typeLabel = '🎨 Creative Goal';
        break;
      default:
        typeLabel = '🎯 Habit Goal';
    }

    if (days < 7 || expectedLogs < 10) {
      return '$typeLabel (Casual)';
    } else if (goal.activityType.startsWith('finance') || goal.activityType == 'business') {
      return '$typeLabel • 4 Milestones (5 Trophies)';
    } else if (days <= 30) {
      return '$typeLabel • Bronze Tier';
    } else if (days <= 90) {
      return '$typeLabel • Silver Tier';
    } else if (days <= 180) {
      return '$typeLabel • Gold Tier';
    } else {
      return '$typeLabel • Elite Tier';
    }
  }

  String _getPrestigeTier(int trophies) {
    if (trophies < 10) return 'Casual Tier';
    if (trophies < 26) return 'Bronze Tier 🛡️';
    if (trophies < 56) return 'Silver Tier ⚔️';
    if (trophies < 100) return 'Gold Tier 🏆';
    return 'Elite Tier 🌌';
  }

  Color _getTierColor(int trophies) {
    if (trophies < 10) return Colors.blueGrey;
    if (trophies < 26) return Colors.orange.shade700; // Bronze
    if (trophies < 56) return Colors.blueGrey.shade300; // Silver
    if (trophies < 100) return Colors.amber; // Gold
    return Colors.purpleAccent; // Elite
  }

  @override
  Widget build(BuildContext context) {
    final appState = Provider.of<AppState>(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final colors = Theme.of(context).extension<AppThemeColors>()!;

    final activeTrackers = appState.trackers.where((t) => t.hasGoal).toList();
    final totalActiveGoalsCount = activeTrackers.fold(0, (sum, t) => sum + t.activeGoals.length);
    final achievements = appState.activeQuestsAchievements;

    final int achievedTrophies = appState.userTrophies;
    final int totalTrophies = math.max(
      achievedTrophies,
      achievements.fold(0, (sum, a) => sum + a.trophyReward) + (appState.totalActiveLoggedDays ~/ 7),
    );

    final double progressPercent = totalTrophies > 0 
        ? (achievedTrophies / totalTrophies).clamp(0.0, 1.0)
        : 0.0;

    final tierColor = _getTierColor(achievedTrophies);

    return Scaffold(
      appBar: AppBar(
        title: const Text(
          'Trophy Road & Goals',
          style: TextStyle(fontWeight: FontWeight.w900, fontSize: 20),
        ),
        centerTitle: true,
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // ── Premium Trophy Header Card ──────────────────────────────
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(24),
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: [
                    isDark ? const Color(0xFF232533) : const Color(0xFFFFF9E6),
                    isDark ? const Color(0xFF1E1E2E) : const Color(0xFFFFFDF5),
                  ],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
                borderRadius: BorderRadius.circular(28),
                border: Border.all(
                  color: Colors.amber.withValues(alpha: isDark ? 0.35 : 0.6),
                  width: 1.5,
                ),
                boxShadow: isDark
                    ? []
                    : [
                        BoxShadow(
                          color: Colors.amber.withValues(alpha: 0.1),
                          blurRadius: 20,
                          offset: const Offset(0, 8),
                        ),
                      ],
              ),
              child: Column(
                children: [
                  ShaderMask(
                    shaderCallback: (bounds) => const LinearGradient(
                      colors: [Colors.amber, Colors.orangeAccent],
                    ).createShader(bounds),
                    child: const Icon(
                      Icons.emoji_events_rounded,
                      size: 64,
                      color: Colors.white,
                    ),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    _getPrestigeTier(achievedTrophies),
                    style: TextStyle(
                      fontSize: 22,
                      fontWeight: FontWeight.w900,
                      color: tierColor,
                      letterSpacing: 0.5,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '🏆 $achievedTrophies / $totalTrophies Trophies Unlocked',
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.bold,
                      color: isDark ? Colors.grey[400] : Colors.grey[700],
                    ),
                  ),
                  const SizedBox(height: 20),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        'Trophy Progress',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.bold,
                          color: isDark ? Colors.grey[400] : Colors.grey[600],
                        ),
                      ),
                      Text(
                        '${(progressPercent * 100).round()}%',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w900,
                          color: tierColor,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(10),
                    child: LinearProgressIndicator(
                      value: progressPercent,
                      minHeight: 10,
                      backgroundColor: isDark ? Colors.grey[850] : Colors.grey[200],
                      valueColor: AlwaysStoppedAnimation<Color>(tierColor),
                    ),
                  ),
                ],
              ),
            ),

            const SizedBox(height: 24),

            // ── Active Goals Section ────────────────────────────────────
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Flexible(
                  child: Text(
                    'ACTIVE GOALS PROGRESS',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.bold,
                      color: colors.primary,
                      letterSpacing: 1.2,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  '$totalActiveGoalsCount Active',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                    color: isDark ? Colors.grey[450] : Colors.grey[600],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),

            if (activeTrackers.isEmpty)
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(vertical: 36, horizontal: 20),
                decoration: BoxDecoration(
                  color: isDark ? Colors.grey[900]!.withValues(alpha: 0.4) : Colors.grey[100],
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Column(
                  children: [
                    Icon(Icons.flag_outlined, size: 40, color: colors.primary.withValues(alpha: 0.5)),
                    const SizedBox(height: 12),
                    Text(
                      'No Active Goals',
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.bold,
                        color: isDark ? Colors.grey[300] : Colors.grey[700],
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'Set a target goal on any of your trackers to start earning prestige trophies!',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 12,
                        color: isDark ? Colors.grey[500] : Colors.grey[600],
                      ),
                    ),
                  ],
                ),
              )
            else
              ListView(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                children: activeTrackers.expand((tracker) {
                  return tracker.activeGoals.map((goal) {
                    final elapsed = DateTime.now().difference(tracker.createdAt).inDays;
                    final remaining = (goal.finalTimeDays - elapsed).clamp(0, goal.finalTimeDays);

                    // Resolve Category Info if any
                    String categoryName = 'Uncategorized';
                    if (tracker.categoryId != null) {
                      try {
                        final cat = appState.categories.firstWhere((c) => c.id == tracker.categoryId);
                        categoryName = cat.name.isEmpty ? 'Uncategorized' : cat.name;
                      } catch (_) {}
                    }

                    return FutureBuilder<GoalProgressInfo>(
                      future: appState.getGoalProgressInfo(goal),
                      builder: (context, snapshot) {
                        final info = snapshot.data;
                        final double ratio = info?.progressRatio ?? 0.0;
                        final String valueLabel = info?.currentValueLabel ?? 'Loading progress...';
                        final percentVal = (ratio * 100).toStringAsFixed(0);

                      return Card(
                        elevation: 0,
                        margin: const EdgeInsets.only(bottom: 12),
                        color: isDark ? const Color(0xFF1E1E24) : Colors.grey[50],
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(20),
                          side: BorderSide(
                            color: isDark ? Colors.grey[900]! : Colors.grey[200]!,
                          ),
                        ),
                        child: InkWell(
                          onTap: () {
                            Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (_) => TrackerViewScreen(tracker: tracker),
                              ),
                            );
                          },
                          borderRadius: BorderRadius.circular(20),
                          child: Padding(
                            padding: const EdgeInsets.all(16),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                  children: [
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            tracker.name,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: const TextStyle(
                                              fontWeight: FontWeight.bold,
                                              fontSize: 16,
                                            ),
                                          ),
                                          const SizedBox(height: 2),
                                          Text.rich(
                                            TextSpan(
                                              children: [
                                                TextSpan(
                                                  text: categoryName.toUpperCase(),
                                                  style: TextStyle(
                                                    fontSize: 10,
                                                    fontWeight: FontWeight.bold,
                                                    color: colors.primary.withValues(alpha: 0.7),
                                                  ),
                                                ),
                                                TextSpan(
                                                  text: '  •  ${_getGoalTierName(goal)}',
                                                  style: TextStyle(
                                                    fontSize: 10,
                                                    fontWeight: FontWeight.bold,
                                                    color: goal.finalTimeDays < 7 ? Colors.grey : Colors.amber.shade700,
                                                  ),
                                                ),
                                              ],
                                            ),
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                          ),
                                        ],
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                                      decoration: BoxDecoration(
                                        color: remaining > 0 
                                            ? Colors.green.withValues(alpha: 0.12)
                                            : Colors.grey.withValues(alpha: 0.12),
                                        borderRadius: BorderRadius.circular(8),
                                      ),
                                      child: Text(
                                        remaining > 0 ? '$remaining days left' : 'Goal ended',
                                        style: TextStyle(
                                          fontSize: 11,
                                          color: remaining > 0 ? Colors.green : Colors.grey,
                                          fontWeight: FontWeight.bold,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 14),
                                Row(
                                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                  children: [
                                    Flexible(
                                      child: Text(
                                        'Progress: $percentVal%',
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          fontSize: 12,
                                          fontWeight: FontWeight.bold,
                                          color: isDark ? Colors.grey[400] : Colors.grey[600],
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    Flexible(
                                      child: Text(
                                        valueLabel,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          fontSize: 11,
                                          fontWeight: FontWeight.bold,
                                          color: isDark ? Colors.grey[400] : Colors.grey[600],
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 8),
                                ClipRRect(
                                  borderRadius: BorderRadius.circular(6),
                                  child: LinearProgressIndicator(
                                    value: ratio,
                                    minHeight: 8,
                                    backgroundColor: isDark ? Colors.grey[850] : Colors.grey[200],
                                    valueColor: AlwaysStoppedAnimation<Color>(colors.primary),
                                  ),
                                ),
                                (() {
                                  final suffix = goal.targetFieldId ?? 'consistency';
                                  final expectedType = '${goal.goalMode}_$suffix';
                                  final goalAchs = achievements.where((ach) {
                                    return ach.trackerId == tracker.id && (ach.conditionType == expectedType || (goal.targetFieldId == null && ach.conditionType == 'streak_consistency'));
                                  }).toList();

                                  if (goalAchs.isEmpty) return const SizedBox.shrink();

                                  return Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      const SizedBox(height: 16),
                                      const Divider(height: 1),
                                      const SizedBox(height: 12),
                                      Text(
                                        'TROPHY ROAD Tiers',
                                        style: TextStyle(
                                          fontSize: 10,
                                          fontWeight: FontWeight.bold,
                                          color: colors.primary,
                                          letterSpacing: 1.1,
                                        ),
                                      ),
                                      const SizedBox(height: 8),
                                      ...goalAchs.map((ach) {
                                        String statusLabel = '';
                                        Color statusColor = Colors.grey;
                                        IconData statusIcon = Icons.lock_outline_rounded;

                                        if (ach.isUnlocked) {
                                          statusLabel = 'Unlocked!';
                                          statusColor = Colors.green;
                                          statusIcon = Icons.emoji_events_rounded;
                                        } else if (ach.deadline != null) {
                                          final now = DateTime.now();
                                          if (now.isBefore(ach.deadline!)) {
                                            final diff = ach.deadline!.difference(now);
                                            if (diff.inDays > 0) {
                                              statusLabel = '${diff.inDays}d ${diff.inHours % 24}h left';
                                            } else if (diff.inHours > 0) {
                                              statusLabel = '${diff.inHours}h ${diff.inMinutes % 60}m left';
                                            } else {
                                              statusLabel = '${diff.inMinutes}m left';
                                            }
                                            statusColor = Colors.amber.shade700;
                                            statusIcon = Icons.hourglass_top_rounded;
                                          } else {
                                            statusLabel = 'Expired';
                                            statusColor = Colors.red;
                                            statusIcon = Icons.timer_off_outlined;
                                          }
                                        } else {
                                          statusLabel = 'Active';
                                          statusColor = Colors.amber.shade700;
                                          statusIcon = Icons.hourglass_top_rounded;
                                        }

                                        return Padding(
                                          padding: const EdgeInsets.symmetric(vertical: 4.0),
                                          child: Row(
                                            children: [
                                              Icon(statusIcon, color: statusColor, size: 16),
                                              const SizedBox(width: 8),
                                              Expanded(
                                                child: Text(
                                                  ach.title,
                                                  maxLines: 1,
                                                  overflow: TextOverflow.ellipsis,
                                                  style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                                                ),
                                              ),
                                              const SizedBox(width: 8),
                                              Text(
                                                statusLabel,
                                                style: TextStyle(
                                                  fontSize: 11,
                                                  fontWeight: FontWeight.bold,
                                                  color: statusColor,
                                                ),
                                              ),
                                            ],
                                          ),
                                        );
                                      }),
                                    ],
                                  );
                                })(),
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

            const SizedBox(height: 24),

            // ── Trophy Rules & Guidelines ──────────────────────────────
            Text(
              'RULES & SAFEGUARDS',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.bold,
                color: colors.primary,
                letterSpacing: 1.2,
              ),
            ),
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: isDark ? const Color(0xFF1C1C1E) : Colors.white,
                borderRadius: BorderRadius.circular(24),
                border: Border.all(
                  color: isDark ? Colors.grey[900]! : Colors.grey[200]!,
                ),
              ),
              child: Column(
                children: [
                  _buildRuleRow(
                    icon: Icons.emoji_events_rounded,
                    iconColor: Colors.amber,
                    title: 'Goal Milestones (Bronze, Silver, Gold)',
                    description:
                        'Unlock trophies at 35% (Bronze), 70% (Silver), and 100% (Gold) of your goal. Each milestone awards 1 specific Trophy.',
                    isDark: isDark,
                  ),
                  const Divider(height: 24),
                  _buildRuleRow(
                    icon: Icons.calendar_today_rounded,
                    iconColor: Colors.orange,
                    title: 'Weekly Consistency Trophies',
                    description:
                        'Earn 1 Weekly Consistency Trophy for each complete 7-day daily log streak in real-time.',
                    isDark: isDark,
                  ),
                  const Divider(height: 24),
                  _buildRuleRow(
                    icon: Icons.construction_rounded,
                    iconColor: Colors.teal,
                    title: 'Tracker Builder Trophies',
                    description:
                        'Earn 1 Tracker Builder Trophy instantly when you create a new tracker to start logging your habits.',
                    isDark: isDark,
                  ),
                  const Divider(height: 24),
                  _buildRuleRow(
                    icon: Icons.lock_outline_rounded,
                    iconColor: Colors.blueAccent,
                    title: 'Anti-Farming Safeguard',
                    description:
                        'To prevent exploit farming, Goals must have a timeline of at least 7 days and expect at least 10 entries to yield Trophies.',
                    isDark: isDark,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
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
                  fontSize: 14,
                  color: isDark ? Colors.white : Colors.black87,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                description,
                style: TextStyle(
                  fontSize: 12,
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
