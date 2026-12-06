import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import '../providers/app_state.dart';
import '../services/ad_service.dart';
import '../services/ai_quota_service.dart';
import '../services/purchases_service.dart';
import '../utils/theme.dart';
import '../widgets/flexi_error_ui.dart';

class FelixUsageQuotaSheet extends StatefulWidget {
  const FelixUsageQuotaSheet({super.key});

  static Future<void> show(BuildContext context) {
    return showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => const FelixUsageQuotaSheet(),
    );
  }

  @override
  State<FelixUsageQuotaSheet> createState() => _FelixUsageQuotaSheetState();
}

class _FelixUsageQuotaSheetState extends State<FelixUsageQuotaSheet> {
  AiUsageSummary? _summary;
  bool _isLoading = true;
  bool _isWatchingAd = false;

  @override
  void initState() {
    super.initState();
    _loadSummary();
  }

  Future<void> _loadSummary() async {
    final appState = Provider.of<AppState>(context, listen: false);
    final summary = await AiQuotaService.instance.getUsageSummary(isPro: appState.isPro);
    if (mounted) {
      setState(() {
        _summary = summary;
        _isLoading = false;
      });
    }
  }

  Future<void> _handleWatchAd() async {
    HapticFeedback.mediumImpact();
    setState(() => _isWatchingAd = true);

    final bool adSuccess = await AdService.instance.showRewardedAd(
      onRewardEarned: () async {
        await AiQuotaService.instance.creditRewardedAdMessages(bonus: 10);
        await _loadSummary();
        if (mounted) {
          setState(() => _isWatchingAd = false);
          FlexiUI.showSnackBar(
            context,
            message: '🎉 +10 Bonus messages credited to your daily limit!',
            icon: Icons.bolt_rounded,
            backgroundColor: Colors.teal[800],
          );
        }
      },
      onFailed: () {
        if (mounted) {
          setState(() => _isWatchingAd = false);
          FlexiUI.showSnackBar(
            context,
            message: 'No video ad ready right now. Please try again shortly.',
            icon: Icons.info_outline,
            backgroundColor: Colors.orange[800],
          );
        }
      },
    );

    if (!adSuccess && mounted) {
      setState(() => _isWatchingAd = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).extension<AppThemeColors>()!;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Container(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF1E1E2C) : Colors.white,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.3),
            blurRadius: 24,
            offset: const Offset(0, -4),
          ),
        ],
      ),
      child: SafeArea(
        top: false,
        child: _isLoading
            ? const Center(
                child: Padding(
                  padding: EdgeInsets.all(40),
                  child: CircularProgressIndicator(),
                ),
              )
            : Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // Drag Handle
                  Center(
                    child: Container(
                      width: 36,
                      height: 4,
                      margin: const EdgeInsets.only(bottom: 12),
                      decoration: BoxDecoration(
                        color: colors.onSurfaceVariant.withValues(alpha: 0.3),
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  ),

                  // Header with Title & Tier Badge
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          color: colors.primary.withValues(alpha: 0.15),
                          shape: BoxShape.circle,
                        ),
                        child: Icon(Icons.bolt_rounded, color: colors.primary, size: 20),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Felix AI Usage',
                              style: TextStyle(
                                fontSize: 17,
                                fontWeight: FontWeight.w900,
                                color: colors.onSurface,
                                letterSpacing: -0.3,
                              ),
                            ),
                            const SizedBox(height: 1),
                            Text(
                              _summary!.isPro
                                  ? '👑 Pro Tier • Gemini 4 Hydrogen'
                                  : '⚡ Free Tier • Gemini 4 Hydrogen',
                              style: TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w600,
                                color: _summary!.isPro ? Colors.amber[700] : colors.onSurfaceVariant,
                              ),
                            ),
                          ],
                        ),
                      ),
                      IconButton(
                        icon: const Icon(Icons.close_rounded, size: 20),
                        visualDensity: VisualDensity.compact,
                        onPressed: () => Navigator.pop(context),
                        color: colors.onSurfaceVariant,
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),

                  // 2 Beautiful Compact Pie Charts in a Row
                  Row(
                    children: [
                      // Pie Chart 1: Today's Usage
                      Expanded(
                        child: _buildPieCard(
                          title: 'Today',
                          used: _summary!.dailyUsed,
                          limit: _summary!.totalDailyLimit,
                          remainingText: '${_summary!.remainingDailyMessages}',
                          accentColor: colors.primary,
                          trackColor: isDark
                              ? Colors.white.withValues(alpha: 0.08)
                              : Colors.black.withValues(alpha: 0.06),
                          subtitle: '${_summary!.dailyUsed}/${_summary!.totalDailyLimit} used',
                          note: 'Resets midnight',
                          isUnlimited: false,
                          colors: colors,
                          isDark: isDark,
                        ),
                      ),
                      const SizedBox(width: 12),
                      // Pie Chart 2: Monthly Quota
                      Expanded(
                        child: _buildPieCard(
                          title: 'Monthly',
                          used: _summary!.monthlyUsed,
                          limit: _summary!.monthlyLimit,
                          remainingText: _summary!.isPro
                              ? '∞'
                              : '${(_summary!.monthlyLimit - _summary!.monthlyUsed).clamp(0, _summary!.monthlyLimit)}',
                          accentColor: _summary!.isPro ? Colors.amber : const Color(0xFF9C27B0),
                          trackColor: isDark
                              ? Colors.white.withValues(alpha: 0.08)
                              : Colors.black.withValues(alpha: 0.06),
                          subtitle: _summary!.isPro
                              ? 'Unlimited'
                              : '${_summary!.monthlyUsed}/${_summary!.monthlyLimit} used',
                          note: _summary!.isPro ? 'Pro Active' : 'Resets 1st of month',
                          isUnlimited: _summary!.isPro,
                          colors: colors,
                          isDark: isDark,
                        ),
                      ),
                    ],
                  ),

                  // Bonus messages pill (if earned)
                  if (_summary!.bonusMessages > 0) ...[
                    const SizedBox(height: 10),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                      decoration: BoxDecoration(
                        color: Colors.teal.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: Colors.teal.withValues(alpha: 0.3)),
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          const Icon(Icons.stars_rounded, color: Colors.teal, size: 15),
                          const SizedBox(width: 6),
                          Text(
                            '+${_summary!.bonusMessages} bonus messages active from video ads',
                            style: const TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w700,
                              color: Colors.teal,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],

                  const SizedBox(height: 16),

                  // Actions Area
                  if (!_summary!.isPro) ...[
                    ElevatedButton(
                      onPressed: (_isWatchingAd || _summary!.isAdCooldownActive)
                          ? null
                          : _handleWatchAd,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: colors.primary,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                        elevation: 1,
                      ),
                      child: _isWatchingAd
                          ? const SizedBox(
                              height: 18,
                              width: 18,
                              child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                            )
                          : Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                const Icon(Icons.play_circle_fill_rounded, size: 18),
                                const SizedBox(width: 6),
                                Text(
                                  _summary!.isAdCooldownActive
                                      ? 'Ad Cooldown (${_summary!.adCooldownRemaining?.inMinutes ?? 0}m left)'
                                      : 'Watch Video (+10 Messages)',
                                  style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13.5),
                                ),
                              ],
                            ),
                    ),
                    const SizedBox(height: 8),
                    OutlinedButton.icon(
                      onPressed: () {
                        Navigator.pop(context);
                        attemptProAction(context, () {
                          _loadSummary();
                        });
                      },
                      icon: const Icon(Icons.workspace_premium_rounded, size: 17, color: Colors.amber),
                      label: const Text(
                        'Upgrade to Pro — Unlimited AI',
                        style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
                      ),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: Colors.amber[700],
                        side: BorderSide(color: Colors.amber.shade400, width: 1.3),
                        padding: const EdgeInsets.symmetric(vertical: 11),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                      ),
                    ),
                  ] else ...[
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                      decoration: BoxDecoration(
                        color: Colors.amber.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: Colors.amber.shade300),
                      ),
                      child: const Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(Icons.workspace_premium_rounded, color: Colors.amber, size: 20),
                          SizedBox(width: 8),
                          Text(
                            '👑 Pro Subscriber Active — Unlimited AI',
                            style: TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 13,
                              color: Colors.amber,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ],
              ),
      ),
    );
  }

  Widget _buildPieCard({
    required String title,
    required int used,
    required int limit,
    required String remainingText,
    required Color accentColor,
    required Color trackColor,
    required String subtitle,
    required String note,
    required bool isUnlimited,
    required AppThemeColors colors,
    required bool isDark,
  }) {
    // The colored part shows the remaining quota. When user uses it, it decreases and shows track background.
    final int remaining = isUnlimited ? limit : (limit - used).clamp(0, limit);
    final double fraction = isUnlimited
        ? 1.0
        : (limit > 0 ? (remaining / limit).clamp(0.0, 1.0) : 0.0);

    return Container(
      padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 10),
      decoration: BoxDecoration(
        color: isDark ? Colors.grey[900] : Colors.grey[50],
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: accentColor.withValues(alpha: 0.22)),
      ),
      child: Column(
        children: [
          // Donut Pie Chart with Centered Value
          SizedBox(
            width: 76,
            height: 76,
            child: Stack(
              alignment: Alignment.center,
              children: [
                CustomPaint(
                  size: const Size(76, 76),
                  painter: _DonutPiePainter(
                    fraction: fraction,
                    accentColor: accentColor,
                    trackColor: trackColor,
                    strokeWidth: 7.0,
                  ),
                ),
                Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      remainingText,
                      style: TextStyle(
                        fontSize: remainingText == '∞' ? 24 : 17,
                        fontWeight: FontWeight.w900,
                        color: colors.onSurface,
                        height: 1.0,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      isUnlimited ? 'tier' : 'left',
                      style: TextStyle(
                        fontSize: 9.5,
                        fontWeight: FontWeight.w600,
                        color: colors.onSurfaceVariant,
                        height: 1.0,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          // Title
          Text(
            title,
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w800,
              color: colors.onSurface,
            ),
          ),
          const SizedBox(height: 2),
          // Subtitle (Used count)
          Text(
            subtitle,
            style: TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w600,
              color: accentColor,
            ),
          ),
          const SizedBox(height: 2),
          // Reset note
          Text(
            note,
            style: TextStyle(
              fontSize: 10,
              color: colors.onSurfaceVariant.withValues(alpha: 0.8),
            ),
          ),
        ],
      ),
    );
  }
}

class _DonutPiePainter extends CustomPainter {
  final double fraction;
  final Color accentColor;
  final Color trackColor;
  final double strokeWidth;

  const _DonutPiePainter({
    required this.fraction,
    required this.accentColor,
    required this.trackColor,
    required this.strokeWidth,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = (size.width - strokeWidth) / 2;

    // Background track ring
    final trackPaint = Paint()
      ..color = trackColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth
      ..strokeCap = StrokeCap.round;
    canvas.drawCircle(center, radius, trackPaint);

    // Active progress arc
    if (fraction > 0) {
      final activePaint = Paint()
        ..color = accentColor
        ..style = PaintingStyle.stroke
        ..strokeWidth = strokeWidth
        ..strokeCap = StrokeCap.round;

      // Start at top (-pi / 2)
      const startAngle = -math.pi / 2;
      final sweepAngle = 2 * math.pi * fraction;
      canvas.drawArc(
        Rect.fromCircle(center: center, radius: radius),
        startAngle,
        sweepAngle,
        false,
        activePaint,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _DonutPiePainter oldDelegate) {
    return oldDelegate.fraction != fraction ||
        oldDelegate.accentColor != accentColor ||
        oldDelegate.trackColor != trackColor;
  }
}
