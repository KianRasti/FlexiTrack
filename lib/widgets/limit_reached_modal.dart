import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../providers/app_state.dart';
import '../utils/theme.dart';
import '../services/ad_service.dart';
import '../screens/subscription_page.dart';

class LimitReachedModal extends StatelessWidget {
  final String headline;
  final String body;
  final String primaryButtonText;
  final String secondaryButtonText;
  final String tertiaryButtonText;
  final VoidCallback onPrimary;
  final VoidCallback onSecondary;
  final VoidCallback onTertiary;

  const LimitReachedModal({
    super.key,
    required this.headline,
    required this.body,
    required this.primaryButtonText,
    required this.secondaryButtonText,
    required this.tertiaryButtonText,
    required this.onPrimary,
    required this.onSecondary,
    required this.onTertiary,
  });

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).extension<AppThemeColors>()!;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Container(
      padding: EdgeInsets.only(
        bottom: MediaQuery.of(context).viewInsets.bottom + 24,
        left: 24,
        right: 24,
        top: 32,
      ),
      decoration: BoxDecoration(
        color: isDark ? colors.surfaceContainerLowest : Colors.white,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            headline,
            style: const TextStyle(fontSize: 24, fontWeight: FontWeight.bold),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 16),
          Text(
            body,
            style: TextStyle(
              fontSize: 16,
              color: isDark ? Colors.grey[300] : Colors.grey[700],
            ),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 32),
          ElevatedButton(
            onPressed: onPrimary,
            style: ElevatedButton.styleFrom(
              backgroundColor: colors.primary,
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(vertical: 16),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            child: Text(
              primaryButtonText,
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
            ),
          ),
          const SizedBox(height: 12),
          OutlinedButton(
            onPressed: onSecondary,
            style: OutlinedButton.styleFrom(
              foregroundColor: isDark ? Colors.white : Colors.black87,
              side: BorderSide(
                color: isDark ? Colors.grey[700]! : Colors.grey[300]!,
              ),
              padding: const EdgeInsets.symmetric(vertical: 16),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const Icon(Icons.play_circle_outline, size: 20),
                const SizedBox(width: 8),
                Text(
                  secondaryButtonText,
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          TextButton(
            onPressed: onTertiary,
            style: TextButton.styleFrom(
              foregroundColor: Colors.grey,
              padding: const EdgeInsets.symmetric(vertical: 16),
            ),
            child: Text(
              tertiaryButtonText,
              style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w500),
            ),
          ),
          const SizedBox(height: 8),
        ],
      ),
    );
  }
}

// Helper functions to show the specific modals

void showWaitlistInnerCircleModal(BuildContext context) {
  final colors = Theme.of(context).extension<AppThemeColors>()!;
  // We reuse the existing modal from profile_screen but with updated copy.
  // We should actually move that entire modal logic here or abstract the email collection
  // For now, let's create a generic email collection bottom sheet
  showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (ctx) => _EmailWaitlistBottomSheet(),
  );
}

class _EmailWaitlistBottomSheet extends StatefulWidget {
  @override
  __EmailWaitlistBottomSheetState createState() =>
      __EmailWaitlistBottomSheetState();
}

class __EmailWaitlistBottomSheetState extends State<_EmailWaitlistBottomSheet> {
  final emailController = TextEditingController();
  bool isSubmitting = false;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).extension<AppThemeColors>()!;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Container(
      padding: EdgeInsets.only(
        bottom: MediaQuery.of(context).viewInsets.bottom + 24,
        left: 24,
        right: 24,
        top: 24,
      ),
      decoration: BoxDecoration(
        color: isDark ? colors.surfaceContainerLowest : Colors.white,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text(
                'Join Founding Members',
                style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
              ),
              IconButton(
                icon: const Icon(Icons.close),
                onPressed: () => Navigator.pop(context),
              ),
            ],
          ),
          const SizedBox(height: 16),
          const Text(
            'Unlock cloud sync, unlimited trackers, and deep AI insights. Enter your email to secure your spot.',
            style: TextStyle(fontSize: 14, fontWeight: FontWeight.w500),
          ),
          const SizedBox(height: 24),
          TextField(
            controller: emailController,
            keyboardType: TextInputType.emailAddress,
            decoration: InputDecoration(
              hintText: 'Enter your email',
              prefixIcon: const Icon(Icons.email),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
              ),
              filled: true,
              fillColor: isDark ? Colors.grey[800] : Colors.grey[50],
            ),
          ),
          const SizedBox(height: 24),
          SizedBox(
            width: double.infinity,
            child: ElevatedButton(
              onPressed: isSubmitting
                  ? null
                  : () async {
                      final email = emailController.text.trim();
                      if (email.isEmpty || !email.contains('@')) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                            content: Text('Please enter a valid email.'),
                          ),
                        );
                        return;
                      }

                      setState(() => isSubmitting = true);

                      // Finalizing waitlist signup using the centralized appState method
                      if (mounted) {
                        await context.read<AppState>().joinWaitlist(
                          email,
                          'pro',
                        );
                      }

                      if (mounted) {
                        Navigator.pop(context);

                        // Show the inner circle success dialog
                        showDialog(
                          context: context,
                          builder: (ctx) => AlertDialog(
                            title: const Text('You\'re in the inner circle.'),
                            content: Text(
                              "You've officially secured your spot as a KITECH FlexiTrack Founding Member. We’ve flagged your UUID for a 3-Month Royalty Reward once the Pro version drops. Keep tracking—your data is preparing for its upgrade.",
                            ),
                            actions: [
                              TextButton(
                                onPressed: () => Navigator.pop(ctx),
                                child: const Text('Awesome'),
                              ),
                            ],
                          ),
                        );
                      }
                    },
              style: ElevatedButton.styleFrom(
                backgroundColor: colors.primary,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(vertical: 16),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              child: isSubmitting
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        valueColor: AlwaysStoppedAnimation<Color>(Colors.white),
                      ),
                    )
                  : const Text(
                      'Join Waitlist',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
            ),
          ),
        ],
      ),
    );
  }
}

