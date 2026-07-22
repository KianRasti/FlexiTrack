import 'dart:convert';
import 'dart:async';
import 'dart:developer' as developer;
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/data/latest_all.dart' as tz;
import 'package:timezone/timezone.dart' as tz;
import 'package:flutter_timezone/flutter_timezone.dart';
import '../models/models.dart';

const String _kChannelId = 'flexitrack_reminders';
const String _kChannelName = 'Tracker Reminders';
const String _kChannelDesc = 'On-time reminders for your personal trackers.';

class NotificationService {
  static final NotificationService _instance = NotificationService._internal();
  factory NotificationService() => _instance;
  NotificationService._internal();

  final FlutterLocalNotificationsPlugin _plugin =
      FlutterLocalNotificationsPlugin();
  bool _initialized = false;
  bool _usingUtcFallback = false;

  final StreamController<String> selectNotificationStream = StreamController<String>.broadcast();

  // ─── INIT ───────────────────────────────────────────────────────────────────
  Future<void> init() async {
    if (_initialized) return;

    tz.initializeTimeZones();
    try {
      final dynamic tzResult = await FlutterTimezone.getLocalTimezone();
      final String tzName = '$tzResult';
      try {
        tz.setLocalLocation(tz.getLocation(tzName));
        developer.log('Timezone → $tzName', name: 'Notif');
      } catch (e) {
        _usingUtcFallback = true;
        developer.log(
          'OS String "$tzName" not in IANA db. Using UTC-Math.',
          name: 'Notif',
        );
      }
    } catch (e) {
      _usingUtcFallback = true;
      developer.log(
        'LocalTimezone failure: $e. Using UTC-Math.',
        name: 'Notif',
      );
    }

    await _plugin.initialize(
      settings: const InitializationSettings(
        android: AndroidInitializationSettings('app_icon'),
        iOS: DarwinInitializationSettings(
          requestAlertPermission: true,
          requestBadgePermission: true,
          requestSoundPermission: true,
        ),
      ),
      onDidReceiveNotificationResponse: (NotificationResponse r) {
        developer.log('Tapped notification: ${r.payload}', name: 'Notif');
        final payload = r.payload;
        if (payload != null && payload.isNotEmpty) {
          try {
            final data = jsonDecode(payload);
            final trackerId = data['tracker_id'] as String?;
            if (trackerId != null) {
              selectNotificationStream.add(trackerId);
            }
          } catch (e) {
            developer.log('Error parsing tap payload: $e', name: 'Notif');
          }
        }
      },
    );

    final android = _plugin
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >();
    if (android != null) {
      await android.requestNotificationsPermission();
      await android.createNotificationChannel(
        const AndroidNotificationChannel(
          _kChannelId,
          _kChannelName,
          description: _kChannelDesc,
          importance: Importance.max,
          playSound: true,
        ),
      );
    }

    _initialized = true;
    developer.log('NotificationService ✓', name: 'Notif');
  }

  // ─── PERMISSION CHECK ───────────────────────────────────────────────────────
  /// Returns true if the device can schedule exact alarms.
  /// On Android 12+ this requires the user to grant "Alarms & Reminders"
  /// in Settings → Apps → Special App Access.
  Future<bool> canScheduleExactAlarms() async {
    if (!_initialized) await init();
    final android = _plugin
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >();
    if (android == null) return true; // iOS always ok
    return await android.canScheduleExactNotifications() ?? false;
  }

