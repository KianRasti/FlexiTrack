import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../providers/app_state.dart';
import '../utils/theme.dart';
import 'login_screen.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../widgets/flexi_error_ui.dart';
import '../services/sync_engine.dart';
import '../services/telemetry_service.dart';
import '../utils/error_mapper.dart';

class SubscriptionPage extends StatelessWidget {
  final String featureName;

  const SubscriptionPage({Key? key, this.featureName = 'Pro'})
    : super(key: key);

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).extension<AppThemeColors>()!;
    final appState = context.watch<AppState>();
    return Scaffold(
      appBar: AppBar(title: const Text('FlexiTrack Pro'), elevation: 0),
      body: SingleChildScrollView(
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 40),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Icon(Icons.auto_awesome, size: 80, color: colors.primary),
              const SizedBox(height: 24),
              const Text(
                'Unlock the Full Power of FlexiTrack',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 28, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 16),
              const Text(
                'Get unlimited AI analysis, cloud sync across all devices, and advanced data insights.',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 16, color: Colors.grey),
              ),
              const SizedBox(height: 40),
              _buildFeatureRow(context, Icons.inventory_2_rounded, 'Unlimited Trackers', 'Create as many custom metric & habit trackers as you need without ad limits.'),
              _buildFeatureRow(context, Icons.psychology_rounded, 'Unlimited AI Insights', 'Instant multi-tracker correlation reports with zero ad delays or caps.'),
              _buildFeatureRow(context, Icons.cloud_done_rounded, 'Encrypted Cloud Sync', 'Seamless bi-directional sync across all your devices via Supabase.'),
              _buildFeatureRow(context, Icons.block_rounded, 'Zero Ad Interruptions', 'Enjoy a pure, completely ad-free experience across the entire app.'),
              _buildFeatureRow(context, Icons.palette_rounded, 'All Themes & Visuals', 'Full access to all aesthetics including Blossom Pink 🌸 animations.'),
              _buildFeatureRow(context, Icons.auto_awesome_rounded, 'Priority AI Generation', 'Instant tracker schema generation and priority trend audits.'),
              const SizedBox(height: 48),
              if (appState.isPro)
                Column(
                  children: [
                    const Icon(Icons.verified, color: Colors.green, size: 48),
                    const SizedBox(height: 16),
                    const Text(
                      'You are a Pro Member!',
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 18,
                        color: Colors.green,
                      ),
                    ),
                    const SizedBox(height: 24),
                    ElevatedButton(
                      onPressed: () => Navigator.pop(context),
                      child: const Text('Back to App'),
                    ),
                  ],
                )
              else ...[
                Container(
                  padding: const EdgeInsets.all(20),
                  decoration: BoxDecoration(
                    color: colors.primary.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: colors.primary.withValues(alpha: 0.3)),
                  ),
                  child: Column(
                    children: [
                      const Text(
                        'Monthly Subscription',
                        style: TextStyle(fontSize: 14, fontWeight: FontWeight.w500),
                      ),
                      const SizedBox(height: 8),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        crossAxisAlignment: CrossAxisAlignment.baseline,
                        textBaseline: TextBaseline.alphabetic,
                        children: [
                          Text(
                            '\$7.99',
                            style: TextStyle(
                              fontSize: 36,
                              fontWeight: FontWeight.bold,
                              color: colors.primary,
                            ),
                          ),
                          const Text(
                            '/mo',
                            style: TextStyle(fontSize: 16, color: Colors.grey),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 24),
                ElevatedButton(
                  onPressed: () => _handleUpgrade(context, appState),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: colors.primary,
                    padding: const EdgeInsets.symmetric(vertical: 18),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16),
                    ),
                  ),
                  child: const Text(
                    'Upgrade to Pro Now',
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                      color: Colors.white,
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                const Text(
                  'Cancel anytime. Your local data will be migrated to the cloud.',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 12, color: Colors.grey),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildFeatureRow(BuildContext context, IconData icon, String title, String desc) {
    final colors = Theme.of(context).extension<AppThemeColors>()!;
    return Padding(
      padding: const EdgeInsets.only(bottom: 24.0),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: colors.primary.withValues(alpha: 0.1),
              shape: BoxShape.circle,
            ),
            child: Icon(icon, color: colors.primary, size: 20),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                const SizedBox(height: 2),
                Text(desc, style: const TextStyle(fontSize: 13, color: Colors.grey)),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _handleUpgrade(BuildContext context, AppState appState) async {
    await TelemetryService().logEvent('pro_upgrade_clicked');
    final client = Supabase.instance.client;
    if (client.auth.currentUser == null || client.auth.currentUser!.isAnonymous) {
      if (!context.mounted) return;
      final proceed = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Account Required'),
          content: const Text('To sync your data securely to the cloud, you must create a formal account first.'),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
            ElevatedButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Create Account'),
            ),
          ],
        ),
      );

      if (proceed == true && context.mounted) {
        Navigator.push(context, MaterialPageRoute(builder: (_) => const LoginScreen()));
      }
      return;
    }

    // 1. Show un-dismissible loading overlay
    if (!context.mounted) return;
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => PopScope(
        canPop: false,
        child: Dialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 40, horizontal: 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const CircularProgressIndicator(),
                const SizedBox(height: 24),
                const Text(
                  'Finalizing Subscription...',
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18),
                ),
                const SizedBox(height: 8),
                const Text(
                  'Migrating your local data to the cloud securely. This may take a moment.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: Colors.grey),
                ),
              ],
            ),
          ),
        ),
      ),
    );

    try {
      // 2. Update Supabase profile
      final userId = client.auth.currentUser!.id;
      await client.from('profiles').update({'is_pro': true}).eq('id', userId);

      // 3. Trigger manual sync to ensure it happens BEFORE closing the dialog
      final syncEngine = SyncEngine();
      final syncSuccess = await syncEngine.executeUpgrade(userId);

      // 4. Refresh AppState
      await appState.fetchUserProfile(userId);

      if (context.mounted) {
        Navigator.pop(context); // Close loading
        
        if (syncSuccess) {
           ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Welcome to Pro! Data sync complete.'),
              backgroundColor: Colors.green,
            ),
          );
        } else {
          FlexiUI.showErrorSnackBar(context, message: 'Subscription active, but initial sync failed. Retrying in background.');
        }
      }
    } catch (e) {
      if (context.mounted) {
        Navigator.pop(context); // Close loading
        FlexiUI.showErrorSnackBar(context, message: 'Upgrade failed: ${ErrorMapper.map(e)}');
      }
    }
  }
}
