import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../services/remote_broadcast_service.dart';
import '../utils/theme.dart';
import '../widgets/sakura_background.dart';

class AdminBroadcastScreen extends StatefulWidget {
  const AdminBroadcastScreen({Key? key}) : super(key: key);

  @override
  State<AdminBroadcastScreen> createState() => _AdminBroadcastScreenState();
}

class _AdminBroadcastScreenState extends State<AdminBroadcastScreen> {
  final _supabase = Supabase.instance.client;

  final _titleController = TextEditingController();
  final _bodyController = TextEditingController();
  final _actionLabelController = TextEditingController();
  final _actionUrlController = TextEditingController();

  String _selectedType = 'announcement';
  String _selectedAudience = 'all';
  String _selectedDisplayFormat = 'popup';
  bool _isPublishing = false;
  bool _isLoadingBroadcasts = true;

  List<SystemBroadcast> _sentBroadcasts = [];

  final List<String> _types = ['announcement', 'update', 'promotion', 'alert', 'tip'];
  final List<String> _audiences = ['all', 'pro', 'free'];
  final List<Map<String, String>> _displayFormats = [
    {'id': 'popup', 'name': '🗂️ Modal Popup'},
    {'id': 'banner', 'name': '🔔 Top Banner Toast'},
    {'id': 'notif_bar', 'name': '📱 System Notification Bar'},
    {'id': 'full_dialog', 'name': '✨ Full-Screen Hero'},
  ];

  @override
  void initState() {
    super.initState();
    _fetchBroadcasts();
  }

  @override
  void dispose() {
    _titleController.dispose();
    _bodyController.dispose();
    _actionLabelController.dispose();
    _actionUrlController.dispose();
    super.dispose();
  }

