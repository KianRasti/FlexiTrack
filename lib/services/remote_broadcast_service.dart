import 'dart:async';
import 'dart:developer' as developer;
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:url_launcher/url_launcher.dart';
import '../providers/app_state.dart';
import '../utils/theme.dart';
import 'navigation_service.dart';

import 'notification_service.dart';

class SystemBroadcast {
  final String id;
  final String title;
  final String body;
  final String type; // announcement, update, promotion, alert, tip
  final String targetAudience; // all, pro, free
  final String displayFormat; // popup, banner, notif_bar, full_dialog
  final String? actionLabel;
  final String? actionUrl;
  final bool isActive;
  final int viewsCount;
  final int clicksCount;
  final int dismissCount;
  final DateTime createdAt;
  final DateTime? expiresAt;

  SystemBroadcast({
    required this.id,
    required this.title,
    required this.body,
    required this.type,
    required this.targetAudience,
    this.displayFormat = 'popup',
    this.actionLabel,
    this.actionUrl,
    required this.isActive,
    required this.viewsCount,
    required this.clicksCount,
    required this.dismissCount,
    required this.createdAt,
    this.expiresAt,
  });

  factory SystemBroadcast.fromMap(Map<String, dynamic> map) {
    return SystemBroadcast(
      id: map['id']?.toString() ?? '',
      title: map['title']?.toString() ?? '',
      body: map['body']?.toString() ?? '',
      type: map['type']?.toString() ?? 'announcement',
      targetAudience: map['target_audience']?.toString() ?? 'all',
      displayFormat: map['display_format']?.toString() ?? 'popup',
      actionLabel: map['action_label']?.toString(),
      actionUrl: map['action_url']?.toString(),
      isActive: map['is_active'] ?? true,
      viewsCount: map['views_count'] ?? 0,
      clicksCount: map['clicks_count'] ?? 0,
      dismissCount: map['dismiss_count'] ?? 0,
      createdAt: DateTime.tryParse(map['created_at']?.toString() ?? '') ?? DateTime.now(),
      expiresAt: map['expires_at'] != null ? DateTime.tryParse(map['expires_at'].toString()) : null,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'title': title,
      'body': body,
      'type': type,
      'target_audience': targetAudience,
      'display_format': displayFormat,
      'action_label': actionLabel,
      'action_url': actionUrl,
      'is_active': isActive,
      'views_count': viewsCount,
      'clicks_count': clicksCount,
      'dismiss_count': dismissCount,
      'created_at': createdAt.toIso8601String(),
    };
  }

  double get ctrPercent => viewsCount > 0 ? (clicksCount / viewsCount) * 100 : 0.0;
}

class RemoteBroadcastService {
  static final RemoteBroadcastService instance = RemoteBroadcastService._init();
  RemoteBroadcastService._init();

  final _supabase = Supabase.instance.client;
  RealtimeChannel? _broadcastChannel;
  Set<String> _seenBroadcastIds = {};

  Future<void> init(BuildContext context, AppState appState) async {
    await _loadSeenIds();
    if (!context.mounted) return;
    await checkActiveBroadcasts(context, appState);
    if (!context.mounted) return;
    _listenForRealtimeBroadcasts(context, appState);
  }

