import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:purchases_flutter/purchases_flutter.dart';
import 'package:purchases_ui_flutter/purchases_ui_flutter.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:provider/provider.dart';
import '../providers/app_state.dart';
import '../screens/login_screen.dart';
import '../utils/theme.dart';
import '../env/env.dart';

class PurchasesService {
  static Future<void> init() async {
    try {
      if (kDebugMode) {
        await Purchases.setLogLevel(LogLevel.debug);
      }
      
      // Configure RevenueCat using your Public SDK key
      if (Platform.isIOS) {
        await Purchases.configure(PurchasesConfiguration(Env.revenueCatIosKey));
      } else if (Platform.isAndroid) {
        await Purchases.configure(PurchasesConfiguration(Env.revenueCatAndroidKey));
      }

      // Bind the RevenueCat user to the Supabase User ID if already authenticated
      final user = Supabase.instance.client.auth.currentUser;
      if (user != null) {
        await Purchases.logIn(user.id);
      }
    } catch (e) {
      debugPrint("Error initializing RevenueCat: $e");
    }
  }

  static Future<void> bindUser(String userId) async {
    try {
      await Purchases.logIn(userId);
    } catch (e) {
      debugPrint("Error logging into RevenueCat: $e");
    }
  }

  static Future<void> unbindUser() async {
    try {
      await Purchases.logOut();
    } catch (e) {
      debugPrint("Error logging out of RevenueCat: $e");
    }
  }
}

Future<void> _executePaywallPresentation(BuildContext context, VoidCallback onSuccess) async {
  try {
    // Check if offerings are configured and loaded successfully from the network
    final offerings = await Purchases.getOfferings();
    if (offerings.all.isEmpty || offerings.current == null) {
      throw Exception("No offerings configured or available in RevenueCat");
    }

    // This tells the RevenueCat UI package to fetch your dashboard design and show it natively
    final paywallResult = await RevenueCatUI.presentPaywallIfNeeded("pro_tier");

    // Check if the user successfully completed a test purchase in the sandbox or is already Pro
    if (paywallResult == PaywallResult.purchased || 
        paywallResult == PaywallResult.restored ||
        paywallResult == PaywallResult.notPresented) {
      
      // Update your local state immediately
      if (context.mounted) {
        Provider.of<AppState>(context, listen: false).toggleProStatus(true);
      }
      
      // Run the feature they originally tapped
      onSuccess();
      
    } else {
      debugPrint("User closed the paywall without subscribing.");
    }
  } catch (e) {
    debugPrint("Error showing RevenueCat paywall: $e");
    if (!context.mounted) return;
    
    // Show error dialog to the user explaining that the paywall could not be loaded
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Store Connection Failed'),
        content: Text(
          'We were unable to open the premium subscription page. Please check your internet connection or try again later.\n\nDetails: ${e.toString()}',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('OK'),
          ),
        ],
      ),
    );
  }
}

Future<void> _ensureAuthAndPresentPaywall(BuildContext context, VoidCallback onSuccess) async {
  // Ensure user is signed in (not anonymous or null)
  final currentUser = Supabase.instance.client.auth.currentUser;
  final isAnonymous = currentUser == null || currentUser.isAnonymous;

  if (isAnonymous) {
    if (!context.mounted) return;
    
    final proceed = await showDialog<bool>(
      context: context,
      barrierDismissible: true,
      builder: (ctx) => AlertDialog(
        title: const Text('Account Required'),
        content: const Text(
          'To unlock Pro features and sync your data securely, you must sign in or create an account first.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Sign In / Register'),
          ),
        ],
      ),
    );

    if (proceed == true && context.mounted) {
      await Navigator.push(
        context,
        MaterialPageRoute(builder: (_) => const LoginScreen()),
      );

      // Recheck status after returning
      final updatedUser = Supabase.instance.client.auth.currentUser;
      final stillAnonymous = updatedUser == null || updatedUser.isAnonymous;
      if (stillAnonymous) {
        // User didn't log in successfully
        return;
      }
    } else {
      // User cancelled the prompt
      return;
    }
  }

  if (!context.mounted) return;
  await _executePaywallPresentation(context, onSuccess);
}

