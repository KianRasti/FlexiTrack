import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../services/database_service.dart';
import '../utils/theme.dart';

class PrivacyPolicyScreen extends StatelessWidget {
  final bool isInitialSetup;
  const PrivacyPolicyScreen({Key? key, this.isInitialSetup = true}) : super(key: key);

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
                  '''TERMS OF SERVICE: FLEXITRACK
Last Updated: March 27, 2026

Welcome to FlexiTrack. By installing and using this application, you agree to be bound by the following terms. If you do not agree, please uninstall the application immediately.

1. DESCRIPTION OF SERVICE
FlexiTrack is an AI-powered data tracking and analysis tool designed to help users organize and monitor various aspects of their lives. The service includes local data storage, AI-generated tracker schemas, and data insights provided via third-party AI models.

2. THE "AI" DISCLAIMER (CRITICAL)
Not Professional Advice: FlexiTrack provides automated insights based on the data you input. These insights are for informational and entertainment purposes only.

Medical/Financial Warning: FlexiTrack is NOT a medical, financial, or legal advisor. Never disregard professional advice or delay seeking it because of something you have read in an AI-generated analysis within this app.

Accuracy: AI models can "hallucinate" or provide incorrect data. FlexiTrack does not guarantee the accuracy, completeness, or usefulness of any AI-generated insights.

3. USER ACCOUNTS & DATA
Local-First: You acknowledge that your data is stored locally on your device. FlexiTrack is not responsible for data loss due to device damage, theft, or app uninstallation.

Anonymous Analytics: You agree that the app may collect anonymous, non-identifiable usage data (such as feature engagement counts and app health signals) to improve the service.

Waitlist: Joining the "Founding Members" waitlist does not guarantee immediate access to premium features.

4. SUBSCRIPTIONS & MONETIZATION
Tiered Access: Free-tier users can create up to 7 active trackers. Access to unlimited trackers, advanced AI analysis, cloud sync, and premium features requires an active FlexiTrack Pro subscription.

Ads: Free-tier users may be offered the option to view "Rewarded Ads." These ads are provided by third-party networks, and FlexiTrack is not responsible for their content.

Refunds: All financial transactions are handled via the Apple App Store or Google Play Store. Refund requests must be directed to the respective store's support system.

5. INTELLECTUAL PROPERTY
The FlexiTrack name, logo (Modular F/T), and app source code are the exclusive property of KITECH. You may not reverse-engineer, decompile, or attempt to extract the source code of the app.

6. LIMITATION OF LIABILITY
To the maximum extent permitted by law, KITECH and its developers shall not be liable for any indirect, incidental, or consequential damages resulting from your use of the app, including but not limited to data loss, financial loss, or incorrect AI-driven conclusions.

7. GOVERNING LAW
These terms are governed by the laws of your jurisdiction. Any disputes will be settled in the appropriate courts of said jurisdiction.''',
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
