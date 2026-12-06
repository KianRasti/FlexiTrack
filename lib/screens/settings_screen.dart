// ignore_for_file: use_build_context_synchronously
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
import '../services/acquisition_service.dart';
import '../services/auth_service.dart';
import '../services/notification_service.dart';
import '../utils/error_mapper.dart';
import '../widgets/flexi_error_ui.dart';
import '../widgets/sakura_background.dart';
import 'admin_broadcast_screen.dart';
import 'agent_settings_screen.dart';
import '../widgets/felix_usage_quota_sheet.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  late AppState _appState;
  String _proPrice = PurchasesService.cachedProPriceString ?? '';
  String? _appliedCreatorCode;

  @override
  void initState() {
    super.initState();
    _fetchProPrice();
    _loadCreatorCode();
  }

  Future<void> _loadCreatorCode() async {
    final code = await AcquisitionService().fetchCurrentAttributionSource();
    if (mounted && code != null && code.isNotEmpty) {
      setState(() {
        _appliedCreatorCode = code;
      });
    }
  }

  Future<void> _fetchProPrice() async {
    final price = await PurchasesService.getProPriceString();
    if (mounted && price.isNotEmpty) {
      setState(() {
        _proPrice = price;
      });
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
                        _appState.isPro
                            ? 'Manage Subscription'
                            : (_proPrice.isNotEmpty
                                ? 'Upgrade to Pro - $_proPrice'
                                : 'Upgrade to Pro'),
                        style: const TextStyle(fontWeight: FontWeight.bold),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),

          if (_appliedCreatorCode != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
              child: Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: isDark ? colors.surfaceContainerLowest : Colors.white,
                  borderRadius: BorderRadius.circular(16),
                  border: isDark ? Border.all(color: Colors.grey[800]!) : null,
                  boxShadow: isDark ? [] : colors.ambientShadow,
                ),
                child: Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: Colors.green.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: const Icon(Icons.check_circle_outline, color: Colors.green),
                    ),
                    const SizedBox(width: 16),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Creator Code Applied',
                            style: TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 14,
                              color: isDark ? Colors.white : Colors.black,
                            ),
                          ),
                          Text(
                            'Supporting ${_appliedCreatorCode!.toUpperCase()}',
                            style: TextStyle(
                              fontSize: 12,
                              color: isDark ? Colors.grey[400] : Colors.grey[500],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            )
          else if (!_appState.isPro)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
              child: _buildActionItem(
                icon: Icons.card_giftcard_rounded,
                title: 'Have a Creator Code?',
                subtitle: 'Enter a creator code before upgrading to support them',
                iconColor: colors.primary,
                isDark: isDark,
                onTap: () => _showCreatorCodeDialog(context),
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
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'App Theme',
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          color: isDark ? Colors.white : Colors.black,
                        ),
                      ),
                      Text(
                        _appState.activeTheme == 'system'
                            ? 'System Default'
                            : _appState.activeTheme == 'light'
                                ? 'Light Mode'
                                : _appState.activeTheme == 'dark'
                                    ? 'Dark Mode'
                                    : 'Blossom Pink',
                        style: TextStyle(
                          fontSize: 12,
                          color: isDark ? Colors.grey[400] : Colors.grey[500],
                        ),
                      ),
                    ],
                  ),
                  DropdownButton<String>(
                    value: _appState.activeTheme,
                    underline: const SizedBox(),
                    dropdownColor: isDark ? Colors.grey[800] : Colors.white,
                    items: const [
                      DropdownMenuItem(value: 'system', child: Text('System')),
                      DropdownMenuItem(value: 'light', child: Text('Light')),
                      DropdownMenuItem(value: 'dark', child: Text('Dark')),
                      DropdownMenuItem(value: 'blossom', child: Text('Blossom')),
                    ],
                    onChanged: (val) {
                      if (val != null) {
                        _appState.setTheme(val);
                      }
                    },
                  ),
                ],
              ),
            ),
          ),

          const SizedBox(height: 24),
          const Divider(),
          const SizedBox(height: 16),

          // Felix AI Section
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Text(
              'FELIX AI',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.bold,
                letterSpacing: 1.2,
                color: colors.primary,
              ),
            ),
          ),
          const SizedBox(height: 12),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: _buildActionItem(
              icon: Icons.speed_rounded,
              title: 'Felix Usage & Quotas',
              subtitle: 'Track daily & monthly limits, active AI model, rate limits, and bonus unlocks',
              iconColor: Colors.amber,
              isDark: isDark,
              onTap: () {
                FelixUsageQuotaSheet.show(context);
              },
            ),
          ),
          const SizedBox(height: 10),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: _buildActionItem(
              icon: Icons.tune_rounded,
              title: 'Felix Permissions & Memory',
              subtitle: 'Manage tracker edit/delete/clone access, log privacy, and remembered facts',
              iconColor: Colors.deepPurpleAccent,
              isDark: isDark,
              onTap: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => const AgentSettingsScreen()),
                );
              },
            ),
          ),

          const SizedBox(height: 24),
          const Divider(),
          const SizedBox(height: 16),

          // Notifications & Reminders
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Text(
              'Notifications & Reminders',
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
            child: Column(
              children: [
                _buildActionItem(
                  icon: Icons.notifications_active_outlined,
                  title: 'Send Test Notification',
                  subtitle: 'Verify system reminder permissions and alert display',
                  iconColor: colors.primary,
                  onTap: () async {
                    try {
                      await NotificationService().showInstantNotification(
                        8888,
                        'FlexiTrack Test Reminder ✨',
                        'Notifications are active and configured properly on your device!',
                      );
                      if (mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                            content: Text('Test notification sent! Check your notification tray.'),
                            behavior: SnackBarBehavior.floating,
                          ),
                        );
                      }
                    } catch (e) {
                      if (mounted) {
                        FlexiUI.showErrorSnackBar(
                          context,
                          message: 'Could not send test notification: ${ErrorMapper.map(e)}',
                        );
                      }
                    }
                  },
                  isDark: isDark,
                ),
                const SizedBox(height: 12),
                _buildActionItem(
                  icon: Icons.schedule_outlined,
                  title: 'Clear Schedule Cache',
                  subtitle: 'Reset active alarm timings and schedule flags',
                  iconColor: Colors.deepOrange,
                  titleColor: Colors.deepOrange,
                  onTap: () async {
                    final confirm = await showDialog<bool>(
                      context: context,
                      builder: (ctx) => AlertDialog(
                        title: const Text('Clear Schedules?'),
                        content: const Text(
                          'This will clear stored alarm schedules from background memory. Are you sure?',
                        ),
                        actions: [
                          TextButton(
                            onPressed: () => Navigator.pop(ctx, false),
                            child: const Text('Cancel'),
                          ),
                          TextButton(
                            onPressed: () => Navigator.pop(ctx, true),
                            child: const Text(
                              'Clear',
                              style: TextStyle(color: Colors.deepOrange),
                            ),
                          ),
                        ],
                      ),
                    );
                    if (confirm == true) {
                      await _appState.eraseAllSchedules();
                      if (mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(content: Text('Schedules cleared.')),
                        );
                      }
                    }
                  },
                  isDark: isDark,
                ),
              ],
            ),
          ),

          const SizedBox(height: 24),
          const Divider(),
          const SizedBox(height: 16),

          // Account & Privacy
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Text(
              'Account & Privacy',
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
            child: Column(
              children: [
                _buildActionItem(
                  icon: Icons.delete_forever,
                  title: 'Delete Account & Wipe Data',
                  subtitle: 'Permanently delete cloud profile and clear all local data',
                  iconColor: Colors.red,
                  titleColor: Colors.red,
                  onTap: () async {
                    final isUserAuthenticated = Supabase.instance.client.auth.currentUser != null &&
                        !(Supabase.instance.client.auth.currentUser!.isAnonymous);

                    final confirm = await showDialog<bool>(
                      context: context,
                      builder: (ctx) => AlertDialog(
                        title: const Text('Delete Account & Data?'),
                        content: Text(
                          isUserAuthenticated
                              ? 'This will permanently delete your user account, cloud profile, all custom trackers, and entry logs from both cloud and local storage. This action cannot be undone.'
                              : 'This will erase all trackers and entry logs from this device and reset the application. This action cannot be undone.',
                          style: const TextStyle(fontSize: 14, height: 1.4),
                        ),
                        actions: [
                          TextButton(
                            onPressed: () => Navigator.pop(ctx, false),
                            child: const Text('Cancel'),
                          ),
                          ElevatedButton(
                            style: ElevatedButton.styleFrom(
                              backgroundColor: Colors.red,
                              foregroundColor: Colors.white,
                            ),
                            onPressed: () => Navigator.pop(ctx, true),
                            child: const Text('Delete Permanently'),
                          ),
                        ],
                      ),
                    );

                    if (confirm == true) {
                      if (!mounted) return;
                      showDialog(
                        context: context,
                        barrierDismissible: false,
                        builder: (_) => const Center(
                          child: Card(
                            child: Padding(
                              padding: EdgeInsets.all(20.0),
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  CircularProgressIndicator(),
                                  SizedBox(height: 16),
                                  Text('Deleting account & data...'),
                                ],
                              ),
                            ),
                          ),
                        ),
                      );

                      try {
                        await AuthService().deleteAccountAndData(_appState);
                        if (!mounted) return;
                        Navigator.of(context, rootNavigator: true).pop(); // dismiss loading
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                            content: Text('Account and all data deleted successfully.'),
                            backgroundColor: Colors.green,
                          ),
                        );
                        if (Navigator.of(context).canPop()) {
                          Navigator.of(context).pop(); // exit settings if pushed as a route
                        }
                      } catch (e) {
                        if (!mounted) return;
                        Navigator.of(context, rootNavigator: true).pop(); // dismiss loading
                        FlexiUI.showErrorSnackBar(
                          context,
                          message: 'Deletion failed: ${ErrorMapper.map(e)}',
                        );
                      }
                    }
                  },
                  isDark: isDark,
                ),
              ],
            ),
          ),

          const SizedBox(height: 24),
          const Divider(),
          const SizedBox(height: 16),

          // About
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Text(
              'About',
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
            child: Column(
              children: [
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: isDark ? colors.surfaceContainerLowest : Colors.white,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(
                      color: isDark ? Colors.grey[800]! : Colors.grey[200]!,
                    ),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Developer',
                            style: TextStyle(
                              fontWeight: FontWeight.bold,
                              color: isDark ? Colors.white : Colors.black,
                            ),
                          ),
                          Text(
                            'KITECH',
                            style: TextStyle(
                              fontSize: 12,
                              color: isDark
                                  ? Colors.grey[400]
                                  : Colors.grey[500],
                            ),
                          ),
                        ],
                      ),

                    ],
                  ),
                ),
                if (kDebugMode) ...[
                  const SizedBox(height: 12),
                  InkWell(
                    onTap: () {
                      Navigator.push(
                        context,
                        MaterialPageRoute(builder: (_) => const AdminBroadcastScreen()),
                      );
                    },
                  borderRadius: BorderRadius.circular(16),
                  child: Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: isDark ? colors.surfaceContainerLowest : Colors.white,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(
                        color: colors.primary.withValues(alpha: 0.3),
                      ),
                    ),
                    child: Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            color: colors.primary.withValues(alpha: 0.12),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Icon(Icons.campaign_rounded, color: colors.primary),
                        ),
                        const SizedBox(width: 16),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Admin Communication Console',
                                style: TextStyle(
                                  fontWeight: FontWeight.bold,
                                  color: isDark ? Colors.white : Colors.black,
                                ),
                              ),
                              Text(
                                'Broadcast messages & track real-time analytics',
                                style: TextStyle(
                                  fontSize: 12,
                                  color: isDark ? Colors.grey[400] : Colors.grey[500],
                                ),
                              ),
                            ],
                          ),
                        ),
                        Icon(
                          Icons.chevron_right_rounded,
                          color: colors.primary,
                        ),
                      ],
                    ),
                  ),
                ),
              ],

                const SizedBox(height: 12),
                InkWell(
                  onTap: () async {
                    final url = Uri.parse('https://kianrasti.github.io/FlexiTrackTerms_Privacy/');
                    if (!await launchUrl(url, mode: LaunchMode.externalApplication)) {
                      if (context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(content: Text('Could not open Terms & Privacy Policy.')),
                        );
                      }
                    }
                  },
                  borderRadius: BorderRadius.circular(16),
                  child: Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: isDark ? colors.surfaceContainerLowest : Colors.white,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(
                        color: isDark ? Colors.grey[800]! : Colors.grey[200]!,
                      ),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Legal',
                              style: TextStyle(
                                fontWeight: FontWeight.bold,
                                color: isDark ? Colors.white : Colors.black,
                              ),
                            ),
                            Text(
                              'Terms & Privacy Policy',
                              style: TextStyle(
                                fontSize: 12,
                                color: isDark
                                    ? Colors.grey[400]
                                    : Colors.grey[500],
                              ),
                            ),
                          ],
                        ),
                        Icon(
                          Icons.open_in_new,
                          color: isDark ? Colors.grey[400] : Colors.grey[500],
                          size: 20,
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    ));
  }

  Widget _buildActionItem({
    required IconData icon,
    required String title,
    required String subtitle,
    required VoidCallback onTap,
    required bool isDark,
    Color iconColor = Colors.grey,
    Color? titleColor,
  }) {
    final colors = Theme.of(context).extension<AppThemeColors>()!;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: isDark ? colors.surfaceContainerLowest : Colors.white,
          borderRadius: BorderRadius.circular(16),
          border: isDark ? Border.all(color: Colors.grey[800]!) : null,
          boxShadow: isDark ? [] : colors.ambientShadow,
        ),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: isDark ? Colors.grey[800] : Colors.grey[100],
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(icon, color: iconColor),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 14,
                      color:
                          titleColor ?? (isDark ? Colors.white : Colors.black),
                    ),
                  ),
                  Text(
                    subtitle,
                    style: TextStyle(
                      fontSize: 12,
                      color: isDark ? Colors.grey[400] : Colors.grey[500],
                    ),
                  ),
                ],
              ),
            ),
            Icon(
              Icons.chevron_right,
              color: isDark ? Colors.grey[600] : Colors.grey[400],
            ),
          ],
        ),
      ),
    );
  }

  void _showManageSubscriptionDialog(BuildContext context) {
    final profile = _appState.profile;
    if (profile == null) return;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final colors = Theme.of(context).extension<AppThemeColors>()!;
    
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) {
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
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    'Manage Subscription',
                    style: TextStyle(
                      fontSize: 20, 
                      fontWeight: FontWeight.bold,
                      color: isDark ? Colors.white : Colors.black,
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close),
                    onPressed: () => Navigator.pop(context),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: colors.primary.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: colors.primary.withValues(alpha: 0.2)),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text(
                           'FlexiTrack Pro',
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                          decoration: BoxDecoration(
                            color: Colors.green.withValues(alpha: 0.1),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: const Text(
                            'Active',
                            style: TextStyle(
                              color: Colors.green,
                              fontSize: 10,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    if (profile.proStartedDate != null) ...[
                      _buildDetailRow(
                        'Started On',
                        DateFormat('MMMM d, yyyy').format(profile.proStartedDate!),
                      ),
                      const SizedBox(height: 6),
                    ],
                    if (profile.nextPaymentDueDate != null) ...[
                      _buildDetailRow(
                        'Renews On',
                        DateFormat('MMMM d, yyyy').format(profile.nextPaymentDueDate!),
                      ),
                    ] else if (profile.proEndDate != null) ...[
                      _buildDetailRow(
                        'Expires On',
                        DateFormat('MMMM d, yyyy').format(profile.proEndDate!),
                        valueColor: Colors.orange,
                      ),
                    ] else ...[
                      const Text(
                        'Pro status active',
                        style: TextStyle(fontSize: 12, color: Colors.grey),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 24),
               ElevatedButton.icon(
                onPressed: () async {
                  Navigator.pop(context);
                  showDialog(
                    context: context,
                    barrierDismissible: false,
                    builder: (context) => const Center(child: CircularProgressIndicator()),
                  );
                  try {
                    final customerInfo = await Purchases.restorePurchases();
                    if (context.mounted) Navigator.pop(context);
                    
                    if (customerInfo.entitlements.all["pro"]?.isActive == true) {
                      _appState.toggleProStatus(true);
                      if (context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(content: Text('Order history synced successfully!')),
                        );
                      }
                    } else {
                      if (context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(content: Text('No active subscription found.')),
                        );
                      }
                    }
                  } catch (e) {
                    if (context.mounted) Navigator.pop(context);
                    debugPrint("Sync failed: $e");
                    if (context.mounted) {
                      FlexiUI.showErrorSnackBar(
                        context,
                        message: 'Sync failed: ${ErrorMapper.map(e)}',
                      );
                    }
                  }
                },
                icon: const Icon(Icons.history, size: 20),
                label: const Text('Order History'),
                style: ElevatedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                ),
              ),
              const SizedBox(height: 12),
              if (kDebugMode) ...[
                OutlinedButton(
                  onPressed: () {
                    _appState.toggleProStatus(false);
                    Navigator.pop(context);
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text('Switched back to Free Tier (local test only).')),
                    );
                  },
                  style: OutlinedButton.styleFrom(
                    foregroundColor: Colors.red,
                    side: const BorderSide(color: Colors.red),
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                  child: const Text('Cancel Subscription (Debug Bypass)'),
                ),
                const SizedBox(height: 12),
              ] else ...[
                OutlinedButton(
                  onPressed: () async {
                    final Uri url = Uri.parse(Platform.isAndroid
                        ? 'https://play.google.com/store/account/subscriptions'
                        : 'https://apps.apple.com/account/subscriptions');
                    if (await canLaunchUrl(url)) {
                      await launchUrl(url, mode: LaunchMode.externalApplication);
                    }
                  },
                  style: OutlinedButton.styleFrom(
                    foregroundColor: isDark ? Colors.grey[400] : Colors.grey[700],
                    side: BorderSide(color: isDark ? Colors.grey[700]! : Colors.grey[400]!),
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                  child: const Text('Manage / Cancel Subscriptions'),
                ),
                const SizedBox(height: 12),
              ],
            ],
          ),
        );
      },
    );
  }

  Widget _buildDetailRow(String label, String value, {Color? valueColor}) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(
          label,
          style: const TextStyle(fontSize: 13, color: Colors.grey),
        ),
        Text(
          value,
          style: TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.bold,
            color: valueColor,
          ),
        ),
      ],
    );
  }

  Future<void> _showCreatorCodeDialog(BuildContext context) async {
    final controller = TextEditingController();
    final colors = Theme.of(context).extension<AppThemeColors>()!;

    await showDialog<void>(
      context: context,
      builder: (dialogCtx) {
        bool isSubmitting = false;
        String? errorText;

        return StatefulBuilder(
          builder: (ctx, setDialogState) {
            return AlertDialog(
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
              title: const Text(
                'Enter Creator Code',
                style: TextStyle(fontWeight: FontWeight.bold),
              ),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Enter the code shared by a creator or influencer before upgrading to Pro.',
                    style: TextStyle(fontSize: 13, height: 1.4),
                  ),
                  const SizedBox(height: 14),
                  TextField(
                    controller: controller,
                    enabled: !isSubmitting,
                    textCapitalization: TextCapitalization.characters,
                    autocorrect: false,
                    decoration: InputDecoration(
                      hintText: 'e.g. CREATOR_KEY',
                      errorText: errorText,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 12,
                      ),
                    ),
                  ),
                ],
              ),
              actions: [
                TextButton(
                  onPressed: isSubmitting ? null : () => Navigator.pop(ctx),
                  child: const Text('Cancel'),
                ),
                ElevatedButton(
                  onPressed: isSubmitting
                      ? null
                      : () async {
                          setDialogState(() {
                            isSubmitting = true;
                            errorText = null;
                          });

                          final result = await AcquisitionService()
                              .applyReferralCode(controller.text);

                          if (!ctx.mounted) return;

                          if (result.ok) {
                            if (mounted) {
                              setState(() {
                                _appliedCreatorCode = result.affiliateCode;
                              });
                            }
                            Navigator.pop(ctx);
                            if (mounted) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(
                                  content: Text(result.message),
                                  backgroundColor: Colors.green,
                                  behavior: SnackBarBehavior.floating,
                                ),
                              );
                            }
                          } else {
                            if (result.errorCode == 'already_attributed') {
                              _loadCreatorCode();
                            }
                            setDialogState(() {
                              isSubmitting = false;
                              errorText = result.message;
                            });
                          }
                        },
                  style: ElevatedButton.styleFrom(
                    backgroundColor: colors.primary,
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  child: isSubmitting
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : const Text('Apply'),
                ),
              ],
            );
          },
        );
      },
    );

    controller.dispose();
  }
}

// Custom TextField that handles initialValue properly
class _CustomTextField extends StatefulWidget {
  final bool obscureText;
  final String initialValue;
  final ValueChanged<String> onChanged;
  final InputDecoration decoration;

  const _CustomTextField({
    required this.obscureText,
    required this.initialValue,
    required this.onChanged,
    required this.decoration,
  });

  @override
  State<_CustomTextField> createState() => _CustomTextFieldState();
}

class _CustomTextFieldState extends State<_CustomTextField> {
  late TextEditingController _controller;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.initialValue);
  }

  @override
  void didUpdateWidget(_CustomTextField oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.initialValue != widget.initialValue &&
        _controller.text != widget.initialValue) {
      _controller.text = widget.initialValue;
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return TextFormField(
      controller: _controller,
      obscureText: widget.obscureText,
      onChanged: widget.onChanged,
      decoration: widget.decoration,
    );
  }
}
