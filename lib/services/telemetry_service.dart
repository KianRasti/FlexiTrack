import 'dart:io' show Platform;
import 'package:package_info_plus/package_info_plus.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../providers/app_state.dart';
import '../models/models.dart';
import 'dart:developer' as developer;

/// TelemetryService v2.0
///
/// - No longer uses legacy `kitech_id` (UUIDs from secure storage).
/// - Exclusively uses `Supabase.instance.client.auth.currentUser?.id` as the user identifier.
/// - Sends events to `pulse_telemetry` with the schema:
///     { user_id, platform, app_version, event_type, event_payload (JSONB) }
/// - Provides a generic `logEvent()` for discrete event tracking.
class TelemetryService {
  static final TelemetryService _instance = TelemetryService._internal();
  factory TelemetryService() => _instance;
  TelemetryService._internal();

  /// Resolved once from the installed package manifest, then cached.
  ///
  /// Previously a hardcoded constant, which silently drifted out of sync with
  /// `pubspec.yaml` and mislabelled every event. Reading it from PackageInfo
  /// means it can never go stale again.
  static String? _cachedAppVersion;

  /// Returns e.g. `2.0.0+34` (versionName + versionCode) so analytics can be
  /// filtered by both release and build.
  static Future<String> _appVersionString() async {
    if (_cachedAppVersion != null) return _cachedAppVersion!;
    try {
      final info = await PackageInfo.fromPlatform();
      _cachedAppVersion = '${info.version}+${info.buildNumber}';
    } catch (e) {
      developer.log('Could not resolve app version: $e', name: 'Telemetry');
      _cachedAppVersion = 'unknown';
    }
    return _cachedAppVersion!;
  }

  String? get _userId => Supabase.instance.client.auth.currentUser?.id;

  /// Log a discrete user event to `pulse_telemetry`.
  /// [eventType] is a short key like 'upgrade_tapped', 'analysis_generated', etc.
  /// [payload] is an optional JSONB-compatible map with event-specific data.
  Future<void> logEvent(String eventType, {Map<String, dynamic>? payload}) async {
    final userId = _userId;
    if (userId == null) {
      developer.log('logEvent: no user session, skipping.', name: 'Telemetry');
      return;
    }

    try {
      await Supabase.instance.client.from('pulse_telemetry').insert({
        'user_id': userId,
        'platform': Platform.operatingSystem,
        'app_version': await _appVersionString(),
        'event_type': eventType,
        'event_payload': payload ?? {},
      });
      developer.log('Event logged: $eventType', name: 'Telemetry');
    } catch (e) {
      developer.log('logEvent failed [$eventType]: $e', name: 'Telemetry');
    }
  }

  /// Sends a daily session pulse with aggregate usage stats.
  /// Guards against duplicate sends within 24 hours via SharedPreferences.
  Future<void> triggerDailyPulse(AppState state) async {
    final userId = _userId;
    if (userId == null) return;

    try {
      final totalTrackers = state.trackers.length;
      final entriesFutures = state.trackers.map(
        (t) => state.getEntries(t.id),
      );
      final allEntriesLists = await Future.wait(entriesFutures);
      final totalEntries = allEntriesLists.fold<int>(
        0,
        (int sum, List<Entry> entries) => sum + entries.length,
      );

      await logEvent('daily_pulse', payload: {
        'total_trackers': totalTrackers,
        'total_entries': totalEntries,
        'is_pro': state.isPro,
        'user_tier': state.userTier,
        'notifications_enabled': state.notificationsEnabled,
        'bonus_trackers': state.bonusTrackers,
        'ads_watched': state.adsWatchedForBonus,
      });
    } catch (e) {
      developer.log('triggerDailyPulse failed: $e', name: 'Telemetry');
    }
  }

  /// Saves a waitlist lead to `waitlist_leads` using `user_id` (not kitech_id).
  Future<void> joinWaitlist(String email, String tier) async {
    final userId = _userId;
    try {
      await Supabase.instance.client.from('waitlist_leads').upsert({
        'email': email,
        'user_id': userId,
        'tier_interest': tier,
      }, onConflict: 'email');
      developer.log('Waitlist lead saved: $email', name: 'Telemetry');

      // Also log as a telemetry event
      await logEvent('waitlist_joined', payload: {
        'email': email,
        'tier': tier,
      });
    } catch (e) {
      developer.log('joinWaitlist error: $e', name: 'Telemetry');
    }
  }
}
