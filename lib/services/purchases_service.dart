import 'dart:io';
import 'dart:developer' as developer;
import 'package:flutter/material.dart';
import 'package:purchases_flutter/purchases_flutter.dart';
import 'package:purchases_ui_flutter/purchases_ui_flutter.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:provider/provider.dart';
import '../providers/app_state.dart';
import '../screens/login_screen.dart';
import '../utils/theme.dart';
import '../env/env.dart';
import 'sync_engine.dart';

class PurchasesService {
  static Future<void> init() async {
    try {
      await Purchases.setLogLevel(LogLevel.debug);
      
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
    invalidatePriceCache();
    try {
      await Purchases.logIn(userId);
    } catch (e) {
      debugPrint("Error logging into RevenueCat: $e");
    }
  }

  static Future<void> unbindUser() async {
    invalidatePriceCache();
    try {
      await Purchases.logOut();
    } catch (e) {
      debugPrint("Error logging out of RevenueCat: $e");
    }
  }

  static String? _cachedProPriceString;

  /// Drops the cached price string. The price is region- and store-account
  /// specific, so a cached value goes stale when the user signs in or out, and
  /// when the store's price or the user's billing region changes mid-session.
  /// Without this the app keeps showing the old currency/amount until restart.
  static void invalidatePriceCache() {
    _cachedProPriceString = null;
  }

  /// Fetches the dynamic localized price from RevenueCat for the user's region / store currency.
  /// Unifies pricing display across the entire app so changes in RevenueCat or Google Play Console
  /// immediately reflect without code updates or hardcoded strings.
  static Future<String> getProPriceString() async {
    if (_cachedProPriceString != null) {
      return _cachedProPriceString!;
    }
    try {
      final offerings = await Purchases.getOfferings();
      final currentOffering = offerings.current;
      if (currentOffering != null) {
        // Try monthly package first
        final monthly = currentOffering.monthly;
        if (monthly != null) {
          final price = monthly.storeProduct.priceString;
          _cachedProPriceString = '$price/mo';
          return _cachedProPriceString!;
        }
        // Try annual package or default package if monthly isn't explicitly configured
        final annual = currentOffering.annual;
        if (annual != null) {
          _cachedProPriceString = '${annual.storeProduct.priceString}/yr';
          return _cachedProPriceString!;
        }
        final available = currentOffering.availablePackages;
        if (available.isNotEmpty) {
          _cachedProPriceString = available.first.storeProduct.priceString;
          return _cachedProPriceString!;
        }
      }
    } catch (e) {
      debugPrint("PurchasesService: Error fetching localized price: $e");
    }
    // Return empty string or generic indicator if store is temporarily offline/unreachable
    return _cachedProPriceString ?? '';
  }

  /// Synchronous getter if price is already cached
  static String? get cachedProPriceString => _cachedProPriceString;
}

Future<void> _executePaywallPresentation(BuildContext context, VoidCallback onSuccess) async {
  try {
    final paywallResult = await RevenueCatUI.presentPaywallIfNeeded("pro");

    // Fetch actual active entitlements from RevenueCat to prevent false-positives
    final customerInfo = await Purchases.getCustomerInfo();
    final isUserPro = customerInfo.entitlements.all["pro"]?.isActive == true;

    if (isUserPro) {
      // A purchase can change the effective price surface (intro offer ends,
      // plan switches), so drop the cached price string.
      PurchasesService.invalidatePriceCache();
      // Update your local state immediately
      if (context.mounted) {
        Provider.of<AppState>(context, listen: false).toggleProStatus(true);
      }
      
      // Sync status to Supabase backend & migrate offline trackers
      if (context.mounted) {
        _syncPurchaseToSupabase(context);
      }

      // Run the feature they originally tapped
      onSuccess();
      
    } else {
      debugPrint("Paywall dismissed or closed without an active subscription. Result: $paywallResult");
    }
  } catch (e) {
    debugPrint("Error showing paywall: $e");
    if (!context.mounted) return;
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Store Connection Failed'),
        content: Text(
          'We were unable to open the premium subscription page. Please check your internet connection or Google Play configuration.\n\nDetails: ${e.toString()}',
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

Future<void> _syncPurchaseToSupabase(BuildContext context) async {
  try {
    final client = Supabase.instance.client;
    final user = client.auth.currentUser;
    if (user != null && !user.isAnonymous) {
      developer.log("PURCHASE: Sync to Supabase - triggering data migration", name: "PurchasesService");

      // We deliberately do NOT write profiles.is_pro from the client.
      // A client cannot verify a purchase, and the column is not client-writable
      // (revoked in migration 011). The RevenueCat webhook is the single source
      // of truth for is_pro because it runs with the service role.

      // Trigger data migration (local offline trackers -> cloud)
      final syncEngine = SyncEngine();
      await syncEngine.executeUpgrade(user.id);
      
      // 3. Re-fetch user profile to sync AppState
      if (context.mounted) {
        await Provider.of<AppState>(context, listen: false).fetchUserProfile(user.id);
      }
      developer.log("PURCHASE: Sync to Supabase complete", name: "PurchasesService");
    }
  } catch (e) {
    debugPrint("Error syncing purchase to Supabase: $e");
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

  // Directly trigger the over-the-air RevenueCat paywall UI
  await _ensureAuthAndPresentPaywall(context, onSuccess);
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