  // ─── SCHEDULE ───────────────────────────────────────────────────────────────
  /// Register recurring OS alarms from the AI-generated JSON routine.
  ///
  /// AI JSON format:
  /// ```json
  /// {
  ///   "schedule": [{"hour":9,"minute":0,"days":[1,2,3,4,5]}],
  ///   "display": "Weekdays at 9:00 AM",
  ///   "message": "Time to log!"
  /// }
  /// ```
  /// days: 1=Mon…7=Sun (matches Dart weekday). Empty = every day.
  ///
  /// Returns number of alarms registered.
  Future<int> syncTrackerNotifications(
    Tracker tracker, {
    bool isPro = false,
  }) async {
    if (!_initialized) await init();

    final int baseId = (tracker.id.hashCode.abs() % 100000) * 100;

    // Cancel existing alarms for this tracker.
    for (int i = 0; i < 100; i++) {
      await _plugin.cancel(id: baseId + i);
    }

    if (!tracker.notificationsEnabled ||
        tracker.notificationRoutine == null ||
        tracker.notificationRoutine!.isEmpty) {
      developer.log('Cleared alarms for "${tracker.name}".', name: 'Notif');
      return 0;
    }

    // Decide schedule mode: exact if permitted, inexact as reliable fallback.
    final bool exactOk = await canScheduleExactAlarms();
    final AndroidScheduleMode mode = exactOk
        ? AndroidScheduleMode.alarmClock
        : AndroidScheduleMode.inexact;
    developer.log(
      'Scheduling mode: ${exactOk ? "alarmClock (exact)" : "inexact (fallback)"}',
      name: 'Notif',
    );

    int scheduled = 0;
    try {
      final Map<String, dynamic> data =
          jsonDecode(tracker.notificationRoutine!) as Map<String, dynamic>;

      final List<dynamic>? scheduleList = data['schedule'] as List<dynamic>?;
      if (scheduleList == null || scheduleList.isEmpty) {
        developer.log('Empty schedule for "${tracker.name}".', name: 'Notif');
        return 0;
      }

      final String body = isPro
          ? (data['message'] as String? ?? 'Time to log your ${tracker.name}!')
          : "Don't forget to log your ${tracker.name} tracker! 📊";

      const NotificationDetails details = NotificationDetails(
        android: AndroidNotificationDetails(
          _kChannelId,
          _kChannelName,
          channelDescription: _kChannelDesc,
          importance: Importance.max,
          priority: Priority.high,
        ),
      );

      for (final dynamic entry in scheduleList) {
        final Map<String, dynamic> slot = entry as Map<String, dynamic>;
        final int hour = (slot['hour'] as num?)?.toInt() ?? 9;
        final int minute = (slot['minute'] as num?)?.toInt() ?? 0;

        // days: 1=Mon…7=Sun. Empty = every day.
        List<int> days = ((slot['days'] as List<dynamic>?) ?? [])
            .map((d) => (d as num).toInt())
            .toList();

        final bool isDaily = days.isEmpty || days.length == 7;
        final List<int> daysToLoop = isDaily ? [1] : days;

        for (final int dartWeekday in daysToLoop) {
          if (scheduled >= 100) break;

          final int notifId = baseId + scheduled;
          tz.TZDateTime scheduledDate;

          if (!_usingUtcFallback) {
            // Standard IANA timezone logic (99% of devices)
            final tz.TZDateTime now = tz.TZDateTime.now(tz.local);
            scheduledDate = tz.TZDateTime(
              tz.local,
              now.year,
              now.month,
              now.day,
              hour,
              minute,
            );

            if (isDaily) {
              if (!scheduledDate.isAfter(now)) {
                scheduledDate = scheduledDate.add(const Duration(days: 1));
              }
            } else {
              // Walk to next matching weekday that is in the future.
              int guard = 0;
              while (scheduledDate.weekday != dartWeekday ||
                  !scheduledDate.isAfter(now)) {
                scheduledDate = scheduledDate.add(const Duration(days: 1));
                if (++guard > 14) break;
              }
              if (guard > 14) continue;
            }
          } else {
            // Bulletproof UTC-Math fallback for the 1% unrecognized timezones
            final DateTime localNow = DateTime.now();
            DateTime nextLocal = DateTime(
              localNow.year,
              localNow.month,
              localNow.day,
              hour,
              minute,
            );

            if (isDaily) {
              if (!nextLocal.isAfter(localNow)) {
                nextLocal = nextLocal.add(const Duration(days: 1));
              }
            } else {
              int guard = 0;
              while (nextLocal.weekday != dartWeekday ||
                  !nextLocal.isAfter(localNow)) {
                nextLocal = nextLocal.add(const Duration(days: 1));
                if (++guard > 14) break;
              }
              if (guard > 14) continue;
            }

            final DateTime nextUtc = nextLocal.toUtc();
            // Explicitly create TZDateTime in UTC
            scheduledDate = tz.TZDateTime.utc(
              nextUtc.year,
              nextUtc.month,
              nextUtc.day,
              nextUtc.hour,
              nextUtc.minute,
            );
          }

          await _plugin.zonedSchedule(
            id: notifId,
            title: '${tracker.name} 🔔',
            body: body,
            scheduledDate: scheduledDate,
            notificationDetails: details,
            androidScheduleMode: mode,
            matchDateTimeComponents: isDaily
                ? DateTimeComponents.time
                : DateTimeComponents.dayOfWeekAndTime,
            payload: jsonEncode({'tracker_id': tracker.id}),
          );

          developer.log(
            'Alarm #$notifId (${isDaily ? "Daily" : _dayName(dartWeekday)} '
            '${hour.toString().padLeft(2, '0')}:${minute.toString().padLeft(2, '0')}) '
            'next: $scheduledDate (Fallback: $_usingUtcFallback)',
            name: 'Notif',
          );
          scheduled++;
        }
      }
      developer.log(
        '✓ $scheduled alarm(s) for "${tracker.name}"',
        name: 'Notif',
      );
    } catch (e, st) {
      developer.log('ERROR: $e\n$st', name: 'Notif');
      rethrow;
    }
    return scheduled;
  }

  /// Cancel all scheduled alarms for a specific tracker ID.
  Future<void> cancelTrackerNotifications(String trackerId) async {
    if (!_initialized) await init();

    final int baseId = (trackerId.hashCode.abs() % 100000) * 100;
    for (int i = 0; i < 100; i++) {
      await _plugin.cancel(id: baseId + i);
    }
    developer.log(
      'Cancelled all alarms for tracker ID: $trackerId',
      name: 'Notif',
    );
  }

  /// Cancel all scheduled alarms for this app.
  Future<void> cancelAllNotifications() async {
    if (!_initialized) await init();
    await _plugin.cancelAll();
    developer.log(
      'Cancelled all notifications (global cancel)',
      name: 'Notif',
    );
  }