void showTrackerLimitModal(BuildContext context) {
  // Telemetry: Limit Reached
  context.read<AppState>().incrementTrackerLimitReached();

  showModalBottomSheet(
    context: context,
    backgroundColor: Colors.transparent,
    builder: (ctx) => LimitReachedModal(
      headline: 'Tracking Limit Reached',
      body:
          "You've reached the free limit of 3 active trackers. Upgrade to Pro for unlimited trackers and cloud sync.",
      primaryButtonText: r'Upgrade to Pro ($7.99/mo)',
      secondaryButtonText: 'Watch Ad for +1 Slot',
      tertiaryButtonText: 'Manage existing trackers',
      onPrimary: () {
        Navigator.pop(ctx);
        Navigator.push(
          context,
          MaterialPageRoute(
            builder: (c) =>
                const SubscriptionPage(featureName: 'Unlimited Trackers'),
          ),
        );
      },
      onSecondary: () async {
        AdService.instance.showRewardedAd(
          onRewardEarned: () {
            final state = context.read<AppState>();
            state.grantBonusTracker();
            state.logAdWatched('extra_tracker_slot');
            Navigator.pop(ctx);
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(
                content: Text('Reward earned! You have 1 extra slot.'),
                backgroundColor: Colors.green,
              ),
            );
          },
          onFailed: () {
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(
                content: Text('No ads available right now. Please try again later.'),
                backgroundColor: Colors.orange,
              ),
            );
          },
        );
      },
      onTertiary: () {
        // Telemetry: Abandoned
        context.read<AppState>().incrementAbandonedAtLimit();
        Navigator.pop(ctx);
        // Assuming they go back to the MainLayout/TrackerList
        Navigator.popUntil(context, (route) => route.isFirst);
      },
    ),
  );
}

void showAnalysisLimitModal(BuildContext context) {
  // Telemetry: Limit Reached
  context.read<AppState>().incrementAnalysisLimitReached();

  showModalBottomSheet(
    context: context,
    backgroundColor: Colors.transparent,
    builder: (ctx) => LimitReachedModal(
      headline: 'Monthly Analysis Limit',
      body:
          "You've used your 4 free monthly analyses. Watch an ad to unlock one more, or upgrade to Pro for unlimited insights.",
      primaryButtonText: r'Upgrade to Pro ($7.99/mo)',
      secondaryButtonText: 'Watch Ad for 1 Analysis',
      tertiaryButtonText: 'Back to Logs',
      onPrimary: () {
        Navigator.pop(ctx);
        Navigator.push(
          context,
          MaterialPageRoute(
            builder: (c) =>
                const SubscriptionPage(featureName: 'Unlimited AI Analyses'),
          ),
        );
      },
      onSecondary: () async {
        AdService.instance.showRewardedAd(
          onRewardEarned: () {
            final state = context.read<AppState>();
            state.grantBonusAnalysis();
            state.logAdWatched('ai_analysis_bypass');
            Navigator.pop(ctx);
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(
                content: Text('Reward earned! Cooldown bypassed.'),
                backgroundColor: Colors.green,
              ),
            );
          },
          onFailed: () {
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(
                content: Text('No ads available right now. Please try again later.'),
                backgroundColor: Colors.orange,
              ),
            );
          },
        );
      },
      onTertiary: () {
        // Telemetry: Abandoned
        context.read<AppState>().incrementAbandonedAtLimit();
        Navigator.pop(ctx);
      },
    ),
  );
}

void showRoutineLimitModal(BuildContext context, VoidCallback onAdSuccess) {
  showModalBottomSheet(
    context: context,
    backgroundColor: Colors.transparent,
    builder: (ctx) => LimitReachedModal(
      headline: 'Schedule Limit Reached',
      body:
          "You get 2 free routine generations per tracker. Watch an ad to unlock one more generation for this tracker.",
      primaryButtonText: r'Upgrade to Pro ($7.99/mo)',
      secondaryButtonText: 'Watch Ad to Unlock',
      tertiaryButtonText: 'Cancel',
      onPrimary: () {
        Navigator.pop(ctx);
        Navigator.push(
          context,
          MaterialPageRoute(
            builder: (c) => const SubscriptionPage(featureName: 'Unlimited Routines'),
          ),
        );
      },
      onSecondary: () async {
        AdService.instance.showRewardedAd(
          onRewardEarned: () {
            Navigator.pop(ctx);
            onAdSuccess();
          },
          onFailed: () {
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(
                content: Text('No ads available right now.'),
                backgroundColor: Colors.orange,
              ),
            );
          },
        );
      },
      onTertiary: () => Navigator.pop(ctx),
    ),
  );
}