  Future<void> _loadSeenIds() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      _seenBroadcastIds = (prefs.getStringList('seen_broadcast_ids') ?? []).toSet();
    } catch (e) {
      developer.log('Error loading seen broadcast IDs: $e', name: 'RemoteBroadcastService');
    }
  }

  Future<void> _markSeen(String broadcastId) async {
    try {
      _seenBroadcastIds.add(broadcastId);
      final prefs = await SharedPreferences.getInstance();
      await prefs.setStringList('seen_broadcast_ids', _seenBroadcastIds.toList());
    } catch (e) {
      developer.log('Error saving seen broadcast ID: $e', name: 'RemoteBroadcastService');
    }
  }

  Future<void> checkActiveBroadcasts(BuildContext context, AppState appState) async {
    try {
      final response = await _supabase
          .from('system_broadcasts')
          .select()
          .eq('is_active', true)
          .order('created_at', ascending: false);

      final List<SystemBroadcast> broadcasts =
          (response as List).map((m) => SystemBroadcast.fromMap(m)).toList();

      for (var b in broadcasts) {
        if (_seenBroadcastIds.contains(b.id)) continue;
        if (b.expiresAt != null && b.expiresAt!.isBefore(DateTime.now())) continue;

        // Audience filter
        if (b.targetAudience == 'pro' && !appState.isPro) continue;
        if (b.targetAudience == 'free' && appState.isPro) continue;

        if (context.mounted) {
          _displayBroadcast(context, b);
          await _markSeen(b.id);
          await logBroadcastView(b.id);
          break; // Show one broadcast at a time
        }
      }
    } catch (e) {
      developer.log('Error checking active broadcasts: $e', name: 'RemoteBroadcastService');
    }
  }

  void _listenForRealtimeBroadcasts(BuildContext context, AppState appState) {
    try {
      _broadcastChannel?.unsubscribe();
      _broadcastChannel = _supabase.channel('public:system_broadcasts').onPostgresChanges(
        event: PostgresChangeEvent.insert,
        schema: 'public',
        table: 'system_broadcasts',
        callback: (payload) {
          final newRecord = payload.newRecord;
          if (newRecord.isEmpty) return;

          final broadcast = SystemBroadcast.fromMap(newRecord);
          if (!broadcast.isActive) return;
          if (_seenBroadcastIds.contains(broadcast.id)) return;
          if (broadcast.targetAudience == 'pro' && !appState.isPro) return;
          if (broadcast.targetAudience == 'free' && appState.isPro) return;

          final currentContext = NavigationService.navigatorKey.currentContext ?? context;
          if (currentContext.mounted) {
            _displayBroadcast(currentContext, broadcast);
            _markSeen(broadcast.id);
            logBroadcastView(broadcast.id);
          }
        },
      )..subscribe();
    } catch (e) {
      developer.log('Error subscribing to realtime broadcasts: $e', name: 'RemoteBroadcastService');
    }
  }

  void _displayBroadcast(BuildContext context, SystemBroadcast broadcast) {
    final colors = Theme.of(context).extension<AppThemeColors>()!;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    IconData typeIcon = Icons.notifications_active_rounded;
    Color typeColor = colors.primary;

    switch (broadcast.type) {
      case 'update':
        typeIcon = Icons.system_update_rounded;
        typeColor = Colors.blueAccent;
        break;
      case 'promotion':
        typeIcon = Icons.auto_awesome;
        typeColor = Colors.amber;
        break;
      case 'alert':
        typeIcon = Icons.warning_amber_rounded;
        typeColor = Colors.orange;
        break;
      case 'tip':
        typeIcon = Icons.lightbulb_outline_rounded;
        typeColor = Colors.purpleAccent;
        break;
    }

    switch (broadcast.displayFormat) {
      case 'banner':
        _showTopBanner(context, broadcast, colors, isDark, typeIcon, typeColor);
        break;
      case 'notif_bar':
        _showNotificationBarTray(broadcast);
        break;
      case 'full_dialog':
        _showFullHeroDialog(context, broadcast, colors, isDark, typeIcon, typeColor);
        break;
      case 'popup':
      default:
        _showBottomSheetModal(context, broadcast, colors, isDark, typeIcon, typeColor);
        break;
    }
  }

  void _showNotificationBarTray(SystemBroadcast broadcast) {
    try {
      NotificationService().showInstantNotification(
        broadcast.id.hashCode,
        broadcast.title,
        broadcast.body,
      );
    } catch (e) {
      developer.log('Error showing notification bar tray: $e', name: 'RemoteBroadcastService');
    }
  }

  void _showTopBanner(
    BuildContext context,
    SystemBroadcast broadcast,
    AppThemeColors colors,
    bool isDark,
    IconData typeIcon,
    Color typeColor,
  ) {
    final scaffoldMessenger = ScaffoldMessenger.of(context);
    scaffoldMessenger.clearMaterialBanners();

    Timer? autoDismissTimer;
    autoDismissTimer = Timer(const Duration(milliseconds: 3500), () {
      if (context.mounted) {
        scaffoldMessenger.hideCurrentMaterialBanner();
      }
    });

    scaffoldMessenger.showMaterialBanner(
      MaterialBanner(
        elevation: 6,
        padding: const EdgeInsets.all(16),
        backgroundColor: isDark ? colors.surfaceContainerLowest : Colors.white,
        leading: CircleAvatar(
          backgroundColor: typeColor.withValues(alpha: 0.2),
          child: Icon(typeIcon, color: typeColor, size: 20),
        ),
        content: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              broadcast.title,
              style: TextStyle(
                fontWeight: FontWeight.bold,
                fontSize: 14,
                color: isDark ? Colors.white : Colors.black,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              broadcast.body,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 12,
                color: isDark ? Colors.grey[300] : Colors.grey[800],
              ),
            ),
          ],
        ),
        actions: [
          IconButton(
            onPressed: () {
              autoDismissTimer?.cancel();
              scaffoldMessenger.hideCurrentMaterialBanner();
              logBroadcastDismiss(broadcast.id);
            },
            icon: const Icon(Icons.close_rounded, size: 20),
            tooltip: 'Close',
          ),
          if (broadcast.actionLabel != null && broadcast.actionLabel!.isNotEmpty)
            ElevatedButton(
              onPressed: () async {
                autoDismissTimer?.cancel();
                scaffoldMessenger.hideCurrentMaterialBanner();
                await logBroadcastClick(broadcast.id);
                if (broadcast.actionUrl != null && broadcast.actionUrl!.isNotEmpty) {
                  final uri = Uri.parse(broadcast.actionUrl!);
                  if (await canLaunchUrl(uri)) {
                    await launchUrl(uri, mode: LaunchMode.externalApplication);
                  }
                }
              },
              style: ElevatedButton.styleFrom(
                backgroundColor: colors.primary,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
              ),
              child: Text(broadcast.actionLabel!),
            ),
        ],
      ),
    );
  }

  void _showFullHeroDialog(
    BuildContext context,
    SystemBroadcast broadcast,
    AppThemeColors colors,
    bool isDark,
    IconData typeIcon,
    Color typeColor,
  ) {
    showDialog(
      context: context,
      builder: (ctx) => Dialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
        child: Container(
          width: MediaQuery.of(context).size.width * 0.9,
          padding: const EdgeInsets.all(24),
          decoration: BoxDecoration(
            color: isDark ? colors.surfaceContainerLowest : Colors.white,
            borderRadius: BorderRadius.circular(28),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 70,
                height: 70,
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: [typeColor, typeColor.withValues(alpha: 0.7)],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                  shape: BoxShape.circle,
                ),
                child: Icon(typeIcon, color: Colors.white, size: 36),
              ),
              const SizedBox(height: 16),
              Text(
                broadcast.title,
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: typeColor.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  broadcast.type.toUpperCase(),
                  style: TextStyle(fontSize: 10, fontWeight: FontWeight.w900, color: typeColor),
                ),
              ),
              const SizedBox(height: 16),
              Text(
                broadcast.body,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 14,
                  height: 1.5,
                  color: isDark ? Colors.grey[300] : Colors.grey[800],
                ),
              ),
              const SizedBox(height: 24),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  onPressed: () async {
                    Navigator.pop(ctx);
                    await logBroadcastClick(broadcast.id);
                    if (broadcast.actionUrl != null && broadcast.actionUrl!.isNotEmpty) {
                      final uri = Uri.parse(broadcast.actionUrl!);
                      if (await canLaunchUrl(uri)) {
                        await launchUrl(uri, mode: LaunchMode.externalApplication);
                      }
                    }
                  },
                  style: ElevatedButton.styleFrom(
                    backgroundColor: colors.primary,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                  ),
                  child: Text(
                    broadcast.actionLabel ?? 'Got It',
                    style: const TextStyle(fontWeight: FontWeight.bold),
                  ),
                ),
              ),
              const SizedBox(height: 8),
              TextButton(
                onPressed: () {
                  Navigator.pop(ctx);
                  logBroadcastDismiss(broadcast.id);
                },
                child: const Text('Dismiss'),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _showBottomSheetModal(
    BuildContext context,
    SystemBroadcast broadcast,
    AppThemeColors colors,
    bool isDark,
    IconData typeIcon,
    Color typeColor,
  ) {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (ctx) => Container(
        margin: const EdgeInsets.all(16),
        padding: const EdgeInsets.all(24),
        decoration: BoxDecoration(
          color: isDark ? colors.surfaceContainerLowest : Colors.white,
          borderRadius: BorderRadius.circular(24),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.15),
              blurRadius: 20,
              offset: const Offset(0, 8),
            ),
          ],
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: typeColor.withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Icon(typeIcon, color: typeColor, size: 24),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        broadcast.title,
                        style: const TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      Text(
                        broadcast.type.toUpperCase(),
                        style: TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.w900,
                          color: typeColor,
                          letterSpacing: 1.2,
                        ),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.close_rounded),
                  onPressed: () {
                    Navigator.pop(ctx);
                    logBroadcastDismiss(broadcast.id);
                  },
                ),
              ],
            ),
            const SizedBox(height: 16),
            Text(
              broadcast.body,
              style: TextStyle(
                fontSize: 14,
                height: 1.5,
                color: isDark ? Colors.grey[300] : Colors.grey[800],
              ),
            ),
            const SizedBox(height: 24),
            Row(
              children: [
                Expanded(
                  child: TextButton(
                    onPressed: () {
                      Navigator.pop(ctx);
                      logBroadcastDismiss(broadcast.id);
                    },
                    child: const Text('Dismiss'),
                  ),
                ),
                if (broadcast.actionLabel != null && broadcast.actionLabel!.isNotEmpty) ...[
                  const SizedBox(width: 12),
                  Expanded(
                    flex: 2,
                    child: ElevatedButton(
                      onPressed: () async {
                        Navigator.pop(ctx);
                        await logBroadcastClick(broadcast.id);
                        if (broadcast.actionUrl != null && broadcast.actionUrl!.isNotEmpty) {
                          final uri = Uri.parse(broadcast.actionUrl!);
                          if (await canLaunchUrl(uri)) {
                            await launchUrl(uri, mode: LaunchMode.externalApplication);
                          }
                        }
                      },
                      style: ElevatedButton.styleFrom(
                        backgroundColor: colors.primary,
                        foregroundColor: Colors.white,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                        padding: const EdgeInsets.symmetric(vertical: 14),
                      ),
                      child: Text(
                        broadcast.actionLabel!,
                        style: const TextStyle(fontWeight: FontWeight.bold),
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ],
        ),
      ),
    );
  }

  // ── Analytics Logging ──────────────────────────────────────────────────

  Future<void> logBroadcastView(String broadcastId) async {
    try {
      await _supabase.rpc('increment_broadcast_views', params: {'b_id': broadcastId}).catchError((_) async {
        // Fallback standard update if RPC doesn't exist
        final current = await _supabase
            .from('system_broadcasts')
            .select('views_count')
            .eq('id', broadcastId)
            .maybeSingle();
        if (current != null) {
          final int count = (current['views_count'] ?? 0) + 1;
          await _supabase
              .from('system_broadcasts')
              .update({'views_count': count}).eq('id', broadcastId);
        }
      });
    } catch (e) {
      developer.log('Error logging view analytics: $e', name: 'RemoteBroadcastService');
    }
  }

  Future<void> logBroadcastClick(String broadcastId) async {
    try {
      await _supabase.rpc('increment_broadcast_clicks', params: {'b_id': broadcastId}).catchError((_) async {
        final current = await _supabase
            .from('system_broadcasts')
            .select('clicks_count')
            .eq('id', broadcastId)
            .maybeSingle();
        if (current != null) {
          final int count = (current['clicks_count'] ?? 0) + 1;
          await _supabase
              .from('system_broadcasts')
              .update({'clicks_count': count}).eq('id', broadcastId);
        }
      });
    } catch (e) {
      developer.log('Error logging click analytics: $e', name: 'RemoteBroadcastService');
    }
  }

  Future<void> logBroadcastDismiss(String broadcastId) async {
    try {
      await _supabase.rpc('increment_broadcast_dismiss', params: {'b_id': broadcastId}).catchError((_) async {
        final current = await _supabase
            .from('system_broadcasts')
            .select('dismiss_count')
            .eq('id', broadcastId)
            .maybeSingle();
        if (current != null) {
          final int count = (current['dismiss_count'] ?? 0) + 1;
          await _supabase
              .from('system_broadcasts')
              .update({'dismiss_count': count}).eq('id', broadcastId);
        }
      });
    } catch (e) {
      developer.log('Error logging dismiss analytics: $e', name: 'RemoteBroadcastService');
    }
  }

  void dispose() {
    _broadcastChannel?.unsubscribe();
    _broadcastChannel = null;
  }
}
