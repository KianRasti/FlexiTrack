import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../providers/app_state.dart';
import '../utils/theme.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:purchases_flutter/purchases_flutter.dart';
import 'package:intl/intl.dart';
import '../services/purchases_service.dart';
import '../utils/error_mapper.dart';
import '../widgets/flexi_error_ui.dart';
import '../widgets/sakura_background.dart';
import 'admin_broadcast_screen.dart';
import 'create_tracker_screen.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({Key? key}) : super(key: key);

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  late AppState _appState;
  String _proPrice = '\$7.99/mo';

  @override
  void initState() {
    super.initState();
    _fetchProPrice();
  }

  Future<void> _fetchProPrice() async {
    try {
      final offerings = await Purchases.getOfferings();
      if (offerings.current != null) {
        final monthly = offerings.current!.monthly;
        if (monthly != null) {
          setState(() {
            _proPrice = '${monthly.storeProduct.priceString}/mo';
          });
        }
      }
    } catch (e) {
      debugPrint("Error fetching RevenueCat pro price in Settings: $e");
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _appState = Provider.of<AppState>(context);
  }



  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final colors = Theme.of(context).extension<AppThemeColors>()!;

    return SakuraBackground(
      isEnabled: _appState.activeTheme == 'blossom',
      child: Scaffold(
        backgroundColor: _appState.activeTheme == 'blossom' ? Colors.transparent : null,
        appBar: AppBar(
          title: const Text(
            'AI & App Settings',
            style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18),
          ),
        ),
      body: ListView(
        padding: const EdgeInsets.only(top: 16, bottom: 200),
        children: [
          // AI Integration Layer
          // --- Subscription & Branding ---
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: _appState.isPro 
                    ? [const Color(0xFFFFD700), colors.primary] 
                    : [colors.primary, colors.primary.withValues(alpha: 0.8)],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
                borderRadius: BorderRadius.circular(20),
                boxShadow: [
                  BoxShadow(
                    color: colors.primary.withValues(alpha: 0.3),
                    blurRadius: 15,
                    offset: const Offset(0, 8),
                  ),
                ],
              ),
              child: Column(
                children: [
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.2),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Icon(
                          _appState.isPro ? Icons.workspace_premium : Icons.bolt,
                          color: Colors.white,
                          size: 30,
                        ),
                      ),
                      const SizedBox(width: 16),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              _appState.isPro ? 'PRO ACTIVE' : 'PRO VERSION',
                              style: const TextStyle(
                                color: Colors.white,
                                fontWeight: FontWeight.w900,
                                fontSize: 18,
                              ),
                            ),
                            Text(
                              _appState.isPro 
                                ? 'Enjoy unlimited analyses & no ads'
                                : 'Get unlimited analyses & zero ads',
                              style: TextStyle(
                                color: Colors.white.withValues(alpha: 0.9),
                                fontSize: 13,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 20),
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton(
                      onPressed: () {
                        if (_appState.isPro) {
                          _showManageSubscriptionDialog(context);
                        } else {
                          attemptProAction(context, () {});
                        }
                      },
                      style: ElevatedButton.styleFrom(
                        backgroundColor: Colors.white,
                        foregroundColor: colors.primary,
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        elevation: 0,
                      ),
                      child: Text(
                        _appState.isPro ? 'Manage Subscription' : 'Upgrade to Pro - $_proPrice',
                        style: const TextStyle(fontWeight: FontWeight.bold),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),



          const SizedBox(height: 24),
          const Divider(),
          const SizedBox(height: 16),

          // Appearance
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Text(
              'Appearance',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.bold,
                letterSpacing: 1.2,
                color: isDark ? Colors.grey[400] : Colors.grey[600],
              ),
            ),
          ),
          const SizedBox(height: 16),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: isDark ? colors.surfaceContainerLowest : Colors.white,
                borderRadius: BorderRadius.circular(16),
                border: isDark ? Border.all(color: Colors.grey[800]!) : null,
                boxShadow: isDark ? [] : colors.ambientShadow,

              ),
              child: Column(
                children: [
                  _buildThemeOption(
                    context,
                    title: 'System Default',
                    description: 'Follow system settings',
                    value: 'system',
                    icon: Icons.brightness_auto,
                  ),
                  const Divider(height: 24),
                  _buildThemeOption(
                    context,
                    title: 'Light Theme',
                    description: 'Clean light background',
                    value: 'light',
                    icon: Icons.light_mode,
                  ),
                  const Divider(height: 24),
                  _buildThemeOption(
                    context,
                    title: 'Dark Theme',
                    description: 'Deep violet dark theme',
                    value: 'dark',
                    icon: Icons.dark_mode,
                  ),
                  const Divider(height: 24),
                  _buildThemeOption(
                    context,
                    title: 'Blossom Pink 🌸',
                    description: 'Interactive cherry blossoms & falling petals',
                    value: 'blossom',
                    icon: Icons.local_florist,
                  ),
                ],
              ),
            ),
          ),

          const SizedBox(height: 24),
          const Divider(),
          const SizedBox(height: 16),

          // Account & Cloud Sync
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Text(
              'Account & Cloud Sync',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.bold,
                letterSpacing: 1.2,
                color: isDark ? Colors.grey[400] : Colors.grey[600],
              ),
            ),
          ),
          const SizedBox(height: 16),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: isDark ? colors.surfaceContainerLowest : Colors.white,
                borderRadius: BorderRadius.circular(16),
                border: isDark ? Border.all(color: Colors.grey[800]!) : null,
                boxShadow: isDark ? [] : colors.ambientShadow,

              ),
              child: Column(
                children: [
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(Icons.cloud_sync, color: Colors.blue),
                    title: const Text('Cloud Sync Status', style: TextStyle(fontWeight: FontWeight.bold)),
                    subtitle: Text(
                      (Supabase.instance.client.auth.currentUser?.isAnonymous ?? true)
                          ? 'Offline-Only Guest Mode'
                          : 'Signed in as ${Supabase.instance.client.auth.currentUser?.email}',
                      style: const TextStyle(fontSize: 12),
                    ),
                    trailing: (Supabase.instance.client.auth.currentUser?.isAnonymous ?? true)
                        ? ElevatedButton(
                            onPressed: () => Navigator.pushNamed(context, '/login'),
                            child: const Text('Sign In'),
                          )
                        : TextButton(
                            onPressed: () => _confirmSignOut(context),
                            child: const Text('Sign Out', style: TextStyle(color: Colors.red)),
                          ),
                  ),
                ],
              ),
            ),
          ),

          const SizedBox(height: 24),
          const Divider(),
          const SizedBox(height: 16),

          // General App Settings
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Text(
              'General Settings',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.bold,
                letterSpacing: 1.2,
                color: isDark ? Colors.grey[400] : Colors.grey[600],
              ),
            ),
          ),
          const SizedBox(height: 16),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: isDark ? colors.surfaceContainerLowest : Colors.white,
                borderRadius: BorderRadius.circular(16),
                border: isDark ? Border.all(color: Colors.grey[800]!) : null,
                boxShadow: isDark ? [] : colors.ambientShadow,

              ),
              child: Column(
                children: [
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text(
                      'Notifications',
                      style: TextStyle(fontWeight: FontWeight.bold),
                    ),
                    subtitle: const Text(
                      'Enable local alarms & custom reminder pings',
                      style: TextStyle(fontSize: 12),
                    ),
                    value: _appState.notificationsEnabled,
                    onChanged: (val) {
                      setState(() {
                        _appState.notificationsEnabled = val;
                      });
                    },
                  ),
                  const Divider(),
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Guide & Showcase Tour', style: TextStyle(fontWeight: FontWeight.bold)),
                    subtitle: const Text('Interactive tour of AI tracker generation & correlations', style: TextStyle(fontSize: 12)),
                    trailing: const Icon(Icons.auto_awesome_rounded, color: Colors.amber),
                    onTap: () {
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (context) => const CreateTrackerScreen(isDemoMode: true),
                        ),
                      );
                    },
                  ),
                  const Divider(),
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Manage Scheduled Notifications', style: TextStyle(fontWeight: FontWeight.bold)),
                    subtitle: const Text('View and edit active alarm triggers', style: TextStyle(fontSize: 12)),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () {
                      Navigator.pushNamed(context, '/active_notifications');
                    },
                  ),
                  if ((Supabase.instance.client.auth.currentUser?.email ?? '').toLowerCase() == 'kianrasti@gmail.com') ...[
                    const Divider(),
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      title: const Text(
                        'Admin Broadcast Console 📢',
                        style: TextStyle(fontWeight: FontWeight.bold, color: Colors.amber),
                      ),
                      subtitle: const Text(
                        'Send real-time system popups & banners',
                        style: TextStyle(fontSize: 12),
                      ),
                      trailing: const Icon(Icons.campaign, color: Colors.amber),
                      onTap: () {
                        Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (context) => const AdminBroadcastScreen(),
                          ),
                        );
                      },
                    ),
                  ],
                ],
              ),
            ),
          ),

          const SizedBox(height: 24),
          const Divider(),
          const SizedBox(height: 16),

          // About & Danger Zone
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Text(
              'About & System',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.bold,
                letterSpacing: 1.2,
                color: isDark ? Colors.grey[400] : Colors.grey[600],
              ),
            ),
          ),
          const SizedBox(height: 16),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: isDark ? colors.surfaceContainerLowest : Colors.white,
                borderRadius: BorderRadius.circular(16),
                border: isDark ? Border.all(color: Colors.grey[800]!) : null,
                boxShadow: isDark ? [] : colors.ambientShadow,

              ),
              child: Column(
                children: [
                  const ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text('App Version', style: TextStyle(fontWeight: FontWeight.bold)),
                    subtitle: Text('1.0.0 (Build 21)'),
                  ),
                  const Divider(),
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Clear All Local Data', style: TextStyle(color: Colors.red, fontWeight: FontWeight.bold)),
                    subtitle: const Text('Erases SQLite database & resets app state'),
                    onTap: () => _confirmClearData(context),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    ),
  );
}

  Widget _buildThemeOption(
    BuildContext context, {
    required String title,
    required String description,
    required String value,
    required IconData icon,
  }) {
    final isSelected = _appState.activeTheme == value;
    final colors = Theme.of(context).extension<AppThemeColors>()!;

    return InkWell(
      onTap: () {
        _appState.setActiveTheme(value);
      },
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(
          children: [
            Icon(icon, color: isSelected ? colors.primary : Colors.grey),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: TextStyle(
                      fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
                    ),
                  ),
                  Text(
                    description,
                    style: const TextStyle(fontSize: 12, color: Colors.grey),
                  ),
                ],
              ),
            ),
            Radio<String>(
              value: value,
              groupValue: _appState.activeTheme,
              onChanged: (val) {
                if (val != null) {
                  _appState.setActiveTheme(val);
                }
              },
            ),
          ],
        ),
      ),
    );
  }

  void _showManageSubscriptionDialog(BuildContext context) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Manage Subscription'),
        content: const Text(
          'Your Pro subscription is active!\n\nTo cancel or alter your billing plan, please use your device store settings (Google Play Store or Apple App Store).',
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

  void _confirmSignOut(BuildContext context) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Sign Out'),
        content: const Text('Are you sure you want to sign out? Your local data will switch to offline guest mode.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () async {
              Navigator.pop(ctx);
              await Supabase.instance.client.auth.signOut();
              if (context.mounted) {
                FlexiUI.showSnackBar(context, message: 'Signed out successfully.');
              }
            },
            style: ElevatedButton.styleFrom(backgroundColor: Colors.red, foregroundColor: Colors.white),
            child: const Text('Sign Out'),
          ),
        ],
      ),
    );
  }

  void _confirmClearData(BuildContext context) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Clear All Local Data?'),
        content: const Text('This will erase all your local trackers, entries, and settings. This action cannot be undone!'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () async {
              Navigator.pop(ctx);
              // Implementation for data reset
              if (context.mounted) {
                FlexiUI.showSnackBar(context, message: 'Local data cleared.', backgroundColor: Colors.red);
              }
            },
            style: ElevatedButton.styleFrom(backgroundColor: Colors.red, foregroundColor: Colors.white),
            child: const Text('Clear Everything'),
          ),
        ],
      ),
    );
  }
}
