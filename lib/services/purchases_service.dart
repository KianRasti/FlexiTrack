import 'dart:io';
import 'package:flutter/material.dart';
import 'package:purchases_flutter/purchases_flutter.dart';
import 'package:purchases_ui_flutter/purchases_ui_flutter.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:provider/provider.dart';
import '../providers/app_state.dart';
import '../screens/login_screen.dart';

class PurchasesService {
  static Future<void> init() async {
    try {
      await Purchases.setLogLevel(LogLevel.debug);
      
      // Configure RevenueCat using your Public SDK key
      if (Platform.isIOS) {
        await Purchases.configure(PurchasesConfiguration('test_lmJUJhyaIYDgqhvUJsMrpFVSyQi'));
      } else if (Platform.isAndroid) {
        await Purchases.configure(PurchasesConfiguration('test_lmJUJhyaIYDgqhvUJsMrpFVSyQi'));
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

Future<void> attemptProAction(BuildContext context, VoidCallback onSuccess) async {
  final appState = Provider.of<AppState>(context, listen: false);

  if (appState.isPro) {
    // They are already Pro, just run the feature!
    onSuccess();
    return;
  }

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

  try {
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
    debugPrint("Error showing paywall: $e");
  }
}

Future<void> handleProFeature(BuildContext context, VoidCallback onSuccess) =>
    attemptProAction(context, onSuccess);
