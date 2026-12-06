import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import '../providers/app_state.dart';
import '../services/agent_memory_service.dart';
import '../services/agent_settings_service.dart';
import '../utils/theme.dart';
import '../widgets/sakura_background.dart';

class AgentSettingsScreen extends StatefulWidget {
  final int initialTabIndex;

  const AgentSettingsScreen({
    super.key,
    this.initialTabIndex = 0,
  });

  @override
  State<AgentSettingsScreen> createState() => _AgentSettingsScreenState();
}

class _AgentSettingsScreenState extends State<AgentSettingsScreen>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;
  final AgentSettingsService _settings = AgentSettingsService.instance;
  final AgentMemoryService _memory = AgentMemoryService.instance;

  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(
      length: 2,
      vsync: this,
      initialIndex: widget.initialTabIndex.clamp(0, 1),
    );
    _initServices();
  }

  Future<void> _initServices() async {
    await _settings.init();
    await _memory.init();
    if (mounted) {
      setState(() {
        _isLoading = false;
      });
    }
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).extension<AppThemeColors>()!;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final appState = Provider.of<AppState>(context, listen: false);

    return SakuraBackground(
      isEnabled: appState.activeTheme == 'blossom',
      child: Scaffold(
        backgroundColor: appState.activeTheme == 'blossom' ? Colors.transparent : null,
        appBar: AppBar(
          title: const Text(
            'Felix Settings',
            style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18),
          ),
          bottom: TabBar(
            controller: _tabController,
            indicatorColor: colors.primary,
            indicatorWeight: 3,
            labelColor: colors.primary,
            unselectedLabelColor: isDark ? Colors.grey[400] : Colors.grey[600],
            labelStyle: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
            tabs: [
              const Tab(
                icon: Icon(Icons.security_rounded, size: 20),
                text: 'Permissions',
              ),
              Tab(
                icon: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.psychology_rounded, size: 20),
                    if (_memory.factsCount > 0) ...[
                      const SizedBox(width: 6),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                        decoration: BoxDecoration(
                          color: colors.primary,
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Text(
                          '${_memory.factsCount}',
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 10,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
                text: 'AI Memory',
              ),
            ],
          ),
        ),
        body: _isLoading
            ? Center(child: CircularProgressIndicator(color: colors.primary))
            : TabBarView(
                controller: _tabController,
                children: [
                  _buildPermissionsTab(colors, isDark),
                  _buildMemoryTab(colors, isDark),
                ],
              ),
      ),
    );
  }

  // ── 1. Permissions Tab ───────────────────────────────────────────────────────

  Widget _buildPermissionsTab(AppThemeColors colors, bool isDark) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 20, 16, 40),
      children: [
        // Intro Banner Card
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            gradient: LinearGradient(
              colors: [
                colors.primary.withValues(alpha: 0.12),
                colors.secondary.withValues(alpha: 0.08),
              ],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: colors.primary.withValues(alpha: 0.25),
              width: 1,
            ),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: colors.primary.withValues(alpha: 0.2),
                  shape: BoxShape.circle,
                ),
                child: Icon(Icons.admin_panel_settings_rounded, color: colors.primary, size: 24),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Agent Autonomy & Safeguards',
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Select what permissions Felix has when interacting with your trackers, logs, and habit routines.',
                      style: TextStyle(
                        fontSize: 12,
                        height: 1.35,
                        color: isDark ? Colors.grey[300] : Colors.grey[700],
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),

        const SizedBox(height: 24),

        // Section: Tracker Permissions
        _buildSectionHeader('TRACKER ACTIONS PERMISSIONS', colors),
        const SizedBox(height: 12),

        Container(
          decoration: BoxDecoration(
            color: isDark ? colors.surfaceContainerLowest : Colors.white,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: isDark ? Colors.white.withValues(alpha: 0.08) : Colors.black.withValues(alpha: 0.06),
            ),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: isDark ? 0.2 : 0.03),
                blurRadius: 10,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: Column(
            children: [
              // Edit Trackers
              _buildPermissionTile(
                icon: Icons.edit_note_rounded,
                iconColor: Colors.blueAccent,
                title: 'Edit Trackers',
                description: 'Allows agent to modify names, descriptions, or metric fields of existing trackers.',
                value: _settings.canEditTrackers,
                onChanged: (val) async {
                  HapticFeedback.lightImpact();
                  await _settings.setCanEditTrackers(val);
                  setState(() {});
                },
                isDark: isDark,
              ),
              Divider(height: 1, indent: 56, color: isDark ? Colors.grey[850] : Colors.grey[200]),

              // Remove / Delete Trackers
              _buildPermissionTile(
                icon: Icons.delete_sweep_rounded,
                iconColor: Colors.redAccent,
                title: 'Remove & Delete Trackers',
                description: 'Allows agent to delete existing trackers upon your request. Keep disabled for maximum safety.',
                value: _settings.canDeleteTrackers,
                badgeText: _settings.canDeleteTrackers ? 'Enabled' : 'Safe Default',
                badgeColor: _settings.canDeleteTrackers ? Colors.redAccent : Colors.teal,
                onChanged: (val) async {
                  HapticFeedback.mediumImpact();
                  if (val) {
                    final confirm = await showDialog<bool>(
                      context: context,
                      builder: (dCtx) => AlertDialog(
                        title: const Text('Allow Tracker Deletion?'),
                        content: const Text(
                          'Enabling this allows Felix to delete your habit trackers when instructed in conversation. Deleted trackers cannot be recovered.',
                        ),
                        actions: [
                          TextButton(
                            onPressed: () => Navigator.pop(dCtx, false),
                            child: const Text('Keep Disabled'),
                          ),
                          TextButton(
                            onPressed: () => Navigator.pop(dCtx, true),
                            child: const Text('Allow Deletion', style: TextStyle(color: Colors.redAccent)),
                          ),
                        ],
                      ),
                    );
                    if (confirm != true) return;
                  }
                  await _settings.setCanDeleteTrackers(val);
                  setState(() {});
                },
                isDark: isDark,
              ),
              Divider(height: 1, indent: 56, color: isDark ? Colors.grey[850] : Colors.grey[200]),

              // Duplicate Trackers
              _buildPermissionTile(
                icon: Icons.copy_all_rounded,
                iconColor: Colors.purpleAccent,
                title: 'Duplicate Trackers',
                description: 'Allows agent to clone trackers to quickly build similar habits.',
                value: _settings.canDuplicateTrackers,
                onChanged: (val) async {
                  HapticFeedback.lightImpact();
                  await _settings.setCanDuplicateTrackers(val);
                  setState(() {});
                },
                isDark: isDark,
              ),
            ],
          ),
        ),

        const SizedBox(height: 24),

        // Section: Privacy & Log Data
        _buildSectionHeader('PRIVACY & LOG DATA', colors),
        const SizedBox(height: 12),

        Container(
          decoration: BoxDecoration(
            color: isDark ? colors.surfaceContainerLowest : Colors.white,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: isDark ? Colors.white.withValues(alpha: 0.08) : Colors.black.withValues(alpha: 0.06),
            ),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: isDark ? 0.2 : 0.03),
                blurRadius: 10,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: _buildPermissionTile(
            icon: _settings.canAccessLogs ? Icons.visibility_rounded : Icons.visibility_off_rounded,
            iconColor: _settings.canAccessLogs ? Colors.green : Colors.grey,
            title: 'Access Activity Logs',
            description: _settings.canAccessLogs
                ? 'Felix reads your recent logs to deliver deep analytics, streak insights, and personalized coaching.'
                : 'Logging history access is disabled. Felix cannot read your past entries or habit logs.',
            value: _settings.canAccessLogs,
            badgeText: _settings.canAccessLogs ? 'Full Insights' : 'Private Mode',
            badgeColor: _settings.canAccessLogs ? Colors.green : Colors.amber.shade800,
            onChanged: (val) async {
              HapticFeedback.lightImpact();
              await _settings.setCanAccessLogs(val);
              setState(() {});
            },
            isDark: isDark,
          ),
        ),

        const SizedBox(height: 28),

        // Reset to Defaults Button
        Center(
          child: TextButton.icon(
            onPressed: () async {
              final confirmed = await showDialog<bool>(
                context: context,
                builder: (dCtx) => AlertDialog(
                  title: const Text('Reset Permissions?'),
                  content: const Text(
                    'This will reset all permissions back to default (Edit: ON, Duplicate: ON, Access Logs: ON, Delete: OFF).',
                  ),
                  actions: [
                    TextButton(
                      onPressed: () => Navigator.pop(dCtx, false),
                      child: const Text('Cancel'),
                    ),
                    TextButton(
                      onPressed: () => Navigator.pop(dCtx, true),
                      child: const Text('Reset', style: TextStyle(color: Colors.redAccent)),
                    ),
                  ],
                ),
              );
              if (confirmed == true) {
                await _settings.resetToDefaults();
                setState(() {});
                if (mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('Agent permissions reset to defaults.')),
                  );
                }
              }
            },
            icon: const Icon(Icons.restore_rounded, size: 18),
            label: const Text('Reset Permissions to Defaults'),
            style: TextButton.styleFrom(
              foregroundColor: isDark ? Colors.grey[400] : Colors.grey[600],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildSectionHeader(String title, AppThemeColors colors) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4),
      child: Text(
        title,
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w800,
          color: colors.primary,
          letterSpacing: 1.1,
        ),
      ),
    );
  }

  Widget _buildPermissionTile({
    required IconData icon,
    required Color iconColor,
    required String title,
    required String description,
    required bool value,
    required ValueChanged<bool> onChanged,
    required bool isDark,
    String? badgeText,
    Color? badgeColor,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: iconColor.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(icon, color: iconColor, size: 22),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: Text(
                        title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                    if (badgeText != null && badgeColor != null) ...[
                      const SizedBox(width: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                        decoration: BoxDecoration(
                          color: badgeColor.withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Text(
                          badgeText,
                          style: TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.bold,
                            color: badgeColor,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  description,
                  style: TextStyle(
                    fontSize: 12,
                    height: 1.35,
                    color: isDark ? Colors.grey[400] : Colors.grey[600],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          Switch.adaptive(
            value: value,
            activeTrackColor: Colors.deepPurpleAccent,
            onChanged: onChanged,
          ),
        ],
      ),
    );
  }

  // ── 2. Teleported AI Memory Tab ──────────────────────────────────────────────

  Widget _buildMemoryTab(AppThemeColors colors, bool isDark) {
    final memory = _memory.memory;

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 20, 16, 40),
      children: [
        // Summary & Add Fact Bar
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: isDark ? colors.surfaceContainerLowest : Colors.white,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: isDark ? Colors.white.withValues(alpha: 0.08) : Colors.black.withValues(alpha: 0.06),
            ),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: isDark ? 0.2 : 0.03),
                blurRadius: 10,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: Colors.deepPurple.withValues(alpha: 0.15),
                  shape: BoxShape.circle,
                ),
                child: const Icon(Icons.psychology_rounded, color: Colors.deepPurpleAccent, size: 24),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${memory.length} Remembered ${memory.length == 1 ? "Fact" : "Facts"}',
                      style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'Stored locally to personalize recommendations & trackers',
                      style: TextStyle(fontSize: 11, color: isDark ? Colors.grey[400] : Colors.grey[600]),
                    ),
                  ],
                ),
              ),
              ElevatedButton.icon(
                onPressed: _showAddFactDialog,
                icon: const Icon(Icons.add_rounded, size: 16),
                label: const Text('Add Fact'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: colors.primary,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  textStyle: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                ),
              ),
            ],
          ),
        ),

        const SizedBox(height: 20),

        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            _buildSectionHeader('KNOWN FACTS', colors),
            if (memory.isNotEmpty)
              TextButton(
                onPressed: () async {
                  final confirmed = await showDialog<bool>(
                    context: context,
                    builder: (dCtx) => AlertDialog(
                      title: const Text('Clear All Memory?'),
                      content: const Text(
                        'This will erase all remembered facts (age, weight, height, preferences, etc.). Felix will ask again when needed.',
                      ),
                      actions: [
                        TextButton(
                          onPressed: () => Navigator.pop(dCtx, false),
                          child: const Text('Cancel'),
                        ),
                        TextButton(
                          onPressed: () => Navigator.pop(dCtx, true),
                          child: const Text('Clear All', style: TextStyle(color: Colors.redAccent)),
                        ),
                      ],
                    ),
                  );
                  if (confirmed == true) {
                    await _memory.clearMemory();
                    setState(() {});
                  }
                },
                child: const Text('Clear All', style: TextStyle(color: Colors.redAccent, fontSize: 12, fontWeight: FontWeight.bold)),
              ),
          ],
        ),

        const SizedBox(height: 8),

        if (memory.isEmpty)
          Container(
            padding: const EdgeInsets.symmetric(vertical: 48, horizontal: 20),
            decoration: BoxDecoration(
              color: isDark ? colors.surfaceContainerLowest : Colors.white,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: isDark ? Colors.white.withValues(alpha: 0.08) : Colors.black.withValues(alpha: 0.06),
              ),
            ),
            child: Column(
              children: [
                Icon(Icons.psychology_outlined, size: 52, color: Colors.grey.withValues(alpha: 0.4)),
                const SizedBox(height: 14),
                const Text(
                  'No personal facts learned yet',
                  style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 8),
                Text(
                  'Chat with Felix and mention your age, weight, goals, or preferences. Felix will automatically remember them, or tap "+ Add Fact" above to add one manually!',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 12,
                    height: 1.4,
                    color: isDark ? Colors.grey[400] : Colors.grey[600],
                  ),
                ),
              ],
            ),
          )
        else
          Container(
            decoration: BoxDecoration(
              color: isDark ? colors.surfaceContainerLowest : Colors.white,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: isDark ? Colors.white.withValues(alpha: 0.08) : Colors.black.withValues(alpha: 0.06),
              ),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: isDark ? 0.2 : 0.03),
                  blurRadius: 10,
                  offset: const Offset(0, 4),
                ),
              ],
            ),
            child: ListView.separated(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: memory.length,
              separatorBuilder: (_, _) => Divider(height: 1, indent: 16, endIndent: 16, color: isDark ? Colors.grey[850] : Colors.grey[200]),
              itemBuilder: (context, index) {
                final key = memory.keys.elementAt(index);
                final value = memory[key];
                final readableKey = key
                    .split('_')
                    .map((w) => w.isNotEmpty ? '${w[0].toUpperCase()}${w.substring(1)}' : '')
                    .join(' ');

                return Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                  child: Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          color: colors.primary.withValues(alpha: 0.1),
                          shape: BoxShape.circle,
                        ),
                        child: Icon(Icons.bookmark_added_rounded, color: colors.primary, size: 18),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              readableKey,
                              style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              '$value',
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                                color: colors.primary,
                              ),
                            ),
                          ],
                        ),
                      ),
                      IconButton(
                        icon: const Icon(Icons.close_rounded, size: 18, color: Colors.grey),
                        tooltip: 'Forget fact',
                        onPressed: () async {
                          HapticFeedback.lightImpact();
                          await _memory.removeFact(key);
                          setState(() {});
                        },
                      ),
                    ],
                  ),
                );
              },
            ),
          ),
      ],
    );
  }

  void _showAddFactDialog() {
    final keyController = TextEditingController();
    final valueController = TextEditingController();

    showDialog(
      context: context,
      builder: (dCtx) {
        return AlertDialog(
          title: const Text('Add Memory Fact', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 17)),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: keyController,
                decoration: const InputDecoration(
                  labelText: 'Fact Name',
                  hintText: 'e.g. Current Weight, Target Bedtime',
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: valueController,
                decoration: const InputDecoration(
                  labelText: 'Value',
                  hintText: 'e.g. 78 kg, 11:00 PM, Calisthenics',
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dCtx),
              child: const Text('Cancel'),
            ),
            ElevatedButton(
              onPressed: () async {
                final k = keyController.text.trim().toLowerCase().replaceAll(' ', '_');
                final v = valueController.text.trim();
                if (k.isNotEmpty && v.isNotEmpty) {
                  final nav = Navigator.of(dCtx);
                  await _memory.setFact(k, v);
                  nav.pop();
                  if (mounted) setState(() {});
                }
              },
              child: const Text('Save Fact'),
            ),
          ],
        );
      },
    );
  }
}
