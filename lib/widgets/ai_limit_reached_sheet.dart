import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../services/ad_service.dart';
import '../services/ai_quota_service.dart';
import '../services/purchases_service.dart';
import '../utils/theme.dart';
import '../widgets/flexi_error_ui.dart';

class AiLimitReachedSheet extends StatefulWidget {
  final bool isMonthly;
  final VoidCallback onAdUnlocked;
  final VoidCallback onUpgradeSuccess;

  const AiLimitReachedSheet({
    super.key,
    this.isMonthly = false,
    required this.onAdUnlocked,
    required this.onUpgradeSuccess,
  });

  static Future<void> show({
    required BuildContext context,
    bool isMonthly = false,
    required VoidCallback onAdUnlocked,
    required VoidCallback onUpgradeSuccess,
  }) {
    return showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => AiLimitReachedSheet(
        isMonthly: isMonthly,
        onAdUnlocked: onAdUnlocked,
        onUpgradeSuccess: onUpgradeSuccess,
      ),
    );
  }

  @override
  State<AiLimitReachedSheet> createState() => _AiLimitReachedSheetState();
}

class _AiLimitReachedSheetState extends State<AiLimitReachedSheet> {
  bool _isLoadingAd = false;
  bool _canWatchAd = true;

  @override
  void initState() {
    super.initState();
    _checkAdEligibility();
  }

  Future<void> _checkAdEligibility() async {
    final eligible = await AiQuotaService.instance.canWatchRewardAd();
    if (mounted) {
      setState(() => _canWatchAd = eligible);
    }
  }

  Future<void> _handleWatchAd() async {
    HapticFeedback.mediumImpact();
    setState(() => _isLoadingAd = true);

    final bool adSuccess = await AdService.instance.showRewardedAd(
      onRewardEarned: () async {
        await AiQuotaService.instance.creditRewardedAdMessages(bonus: 10);
        if (mounted) {
          Navigator.pop(context);
          FlexiUI.showSnackBar(
            context,
            message: '🎉 +10 AI Messages unlocked! Keep chatting with Felix.',
            icon: Icons.bolt_rounded,
            backgroundColor: Colors.teal[800],
          );
          widget.onAdUnlocked();
        }
      },
      onFailed: () {
        if (mounted) {
          setState(() => _isLoadingAd = false);
          FlexiUI.showSnackBar(
            context,
            message: 'No video ad ready right now. Please try again shortly or upgrade to Pro.',
            icon: Icons.info_outline,
            backgroundColor: Colors.orange[800],
          );
        }
      },
    );

    if (!adSuccess && mounted) {
      setState(() => _isLoadingAd = false);
    }
  }

  void _handleUpgradePro() {
    HapticFeedback.heavyImpact();
    Navigator.pop(context);
    attemptProAction(context, widget.onUpgradeSuccess);
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).extension<AppThemeColors>()!;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Container(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 28),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF1E1E2C) : Colors.white,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.3),
            blurRadius: 20,
            offset: const Offset(0, -4),
          ),
        ],
      ),
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Drag handle
            Center(
              child: Container(
                width: 40,
                height: 4,
                margin: const EdgeInsets.only(bottom: 16),
                decoration: BoxDecoration(
                  color: colors.onSurfaceVariant.withValues(alpha: 0.3),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),

            // Header Icon & Title
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: Colors.amber.withValues(alpha: 0.15),
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(
                    Icons.bolt_rounded,
                    color: Colors.amber,
                    size: 26,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        widget.isMonthly
                            ? 'Monthly AI Quota Reached'
                            : 'Daily AI Limit Reached',
                        style: TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.w900,
                          color: colors.onSurface,
                          letterSpacing: -0.3,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        widget.isMonthly
                            ? 'You\'ve completed 60 free turns this month.'
                            : 'You\'ve used your 12 free messages for today.',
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
                  onPressed: () => Navigator.pop(context),
                  color: colors.onSurfaceVariant,
                ),
              ],
            ),
            const SizedBox(height: 16),

            // Information Pill
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: isDark ? Colors.grey[900] : Colors.grey[100],
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: colors.primary.withValues(alpha: 0.15)),
              ),
              child: Row(
                children: [
                  Icon(Icons.schedule_rounded, size: 18, color: colors.primary),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      widget.isMonthly
                          ? 'Monthly quota automatically resets on the 1st of next month.'
                          : 'Your daily quota automatically resets tomorrow at midnight.',
                      style: TextStyle(
                        fontSize: 12,
                        color: colors.onSurface,
                        height: 1.3,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 18),

            // Option 1: Rewarded Ad (+10 Messages)
            ElevatedButton(
              onPressed: (_isLoadingAd || !_canWatchAd) ? null : _handleWatchAd,
              style: ElevatedButton.styleFrom(
                backgroundColor: colors.primary,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(vertical: 14),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                elevation: 1,
              ),
              child: _isLoadingAd
                  ? const SizedBox(
                      height: 20,
                      width: 20,
                      child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                    )
                  : Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        const Icon(Icons.play_circle_fill_rounded, size: 20),
                        const SizedBox(width: 8),
                        Text(
                          _canWatchAd
                              ? 'Watch Short Video (+10 Messages)'
                              : 'Ad Limit Reached (Cooldown Active)',
                          style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
                        ),
                      ],
                    ),
            ),
            const SizedBox(height: 10),

            // Option 2: Upgrade to Pro (RevenueCat Paywall)
            OutlinedButton(
              onPressed: _handleUpgradePro,
              style: OutlinedButton.styleFrom(
                foregroundColor: Colors.amber[700],
                side: BorderSide(color: Colors.amber.shade400, width: 1.5),
                padding: const EdgeInsets.symmetric(vertical: 14),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
              ),
              child: const Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.workspace_premium_rounded, size: 20, color: Colors.amber),
                  SizedBox(width: 8),
                  Text(
                    'Upgrade to Pro — Unlimited & Gemini 4 Hydrogen',
                    style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13.5),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
