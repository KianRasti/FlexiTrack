import 'dart:math';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../providers/app_state.dart';
import 'sakura_background.dart';
import '../screens/profile_screen.dart';
import '../screens/create_tracker_screen.dart';

// ─────────────────────────────────────────────────────────────────────────────
// GamifiedProgressCard
//
// Shows daily Focus progress ring + weekly progress bar.
// Includes a help button to explain Focus vs Flex rewarding rules.
// ─────────────────────────────────────────────────────────────────────────────
class GamifiedProgressCard extends StatelessWidget {
  const GamifiedProgressCard({Key? key}) : super(key: key);

  @override
  Widget build(BuildContext context) {
    final appState = Provider.of<AppState>(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;

    final dailyCompleted = appState.dailyFocusCompleted;
    final dailyTotal = appState.dailyFocusTotal;
    final dailyProgress = appState.dailyProgress;

    final weeklyLogged = appState.weeklyFocusLogged;
    final weeklyTarget = appState.weeklyFocusTarget;
    final weeklyProgress = appState.weeklyProgress;

    // No Focus trackers at all — show a gentle nudge
    if (dailyTotal == 0) {
      return Container(
        margin: const EdgeInsets.only(bottom: 16),
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
        decoration: BoxDecoration(
          color: isDark ? const Color(0xFF1E1E2E) : const Color(0xFFF8F8FC),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: isDark ? Colors.grey[800]! : Colors.grey[200]!,
          ),
        ),
        child: Row(
          children: [
            Icon(Icons.star_outline_rounded, color: Colors.amber.shade400, size: 28),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'No Focus Trackers Set',
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 14,
                      color: isDark ? Colors.white : Colors.black87,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    'Tap ★ on any tracker card to make it a Focus tracker and start tracking your daily progress.',
                    style: TextStyle(
                      fontSize: 12,
                      color: isDark ? Colors.grey[400] : Colors.grey[600],
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      );
    }

    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [
            isDark ? const Color(0xFF1A1A2E) : const Color(0xFFFFFBF0),
            isDark ? const Color(0xFF16213E) : const Color(0xFFFFF8E7),
          ],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: Colors.amber.withValues(alpha: 0.35),
          width: 1.5,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.amber.withValues(alpha: isDark ? 0.08 : 0.12),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: SakuraCardBackground(
        isEnabled: appState.activeTheme == 'blossom',
        flowerColor: Colors.amber,
        stamenColor: Colors.orange,
        child: Stack(
          children: [
            // Help Icon Button in top-right
            Positioned(
              right: 0,
              top: 0,
              child: GestureDetector(
                onTap: () => _showRewardInfoBottomSheet(context, isDark),
                child: Icon(
                  Icons.help_outline_rounded,
                  size: 18,
                  color: isDark ? Colors.amber[200] : Colors.amber[700],
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.only(top: 8.0),
              child: Row(
                children: [
                  // ── Daily Ring ──────────────────────────────────────────────
                  SizedBox(
                    width: 90,
                    height: 90,
                    child: Stack(
                      alignment: Alignment.center,
                      children: [
                        CustomPaint(
                          size: const Size(90, 90),
                          painter: _ProgressRingPainter(
                            progress: dailyProgress,
                            isDark: isDark,
                          ),
                        ),
                        Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Text(
                              '${(dailyProgress * 100).round()}%',
                              style: TextStyle(
                                fontSize: 18,
                                fontWeight: FontWeight.bold,
                                color: isDark ? Colors.amber[300] : Colors.amber[700],
                              ),
                            ),
                            Text(
                              'Daily',
                              style: TextStyle(
                                fontSize: 9,
                                color: isDark ? Colors.grey[400] : Colors.grey[600],
                                fontWeight: FontWeight.w600,
                                letterSpacing: 0.5,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),

                  const SizedBox(width: 20),

                  // ── Stats Column ────────────────────────────────────────────
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        // Daily label
                        Row(
                          children: [
                            Icon(Icons.star_rounded, size: 14, color: Colors.amber.shade500),
                            const SizedBox(width: 4),
                            Text(
                              'Focus Today',
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.bold,
                                color: isDark ? Colors.grey[300] : Colors.grey[700],
                                letterSpacing: 0.4,
                              ),
                            ),
                            const Spacer(),
                            Text(
                              '$dailyCompleted / $dailyTotal',
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.bold,
                                color: dailyProgress >= 1.0
                                    ? Colors.green
                                    : (isDark ? Colors.amber[300] : Colors.amber[700]),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 4),
                        // Daily mini-bar
                        LinearProgressIndicator(
                          value: dailyProgress.clamp(0.0, 1.0),
                          backgroundColor: isDark ? Colors.grey[800] : Colors.grey[200],
                          valueColor: AlwaysStoppedAnimation<Color>(
                            dailyProgress >= 1.0 ? Colors.green : Colors.amber.shade500,
                          ),
                          minHeight: 6,
                          borderRadius: BorderRadius.circular(4),
                        ),

                        const SizedBox(height: 14),

                        // Weekly label
                        Row(
                          children: [
                            Icon(Icons.calendar_view_week_rounded,
                                size: 14,
                                color: isDark ? Colors.blue[300] : Colors.blue[600]),
                            const SizedBox(width: 4),
                            Text(
                              'Focus This Week',
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.bold,
                                color: isDark ? Colors.grey[300] : Colors.grey[700],
                                letterSpacing: 0.4,
                              ),
                            ),
                            const Spacer(),
                            Text(
                              '$weeklyLogged / $weeklyTarget',
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.bold,
                                color: weeklyProgress >= 1.0
                                    ? Colors.green
                                    : (isDark ? Colors.blue[300] : Colors.blue[600]),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 4),
                        // Weekly bar
                        LinearProgressIndicator(
                          value: weeklyProgress.clamp(0.0, 1.0),
                          backgroundColor: isDark ? Colors.grey[800] : Colors.grey[200],
                          valueColor: AlwaysStoppedAnimation<Color>(
                            weeklyProgress >= 1.0
                                ? Colors.green
                                : (isDark ? Colors.blue.shade400 : Colors.blue.shade500),
                          ),
                          minHeight: 6,
                          borderRadius: BorderRadius.circular(4),
                        ),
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

  void _showRewardInfoBottomSheet(BuildContext context, bool isDark) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      backgroundColor: isDark ? const Color(0xFF151922) : Colors.white,
      builder: (ctx) {
        final appState = Provider.of<AppState>(context, listen: false);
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
                      'Rewarding Program Rules',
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
                  'Complete tasks and build streaks to earn gold coins. Spend your coins on locked cosmetics in the Avatar Shop!',
                  style: TextStyle(
                    fontSize: 13.5,
                    color: isDark ? Colors.grey[350] : Colors.grey[700],
                    height: 1.4,
                  ),
                ),
                const SizedBox(height: 20),
                
                // 1. Focus Log Completion
                _buildRuleRow(
                  icon: Icons.star_rounded,
                  iconColor: Colors.amber,
                  title: 'Focus Logs (Scaled)',
                  description:
                      'First daily log of each Focus tracker awards 🪙 ${2 + appState.focusTrackers.length} coins (scaled based on active Focus trackers).',
                  isDark: isDark,
                ),
                const SizedBox(height: 14),

                // 2. Daily Focus Jackpot
                _buildRuleRow(
                  icon: Icons.flash_on_rounded,
                  iconColor: Colors.orange,
                  title: 'Daily Focus Jackpot',
                  description:
                      'Log 100% of your daily Focus trackers to win the Daily Jackpot of 🪙 ${10 + appState.focusTrackers.length * 3} coins once a day!',
                  isDark: isDark,
                ),
                const SizedBox(height: 14),

                // 3. Weekly Focus Milestone
                _buildRuleRow(
                  icon: Icons.calendar_today_rounded,
                  iconColor: Colors.blueAccent,
                  title: 'Weekly Focus Milestone',
                  description:
                      'Complete 100% of your weekly Focus targets to win the massive Weekly Jackpot of 🪙 ${50 + appState.focusTrackers.length * 15} coins!',
                  isDark: isDark,
                ),
                const SizedBox(height: 14),

                // 4. Flex Trackers
                _buildRuleRow(
                  icon: Icons.star_border_rounded,
                  iconColor: isDark ? Colors.grey[400]! : Colors.grey[600]!,
                  title: 'Flex Trackers (Optional)',
                  description:
                      'Optional logs that award +1 coin instantly (up to 5 coins/day). Missing Flex trackers never breaks streaks or targets.',
                  isDark: isDark,
                ),
                
                const SizedBox(height: 28),

                // Call to Actions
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
                        label: const Text('Add Focus ★'),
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

// ─────────────────────────────────────────────────────────────────────────────
// _ProgressRingPainter
//
// Draws a background track + a gradient arc that sweeps from top (12 o'clock).
// ─────────────────────────────────────────────────────────────────────────────
class _ProgressRingPainter extends CustomPainter {
  final double progress;
  final bool isDark;

  _ProgressRingPainter({required this.progress, required this.isDark});

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = (size.width / 2) - 8;
    const strokeWidth = 8.0;
    const startAngle = -pi / 2; // start at 12 o'clock

    // Track (background circle)
    final trackPaint = Paint()
      ..color = isDark ? Colors.grey[800]! : Colors.grey[200]!
      ..strokeWidth = strokeWidth
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;

    canvas.drawCircle(center, radius, trackPaint);

    if (progress <= 0) return;

    // Arc — use a shader for a gradient look
    final rect = Rect.fromCircle(center: center, radius: radius);
    final sweepAngle = 2 * pi * progress.clamp(0.0, 1.0);

    final arcPaint = Paint()
      ..shader = SweepGradient(
        startAngle: startAngle,
        endAngle: startAngle + sweepAngle,
        colors: progress >= 1.0
            ? [Colors.green.shade400, Colors.green.shade600]
            : [Colors.amber.shade300, Colors.amber.shade600],
      ).createShader(rect)
      ..strokeWidth = strokeWidth
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;

    canvas.drawArc(rect, startAngle, sweepAngle, false, arcPaint);
  }

  @override
  bool shouldRepaint(_ProgressRingPainter old) =>
      old.progress != progress || old.isDark != isDark;
}
