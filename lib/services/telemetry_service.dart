import 'dart:convert';
import 'dart:io' show Platform; // Added for dynamic platform detection
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:uuid/uuid.dart';
import 'package:supabase_flutter/supabase_flutter.dart'; // 1. Replaced http with Supabase
import '../providers/app_state.dart';
import 'dart:developer' as developer;

class TelemetryService {
  static final TelemetryService _instance = TelemetryService._internal();
  factory TelemetryService() => _instance;
  TelemetryService._internal();

  final _storage = const FlutterSecureStorage();
  late String _kitechId;
  bool _isInit = false;

  String? get kitechId => _isInit ? _kitechId : null;

  Future<void> init() async {
    if (_isInit) return;

    String? id = await _storage.read(key: 'kitech_id');
    if (id == null) {
      id = const Uuid().v4();
      await _storage.write(key: 'kitech_id', value: id);
    }
    _kitechId = id;
    _isInit = true;
    developer.log(
      'Telemetry initialized with ID: $_kitechId',
      name: 'Telemetry',
    );
  }

  Future<void> triggerDailyPulse(AppState state) async {
    if (!_isInit) await init();

    final prefs = await SharedPreferences.getInstance();
    final lastPulseRaw = prefs.getString('last_pulse_timestamp');

    if (lastPulseRaw != null) {
      final lastPulse = DateTime.parse(lastPulseRaw);
      final now = DateTime.now();
      if (now.difference(lastPulse).inHours < 24) {
        developer.log(
          'Pulse already sent within 24 hours. Skipping.',
          name: 'Telemetry',
        );
        return;
      }
    }

    try {
      await _sendPulse(state);
      await prefs.setString(
        'last_pulse_timestamp',
        DateTime.now().toIso8601String(),
      );
    } catch (e) {
      developer.log('Failed to send pulse: $e', name: 'Telemetry', error: e);
    }
  }

  // 2. Updated to push Waitlist leads directly to Supabase
  Future<void> joinWaitlist(String email, String tier) async {
    if (!_isInit) await init();

    try {
      await Supabase.instance.client.from('waitlist_leads').insert({
        "email": email,
        "kitech_id": _kitechId,
        "tier_interest": tier,
        // joined_at is handled automatically by Supabase DEFAULT now()
      });
      developer.log('Waitlist Lead Saved to Cloud', name: 'Telemetry');
    } catch (e) {
      developer.log('Waitlist Error: $e', name: 'Telemetry');
    }
  }

  Future<void> _sendPulse(AppState state) async {
    // Collect usage stats
    int totalTrackers = state.trackers.length;
    Map<String, int> trackersByCategory = {};
    for (var tracker in state.trackers) {
      final catId = tracker.categoryId ?? 'unknown';
      trackersByCategory[catId] = (trackersByCategory[catId] ?? 0) + 1;
    }

    // 3. OPTIMIZATION: Concurrent Future Execution
    // Previously: Awaited each DB call sequentially inside a loop (slow).
    // Now: Fires all DB requests at once and waits for them to resolve together (fast).
    final entriesFutures = state.trackers.map((t) => state.getEntriesForTracker(t.id));
    final allEntriesLists = await Future.wait(entriesFutures);
    final totalEntries = allEntriesLists.fold<int>(0, (sum, list) => sum + list.length);

    // 4. Dynamic Platform Detection
    final currentPlatform = Platform.operatingSystem;

    final Map<String, dynamic> payload = {
      "header": <String, dynamic>{
        "kitech_id": _kitechId,
        "timestamp": DateTime.now().toUtc().toIso8601String(),
        "app_version": "1.0.0-beta.1",
        "platform": currentPlatform, 
        "region": "TR", 
      },
      "usage_stats": {
        "total_active_trackers": totalTrackers,
        "trackers_by_category": trackersByCategory,
        "total_entries_logged": totalEntries,
        "last_7_days_activity": [0, 0, 0, 0, 0, 0, 0], // Stub
      },
      "engagement_metrics": {
        "analysis_page_views": 0, // Stubs for now
        "pro_modal_impressions": 0,
        "avg_session_duration_seconds": 0,
        "feedback_submitted": false,
      },
      "revenue_intent": <String, dynamic>{
        "tier_interest": state.userTier,
        "waitlist_status": "none",
        "pro_feature_clicks": [
          if (state.customizeNotifClicked > 0) "customize_notif",
          if (state.exportJsonClicked > 0) "export_json",
        ],
        "high_intent_clicks": {
          "customize_notif_clicked": state.customizeNotifClicked,
          "export_json_clicked": state.exportJsonClicked,
        },
      },
      "notification_stats": {
        "notifications_enabled": state.notificationsEnabled,
        "failed_deliveries": state.failedDeliveries,
        "mode_preference": state.userTier == 'free'
            ? 'default'
            : (state.userTier == 'advanced' ? 'custom' : 'ai-smart'),
      },
      "monetization_funnel": {
        "limit_reached_events": {
          "tracker_limit": state.trackerLimitReached,
          "analysis_limit": state.analysisLimitReached,
        },
        "conversions": {
          "ads_watched_for_bonus": state.adsWatchedForBonus,
          "waitlist_signups": state.waitlistSignups,
          "abandoned_at_limit": state.abandonedAtLimit,
        },
      },
    };

    // 5. Supabase Push Logic
    try {
      await Supabase.instance.client.from('pulse_telemetry').insert({
        "kitech_id": _kitechId,
        "platform": payload['header']['platform'],
        "app_version": payload['header']['app_version'],
        "usage_stats": payload['usage_stats'],
        "engagement_metrics": payload['engagement_metrics'],
        "revenue_intent": payload['revenue_intent'],
        "monetization_funnel": payload['monetization_funnel'],
      });
      developer.log('Pulse Pushed to Supabase', name: 'Telemetry');
    } catch (e) {
      developer.log('Pulse Push Failed: $e', name: 'Telemetry');
    }
  }
}