Future<void> attemptProAction(BuildContext context, VoidCallback onSuccess) async {
  final appState = Provider.of<AppState>(context, listen: false);

  if (appState.isPro) {
    // They are already Pro, just run the feature!
    onSuccess();
    return;
  }

  // Ensure user is signed in first
  final currentUser = Supabase.instance.client.auth.currentUser;
  final isAnonymous = currentUser == null || currentUser.isAnonymous;

  if (isAnonymous) {
    await _ensureAuthAndPresentPaywall(context, onSuccess);
    return;
  }

  // Present a uniform pre-paywall upgrade dialog
  if (!context.mounted) return;
  final colors = Theme.of(context).extension<AppThemeColors>()!;
  final isDark = Theme.of(context).brightness == Brightness.dark;

  final String action = await showDialog<String>(
    context: context,
    builder: (ctx) {
      return AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Row(
          children: [
            Icon(Icons.workspace_premium, color: colors.primary),
            const SizedBox(width: 8),
            const Text('FlexiTrack Pro', style: TextStyle(fontWeight: FontWeight.bold)),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Upgrade to Pro for unlimited trackers, ad-free AI analysis, custom notification pings, and custom avatars.\n\nCloud backup is free for all signed-in users.',
              style: TextStyle(
                color: isDark ? Colors.white : Colors.black87,
                fontSize: 14,
                height: 1.4,
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, 'cancel'),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, 'pro'),
            style: ElevatedButton.styleFrom(
              backgroundColor: colors.primary,
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            ),
            child: const Text('Get Pro', style: TextStyle(fontWeight: FontWeight.bold)),
          ),
        ],
      );
    },
  ) ?? 'cancel';

  if (action == 'pro') {
    if (!context.mounted) return;
    await _ensureAuthAndPresentPaywall(context, onSuccess);
  }
}

Future<void> showPremiumUpgradeDialog({
  required BuildContext context,
  required String title,
  required String body,
  String? limitText,
  String? actionButtonText,
  VoidCallback? onActionPressed,
  required VoidCallback onUpgradeSuccess,
}) async {
  final colors = Theme.of(context).extension<AppThemeColors>()!;
  final isDark = Theme.of(context).brightness == Brightness.dark;

  final String action = await showDialog<String>(
    context: context,
    builder: (ctx) {
      return AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Row(
          children: [
            Icon(Icons.workspace_premium, color: colors.primary),
            const SizedBox(width: 8),
            Text(title, style: const TextStyle(fontWeight: FontWeight.bold)),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              body,
              style: TextStyle(
                color: isDark ? Colors.white : Colors.black87,
                fontSize: 14,
                height: 1.4,
              ),
            ),
            if (limitText != null) ...[
              const SizedBox(height: 12),
              Text(
                limitText,
                style: const TextStyle(
                  fontWeight: FontWeight.bold,
                  color: Colors.grey,
                  fontSize: 12,
                ),
              ),
            ],
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, 'cancel'),
            child: const Text('Cancel'),
          ),
          if (actionButtonText != null && onActionPressed != null)
            TextButton(
              onPressed: () {
                Navigator.pop(ctx, 'action');
                onActionPressed();
              },
              child: Text(
                actionButtonText,
                style: TextStyle(color: colors.primary, fontWeight: FontWeight.bold),
              ),
            ),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, 'pro'),
            style: ElevatedButton.styleFrom(
              backgroundColor: colors.primary,
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            ),
            child: const Text('Get Pro', style: TextStyle(fontWeight: FontWeight.bold)),
          ),
        ],
      );
    },
  ) ?? 'cancel';

  if (action == 'pro') {
    if (!context.mounted) return;
    await _ensureAuthAndPresentPaywall(context, onUpgradeSuccess);
  }
}

Future<void> handleProFeature(BuildContext context, VoidCallback onSuccess) =>
    attemptProAction(context, onSuccess);