  Future<void> _fetchBroadcasts() async {
    setState(() => _isLoadingBroadcasts = true);
    try {
      final response = await _supabase
          .from('system_broadcasts')
          .select()
          .order('created_at', ascending: false);

      setState(() {
        _sentBroadcasts = (response as List)
            .map((m) => SystemBroadcast.fromMap(m))
            .toList();
        _isLoadingBroadcasts = false;
      });
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error loading broadcasts: $e')),
        );
      }
      setState(() => _isLoadingBroadcasts = false);
    }
  }

  Future<void> _publishBroadcast() async {
    if (!_checkAdminAuth()) return;

    if (_titleController.text.trim().isEmpty || _bodyController.text.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please enter a title and message body.')),
      );
      return;
    }

    setState(() => _isPublishing = true);

    try {
      final newBroadcast = {
        'title': _titleController.text.trim(),
        'body': _bodyController.text.trim(),
        'type': _selectedType,
        'target_audience': _selectedAudience,
        'display_format': _selectedDisplayFormat,
        'action_label': _actionLabelController.text.trim().isEmpty
            ? null
            : _actionLabelController.text.trim(),
        'action_url': _actionUrlController.text.trim().isEmpty
            ? null
            : _actionUrlController.text.trim(),
        'is_active': true,
        'views_count': 0,
        'clicks_count': 0,
        'dismiss_count': 0,
        'created_at': DateTime.now().toIso8601String(),
      };

      await _supabase.from('system_broadcasts').insert(newBroadcast);

      _titleController.clear();
      _bodyController.clear();
      _actionLabelController.clear();
      _actionUrlController.clear();

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('🚀 Broadcast Published Successfully!'),
            backgroundColor: Colors.green,
          ),
        );
      }

      await _fetchBroadcasts();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Failed to publish broadcast: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _isPublishing = false);
    }
  }

  bool _checkAdminAuth() {
    final String? userEmail = _supabase.auth.currentUser?.email;
    final List<String> allowedAdmins = [
      'kianrasti@gmail.com',
      'kianrasti@outlook.com',
      'kian.rasti10@gmail.com',
      'kitech.master@gmail.com',
      'kian.rasti@std.yeditepe.edu.tr',
    ];

    if (userEmail == null || !allowedAdmins.contains(userEmail.toLowerCase())) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Access Denied: Account (${userEmail ?? "Guest"}) is not an authorized admin.'),
            backgroundColor: Colors.red,
          ),
        );
      }
      return false;
    }
    return true;
  }

  Future<void> _toggleBroadcastStatus(SystemBroadcast broadcast) async {
    if (!_checkAdminAuth()) return;

    final targetStatus = !broadcast.isActive;

    // Optimistically toggle locally for immediate UI response
    setState(() {
      final index = _sentBroadcasts.indexWhere((b) => b.id == broadcast.id);
      if (index != -1) {
        _sentBroadcasts[index] = SystemBroadcast(
          id: broadcast.id,
          title: broadcast.title,
          body: broadcast.body,
          type: broadcast.type,
          targetAudience: broadcast.targetAudience,
          displayFormat: broadcast.displayFormat,
          actionLabel: broadcast.actionLabel,
          actionUrl: broadcast.actionUrl,
          isActive: targetStatus,
          viewsCount: broadcast.viewsCount,
          clicksCount: broadcast.clicksCount,
          dismissCount: broadcast.dismissCount,
          createdAt: broadcast.createdAt,
          expiresAt: broadcast.expiresAt,
        );
      }
    });

    try {
      final response = await _supabase
          .from('system_broadcasts')
          .update({'is_active': targetStatus})
          .eq('id', broadcast.id)
          .select();

      if ((response as List).isEmpty) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('⚠️ Update failed: Supabase RLS policy blocked the update (0 rows affected). Enable UPDATE policy in Supabase.'),
              backgroundColor: Colors.orange,
              duration: Duration(seconds: 5),
            ),
          );
        }
        await _fetchBroadcasts(); // Revert local optimistic update
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error updating broadcast: $e')),
        );
      }
      await _fetchBroadcasts(); // Revert to remote state on error
    }
  }

  Future<void> _deleteBroadcast(String id) async {
    if (!_checkAdminAuth()) return;

    try {
      final response = await _supabase
          .from('system_broadcasts')
          .delete()
          .eq('id', id)
          .select();

      if ((response as List).isEmpty) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('⚠️ Delete failed: Supabase RLS policy blocked deletion. Enable DELETE policy in Supabase.'),
              backgroundColor: Colors.orange,
              duration: Duration(seconds: 5),
            ),
          );
        }
      } else {
        await _fetchBroadcasts();
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error deleting broadcast: $e')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).extension<AppThemeColors>()!;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Scaffold(
      appBar: AppBar(
        title: const Text(
          'Admin Broadcast Console',
          style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18),
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh_rounded),
            onPressed: _fetchBroadcasts,
          ),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Header Info Card
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: [colors.primary, Colors.indigo],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
                borderRadius: BorderRadius.circular(20),
              ),
              child: const Row(
                children: [
                  Icon(Icons.campaign_rounded, color: Colors.white, size: 36),
                  SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Remote Communication & Analytics',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        SizedBox(height: 4),
                        Text(
                          'Broadcast in-app announcements & track views, clicks, and CTR % in real-time.',
                          style: TextStyle(color: Colors.white70, fontSize: 12),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),

            const SizedBox(height: 24),
            const Text(
              'COMPOSE NEW BROADCAST',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w900,
                letterSpacing: 1.2,
                color: Colors.grey,
              ),
            ),
            const SizedBox(height: 12),

            // Form Box
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: isDark ? colors.surfaceContainerLowest : Colors.white,
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: isDark ? Colors.grey[800]! : Colors.grey[200]!),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  TextField(
                    controller: _titleController,
                    onChanged: (_) => setState(() {}),
                    decoration: const InputDecoration(
                      labelText: 'Broadcast Title',
                      prefixIcon: Icon(Icons.title_rounded),
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: _bodyController,
                    onChanged: (_) => setState(() {}),
                    maxLines: 3,
                    decoration: const InputDecoration(
                      labelText: 'Message Body Content',
                      alignLabelWithHint: true,
                    ),
                  ),
                  const SizedBox(height: 16),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: DropdownButtonFormField<String>(
                          value: _selectedType,
                          decoration: const InputDecoration(
                            labelText: 'Message Type',
                            contentPadding: EdgeInsets.symmetric(horizontal: 10, vertical: 10),
                          ),
                          isDense: true,
                          isExpanded: true,
                          items: _types.map((t) {
                            return DropdownMenuItem(
                              value: t,
                              child: Text(t.toUpperCase(), style: const TextStyle(fontSize: 12)),
                            );
                          }).toList(),
                          onChanged: (val) {
                            if (val != null) setState(() => _selectedType = val);
                          },
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: DropdownButtonFormField<String>(
                          value: _selectedAudience,
                          decoration: const InputDecoration(
                            labelText: 'Target Audience',
                            contentPadding: EdgeInsets.symmetric(horizontal: 10, vertical: 10),
                          ),
                          isDense: true,
                          isExpanded: true,
                          items: _audiences.map((a) {
                            return DropdownMenuItem(
                              value: a,
                              child: Text(
                                a == 'all' ? 'ALL USERS' : '${a.toUpperCase()} ONLY',
                                style: const TextStyle(fontSize: 12),
                              ),
                            );
                          }).toList(),
                          onChanged: (val) {
                            if (val != null) setState(() => _selectedAudience = val);
                          },
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  DropdownButtonFormField<String>(
                    value: _selectedDisplayFormat,
                    decoration: const InputDecoration(
                      labelText: 'Notification Display Format',
                      contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 12),
                    ),
                    isDense: true,
                    isExpanded: true,
                    items: _displayFormats.map((df) {
                      return DropdownMenuItem(
                        value: df['id'],
                        child: Text(df['name']!, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.bold)),
                      );
                    }).toList(),
                    onChanged: (val) {
                      if (val != null) setState(() => _selectedDisplayFormat = val);
                    },
                  ),
                  const SizedBox(height: 16),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _actionLabelController,
                          onChanged: (_) => setState(() {}),
                          decoration: const InputDecoration(
                            labelText: 'Action Button (Optional)',
                            hintText: 'e.g. Learn More',
                            contentPadding: EdgeInsets.symmetric(horizontal: 10, vertical: 12),
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: TextField(
                          controller: _actionUrlController,
                          decoration: const InputDecoration(
                            labelText: 'Action Link (Optional)',
                            hintText: 'https://...',
                            contentPadding: EdgeInsets.symmetric(horizontal: 10, vertical: 12),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 20),
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton.icon(
                      onPressed: _isPublishing ? null : _publishBroadcast,
                      icon: _isPublishing
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2),
                            )
                          : const Icon(Icons.send_rounded),
                      label: Text(_isPublishing ? 'Publishing...' : 'Publish Broadcast Now'),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: colors.primary,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(vertical: 16),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                      ),
                    ),
                  ),
                ],
              ),
            ),

            const SizedBox(height: 24),
            const Text(
              'LIVE PREVIEW',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w900,
                letterSpacing: 1.2,
                color: Colors.grey,
              ),
            ),
            const SizedBox(height: 12),
            _buildLivePreviewCard(colors, isDark),

            const SizedBox(height: 32),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text(
                  'SENT BROADCASTS & ANALYTICS',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w900,
                    letterSpacing: 1.2,
                    color: Colors.grey,
                  ),
                ),
                Text(
                  '${_sentBroadcasts.length} Messages',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                    color: colors.primary,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),

            if (_isLoadingBroadcasts)
              const Center(child: Padding(padding: EdgeInsets.all(24), child: CircularProgressIndicator()))
            else if (_sentBroadcasts.isEmpty)
              const Center(
                child: Padding(
                  padding: EdgeInsets.all(24),
                  child: Text('No broadcasts created yet.', style: TextStyle(color: Colors.grey)),
                ),
              )
            else
              ListView.separated(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                itemCount: _sentBroadcasts.length,
                separatorBuilder: (_, __) => const SizedBox(height: 12),
                itemBuilder: (ctx, idx) {
                  final b = _sentBroadcasts[idx];
                  return _buildBroadcastAnalyticsCard(b, colors, isDark);
                },
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildLivePreviewCard(AppThemeColors colors, bool isDark) {
    final title = _titleController.text.trim().isEmpty ? 'Broadcast Title Preview' : _titleController.text.trim();
    final body = _bodyController.text.trim().isEmpty ? 'Your remote message text body will appear here on users\' devices.' : _bodyController.text.trim();
    final actionLabel = _actionLabelController.text.trim();

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: isDark ? colors.surfaceContainerLowest : Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: colors.primary.withValues(alpha: 0.4), width: 1.5),
        boxShadow: [
          BoxShadow(
            color: colors.primary.withValues(alpha: 0.08),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: colors.primary.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(Icons.campaign_rounded, color: colors.primary, size: 20),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  title,
                  style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: colors.primary.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  '${_selectedDisplayFormat.toUpperCase()} • ${_selectedType.toUpperCase()}',
                  style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: colors.primary),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(body, style: TextStyle(color: isDark ? Colors.grey[300] : Colors.grey[700], fontSize: 13)),
          if (actionLabel.isNotEmpty) ...[
            const SizedBox(height: 14),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                onPressed: () {},
                style: ElevatedButton.styleFrom(
                  backgroundColor: colors.primary,
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  padding: const EdgeInsets.symmetric(vertical: 10),
                ),
                child: Text(actionLabel, style: const TextStyle(fontWeight: FontWeight.bold)),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildBroadcastAnalyticsCard(SystemBroadcast b, AppThemeColors colors, bool isDark) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: isDark ? colors.surfaceContainerLowest : Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: isDark ? Colors.grey[800]! : Colors.grey[200]!),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(b.title, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15)),
                    const SizedBox(height: 2),
                    Text(
                      'Audience: ${b.targetAudience.toUpperCase()} • Format: ${b.displayFormat.toUpperCase()} • ${b.type.toUpperCase()}',
                      style: const TextStyle(fontSize: 11, color: Colors.grey, fontWeight: FontWeight.bold),
                    ),
                  ],
                ),
              ),
              Switch(
                value: b.isActive,
                activeColor: Colors.green,
                onChanged: (_) => _toggleBroadcastStatus(b),
              ),
              IconButton(
                icon: const Icon(Icons.delete_outline_rounded, color: Colors.redAccent),
                onPressed: () => _deleteBroadcast(b.id),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(b.body, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12, color: Colors.grey)),
          const SizedBox(height: 14),

          // Real-time Analytics Pills
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: isDark ? Colors.grey[900] : Colors.grey[100],
              borderRadius: BorderRadius.circular(12),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceAround,
              children: [
                _buildMetricTile('Views', '${b.viewsCount}', Icons.remove_red_eye_rounded, Colors.blue),
                _buildMetricTile('Clicks', '${b.clicksCount}', Icons.touch_app_rounded, Colors.green),
                _buildMetricTile('CTR %', '${b.ctrPercent.toStringAsFixed(1)}%', Icons.insights_rounded, Colors.amber),
                _buildMetricTile('Dismisses', '${b.dismissCount}', Icons.close_rounded, Colors.redAccent),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildMetricTile(String label, String value, IconData icon, Color color) {
    return Column(
      children: [
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, color: color, size: 14),
            const SizedBox(width: 4),
            Text(value, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
          ],
        ),
        const SizedBox(height: 2),
        Text(label, style: const TextStyle(fontSize: 10, color: Colors.grey, fontWeight: FontWeight.w600)),
      ],
    );
  }
}
