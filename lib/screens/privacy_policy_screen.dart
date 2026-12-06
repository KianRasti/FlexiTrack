import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../utils/theme.dart';

class PrivacyPolicyScreen extends StatelessWidget {
  final bool isInitialSetup;
  const PrivacyPolicyScreen({super.key, this.isInitialSetup = true});

  Future<void> _accept(BuildContext context) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('legal_accepted', true);
    if (context.mounted) {
      Navigator.of(context).pop();
    }
  }

  void _decline() {
    SystemChannels.platform.invokeMethod('SystemNavigator.pop');
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).extension<AppThemeColors>()!;
    return PopScope(
      canPop: !isInitialSetup, // Prevent dismissing with back button ONLY during setup
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Legal & Privacy'),
          automaticallyImplyLeading: !isInitialSetup,
          centerTitle: true,
        ),
        body: Column(
          children: [
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(24.0),
                child: const Text(
                  '''TERMS OF SERVICE & PRIVACY POLICY: FLEXITRACK
Last Updated: June 2026

Welcome to FlexiTrack. By installing and using this application, you agree to be bound by the following terms. If you do not agree, please uninstall the application immediately.

1. DESCRIPTION OF SERVICE
FlexiTrack is an AI-powered data tracking and personal analytics tool designed to help users organize and monitor habits, metrics, and goals. The service includes local SQLite data storage, cloud synchronization, AI-generated tracker schemas, and correlation insights.

2. DATA PRIVACY, ENCRYPTION & SECURITY
• Encryption in Transit: All network communications between FlexiTrack and cloud services (Supabase, RevenueCat, AI APIs) are strictly encrypted in transit using industry-standard HTTPS / TLS 1.3 encryption.
• Local Storage: Local database records and tokens are stored within protected, isolated application sandbox directories on your device.
• No Data Selling: FlexiTrack does not sell, rent, or trade your personal tracking entries, notes, or habits to any third-party advertisers or data brokers.
• Account & Data Deletion: You maintain full sovereignty over your data. You may permanently delete your user account, cloud profile, and all associated tracking data at any time directly within the application under Settings > "Delete Account & Wipe Data".

3. THE "AI" DISCLAIMER (CRITICAL)
• Not Professional Advice: FlexiTrack provides automated insights and correlation summaries for informational and self-reflection purposes only.
• Medical/Financial Warning: FlexiTrack is NOT a medical, financial, or legal advisor. Never disregard professional advice or delay seeking it because of something read in an AI-generated analysis.
• Accuracy: AI models can produce unintended inaccuracies. FlexiTrack makes no warranty regarding the complete accuracy of AI-generated insights.

4. SUBSCRIPTIONS & MONETIZATION
• Free Tier: Every user gets UNLIMITED custom trackers, local-first tracking, cloud sync when signed in, and rewards. There is no cap on the number of trackers you can create.
• Pro Tier: An active FlexiTrack Pro subscription adds an ad-free experience, image analysis in the AI copilot (sending photos for analysis), and instant AI report generation.
• In-App Billing: All subscriptions and in-app transactions are handled natively through the Google Play Store or Apple App Store.

5. INTELLECTUAL PROPERTY & LIABILITY
The FlexiTrack trademark, logo, and application assets are the property of KITECH. To the maximum extent permitted by law, KITECH shall not be liable for indirect or consequential damages arising from the use of the Service.''',
                  style: TextStyle(fontSize: 14, height: 1.5),
                ),
              ),
            ),
            if (isInitialSetup)
              Container(
              padding: const EdgeInsets.all(24),
              decoration: BoxDecoration(
                color: Theme.of(context).cardColor,
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.05),
                    offset: const Offset(0, -4),
                    blurRadius: 10,
                  ),
                ],
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Text(
                    'You must accept the terms to continue using FlexiTrack.',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 12, color: Colors.grey),
                  ),
                  const SizedBox(height: 16),
                  ElevatedButton(
                    onPressed: () => _accept(context),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: colors.primary,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 16),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    child: const Text(
                      'I Agree',
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 16,
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextButton(
                    onPressed: _decline,
                    style: TextButton.styleFrom(foregroundColor: Colors.red),
                    child: const Text('Decline (Close App)'),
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