  // ─── DIAGNOSTIC: ONE-SHOT ALARM ─────────────────────────────────────────────
  /// Schedule a single notification [secondsFromNow] seconds in the future.
  /// Use this to verify that zonedSchedule works on this device at all.
  Future<void> scheduleTestAlarm({int secondsFromNow = 60}) async {
    if (!_initialized) await init();

    final bool exactOk = await canScheduleExactAlarms();
    final AndroidScheduleMode mode = exactOk
        ? AndroidScheduleMode.alarmClock
        : AndroidScheduleMode.inexact;

    final tz.TZDateTime fireAt = tz.TZDateTime.now(
      tz.local,
    ).add(Duration(seconds: secondsFromNow));

    await _plugin.zonedSchedule(
      id: 88888,
      title: 'FlexiTrack Alarm Test ✔',
      body: 'zonedSchedule works! (${exactOk ? "exact" : "inexact"} mode)',
      scheduledDate: fireAt,
      notificationDetails: const NotificationDetails(
        android: AndroidNotificationDetails(
          _kChannelId,
          _kChannelName,
          channelDescription: _kChannelDesc,
          importance: Importance.max,
          priority: Priority.high,
        ),
      ),
      androidScheduleMode: mode,
      payload: '{"test": true}',
    );

    developer.log(
      'Test alarm scheduled for $fireAt (${exactOk ? "exact" : "inexact"})',
      name: 'Notif',
    );
  }

  // ─── ANALYSIS UNLOCK ALARM ──────────────────────────────────────────────────
  Future<void> scheduleAnalysisUnlockNotification(DateTime fireAt) async {
    if (!_initialized) await init();

    final bool exactOk = await canScheduleExactAlarms();
    final AndroidScheduleMode mode = exactOk
        ? AndroidScheduleMode.alarmClock
        : AndroidScheduleMode.inexact;

    tz.TZDateTime scheduledDate;
    if (!_usingUtcFallback) {
      scheduledDate = tz.TZDateTime.from(fireAt, tz.local);
    } else {
      final DateTime nextUtc = fireAt.toUtc();
      scheduledDate = tz.TZDateTime.utc(
        nextUtc.year,
        nextUtc.month,
        nextUtc.day,
        nextUtc.hour,
        nextUtc.minute,
      );
    }

    await _plugin.zonedSchedule(
      id: 99999, // Reserved ID for Analysis Unlock
      title: 'Free Analysis Unlocked! ✨',
      body: 'Your AI Analysis slot is ready. Generate new insights today.',
      scheduledDate: scheduledDate,
      notificationDetails: const NotificationDetails(
        android: AndroidNotificationDetails(
          _kChannelId,
          _kChannelName,
          channelDescription: _kChannelDesc,
          importance: Importance.max,
          priority: Priority.high,
        ),
      ),
      androidScheduleMode: mode,
    );

    developer.log(
      'Analysis Unlock scheduled for $scheduledDate',
      name: 'Notif',
    );
  }

  // ─── IMMEDIATE NOTIFICATION ─────────────────────────────────────────────────
  Future<void> showTestNotification(String trackerName) async {
    if (!_initialized) await init();
    await _plugin.show(
      id: 0,
      title: 'Test Notification ✔',
      body: 'Notifications are working for "$trackerName"!',
      notificationDetails: const NotificationDetails(
        android: AndroidNotificationDetails(
          _kChannelId,
          _kChannelName,
          channelDescription: _kChannelDesc,
          importance: Importance.max,
          priority: Priority.high,
        ),
      ),
    );
  }

  // ─── LIMIT REACHED ──────────────────────────────────────────────────────────
  Future<void> triggerLimitReachedNotification() async {
    if (!_initialized) await init();
    await _plugin.show(
      id: 99999,
      title: 'Tracker Limit Reached 🚀',
      body: "You've hit your free tracker limit. Tap to join the Pro Waitlist.",
      notificationDetails: const NotificationDetails(
        android: AndroidNotificationDetails(
          _kChannelId,
          _kChannelName,
          channelDescription: _kChannelDesc,
          importance: Importance.max,
          priority: Priority.high,
        ),
      ),
    );
  }

  Future<void> showInstantNotification(int id, String title, String body, {String? payload}) async {
    if (!_initialized) await init();
    await _plugin.show(
      id: id,
      title: title,
      body: body,
      notificationDetails: const NotificationDetails(
        android: AndroidNotificationDetails(
          _kChannelId,
          _kChannelName,
          channelDescription: _kChannelDesc,
          importance: Importance.max,
          priority: Priority.high,
          icon: 'app_icon',
        ),
        iOS: DarwinNotificationDetails(),
      ),
      payload: payload,
    );
  }

  // ─── HELPERS ────────────────────────────────────────────────────────────────
  String _dayName(int d) =>
      {
        1: 'Mon',
        2: 'Tue',
        3: 'Wed',
        4: 'Thu',
        5: 'Fri',
        6: 'Sat',
        7: 'Sun',
      }[d] ??
      '?';
}
