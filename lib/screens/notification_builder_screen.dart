import 'dart:convert';
import 'package:flutter/material.dart';
import 'subscription_page.dart';
import 'package:provider/provider.dart';
import 'package:showcaseview/showcaseview.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/models.dart';
import '../providers/app_state.dart';
import '../services/ai_service.dart';
import '../services/database_service.dart';
import '../services/notification_service.dart';
import '../utils/theme.dart';

class NotificationBuilderScreen extends StatefulWidget {
  final Tracker tracker;

  const NotificationBuilderScreen({Key? key, required this.tracker})
    : super(key: key);

  @override
  State<NotificationBuilderScreen> createState() =>
      _NotificationBuilderScreenState();
}

class _NotificationBuilderScreenState extends State<NotificationBuilderScreen> {
  final TextEditingController _promptController = TextEditingController();
  final _exactAlarmKey = GlobalKey();
  bool _loading = false;
  Map<String, dynamic>? _generatedRoutine;
  bool? _exactAlarmsGranted; // null = not checked yet

  @override
  void initState() {
    super.initState();
    _generatedRoutine = widget.tracker.notificationRoutine != null
        ? jsonDecode(widget.tracker.notificationRoutine!)
        : null;
    _checkExactAlarmPermission();

    WidgetsBinding.instance.addPostFrameCallback((_) async {
      final prefs = await SharedPreferences.getInstance();
      final seen = prefs.getBool('tutorial_notif_seen') ?? false;
      if (!seen) {
        if (mounted) {
          ShowCaseWidget.of(context).startShowCase([_exactAlarmKey]);
          await prefs.setBool('tutorial_notif_seen', true);
        }
      }
    });
  }

  Future<void> _checkExactAlarmPermission() async {
    final granted = await NotificationService().canScheduleExactAlarms();
    if (mounted) setState(() => _exactAlarmsGranted = granted);
  }

  Future<void> _generateRoutine() async {
    final prompt = _promptController.text.trim();
    if (prompt.isEmpty) return;

    setState(() {
      _loading = true;
      _generatedRoutine = null;
    });

    final appState = Provider.of<AppState>(context, listen: false);

    // Ensure we have an API key for the selected provider
    final apiKey = appState.getActiveApiKey();
    if (apiKey == null || apiKey.isEmpty) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Please set an API key for ${appState.defaultProvider} in Settings.',
          ),
        ),
      );
      setState(() => _loading = false);
      return;
    }

    try {
      final result = await AIService.generateNotificationRoutine(
        prompt,
        widget.tracker.name,
        widget.tracker.description,
        appState.defaultProvider,
        appState.defaultModel,
        apiKey,
      );

      setState(() {
        _generatedRoutine = result;
      });
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Failed to generate routine: $e')));
    } finally {
      if (mounted) {
        setState(() => _loading = false);
      }
    }
  }

  Future<void> _saveRoutine() async {
    if (_generatedRoutine == null) return;

    setState(() => _loading = true);

    try {
      final appState = Provider.of<AppState>(context, listen: false);
      final updatedTracker = Tracker(
        id: widget.tracker.id,
        name: widget.tracker.name,
        description: widget.tracker.description,
        schema: widget.tracker.schema,
        notificationRoutine: jsonEncode(_generatedRoutine),
        notificationsEnabled: true,
        categoryId: widget.tracker.categoryId,
        pinned: widget.tracker.pinned,
        createdAt: widget.tracker.createdAt,
      );

      final isPro =
          appState.userTier == 'pro' || appState.userTier == 'advanced';

      await DatabaseService.instance.updateTracker(updatedTracker);
      final int count = await NotificationService().syncTrackerNotifications(
        updatedTracker,
        isPro: isPro,
      );
      await appState.fetchData();

      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            '✓ $count alarm(s) scheduled for ${widget.tracker.name}!',
          ),
          backgroundColor: Colors.green,
          duration: const Duration(seconds: 3),
        ),
      );
      Navigator.pop(context, true);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Failed to save routine: $e'),
          backgroundColor: Colors.red,
        ),
      );
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _disableNotifications() async {
    setState(() => _loading = true);

    try {
      final appState = Provider.of<AppState>(context, listen: false);
      final updatedTracker = Tracker(
        id: widget.tracker.id,
        name: widget.tracker.name,
        description: widget.tracker.description,
        schema: widget.tracker.schema,
        notificationRoutine: widget.tracker.notificationRoutine,
        notificationsEnabled: false,
        categoryId: widget.tracker.categoryId,
        pinned: widget.tracker.pinned,
        createdAt: widget.tracker.createdAt,
      );

      final isPro =
          appState.userTier == 'pro' || appState.userTier == 'advanced';

      await DatabaseService.instance.updateTracker(updatedTracker);
      await NotificationService().syncTrackerNotifications(
        updatedTracker,
        isPro: isPro,
      );
      await appState.fetchData();

      if (!mounted) return;
      Navigator.pop(context, true);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Failed to disable notifications: $e')),
      );
    } finally {
      if (mounted) {
        setState(() => _loading = false);
      }
    }
  }

  String _dayLabel(int dartWeekday) {
    const names = {
      1: 'Mon',
      2: 'Tue',
      3: 'Wed',
      4: 'Thu',
      5: 'Fri',
      6: 'Sat',
      7: 'Sun',
    };
    return names[dartWeekday] ?? '?';
  }

  Widget _buildRoutinePreview() {
    if (_generatedRoutine == null) return const SizedBox.shrink();

    final isDark = Theme.of(context).brightness == Brightness.dark;

    // New AI format: {schedule: [{hour, minute, days}], display: '...', message: '...'}
    final List<dynamic>? scheduleList =
        _generatedRoutine!['schedule'] as List<dynamic>?;
    final String displayLabel =
        (_generatedRoutine!['display'] as String?) ?? 'Custom schedule';
    final String message =
        (_generatedRoutine!['message'] as String?) ?? 'Time to log your entry!';

    return Container(
      margin: const EdgeInsets.only(top: 24),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: isDark ? AppTheme.surfaceDark : AppTheme.surfaceLight,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: isDark ? Colors.grey[800]! : Colors.grey[300]!,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.schedule, size: 20, color: AppTheme.primary),
              const SizedBox(width: 8),
              const Text(
                'Generated Schedule',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
              ),
            ],
          ),
          const SizedBox(height: 12),
          // Human-readable summary from AI
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              color: AppTheme.primary.withOpacity(0.1),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Row(
              children: [
                const Icon(Icons.repeat, size: 16, color: AppTheme.primary),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    displayLabel,
                    style: const TextStyle(
                      color: AppTheme.primary,
                      fontWeight: FontWeight.w600,
                      fontSize: 15,
                    ),
                  ),
                ),
              ],
            ),
          ),
          // Individual time slots
          if (scheduleList != null && scheduleList.isNotEmpty)
            ...scheduleList.map((e) {
              final slot = e as Map<String, dynamic>;
              final int h = (slot['hour'] as num?)?.toInt() ?? 9;
              final int m = (slot['minute'] as num?)?.toInt() ?? 0;
              final String ampm = h >= 12 ? 'PM' : 'AM';
              final int hour12 = h == 0 ? 12 : (h > 12 ? h - 12 : h);
              final String timeStr =
                  '$hour12:${m.toString().padLeft(2, '0')} $ampm';
              final List<dynamic> days = (slot['days'] as List<dynamic>?) ?? [];
              final String daysStr = days.isEmpty
                  ? 'Every day'
                  : days.map((d) => _dayLabel((d as num).toInt())).join(', ');
              return Padding(
                padding: const EdgeInsets.only(top: 8.0),
                child: Row(
                  children: [
                    const Icon(Icons.alarm, size: 16, color: Colors.grey),
                    const SizedBox(width: 8),
                    Text(
                      '$timeStr  ·  $daysStr',
                      style: const TextStyle(fontSize: 14),
                    ),
                  ],
                ),
              );
            }).toList(),
          const Divider(height: 24),
          const Text(
            'Notification Message:',
            style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
          ),
          const SizedBox(height: 4),
          Text(
            message,
            style: TextStyle(
              fontStyle: FontStyle.italic,
              color: isDark ? Colors.grey[400] : Colors.grey[600],
              fontSize: 14,
            ),
          ),
          const SizedBox(height: 20),
          SizedBox(
            width: double.infinity,
            height: 50,
            child: ElevatedButton(
              onPressed: _loading ? null : _saveRoutine,
              style: ElevatedButton.styleFrom(
                backgroundColor: AppTheme.primary,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              child: const Text(
                'Save & Schedule Alarms',
                style: TextStyle(fontSize: 16, color: Colors.white),
              ),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Scaffold(
      backgroundColor: isDark
          ? AppTheme.backgroundDark
          : AppTheme.backgroundLight,
      appBar: AppBar(
        title: const Text('Notification Builder'),
        backgroundColor: Colors.transparent,
        elevation: 0,
        actions: [
          if (widget.tracker.notificationsEnabled)
            IconButton(
              icon: const Icon(Icons.notifications_off, color: Colors.red),
              tooltip: 'Disable Notifications',
              onPressed: _loading ? null : _disableNotifications,
            ),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'When do you want to be reminded?',
              style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 8),
            Text(
              'Use natural language. For example:\n"Every weekday at 6 PM" or "Weekends at 9 AM and 8 PM".',
              style: TextStyle(
                color: isDark ? Colors.grey[400] : Colors.grey[600],
                fontSize: 14,
              ),
            ),
            const SizedBox(height: 24),
            TextField(
              controller: _promptController,
              maxLines: 3,
              readOnly: _loading,
              decoration: InputDecoration(
                filled: true,
                fillColor: isDark
                    ? AppTheme.surfaceDark
                    : AppTheme.surfaceLight,
                hintText: 'e.g., Remind me daily at 8:00 AM...',
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(16),
                  borderSide: BorderSide.none,
                ),
              ),
            ),
            const SizedBox(height: 16),
            SizedBox(
              width: double.infinity,
              height: 50,
              child: ElevatedButton.icon(
                onPressed: _loading ? null : _generateRoutine,
                icon: _loading
                    ? const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : const Icon(Icons.auto_awesome, color: Colors.white),
                label: Text(
                  _loading ? 'Generating...' : 'Generate Routine',
                  style: const TextStyle(fontSize: 16, color: Colors.white),
                ),
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppTheme.primary,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
              ),
            ),
            _buildRoutinePreview(),
            const SizedBox(height: 16),

            // ── Permission warning ──────────────────────────────────────────
            if (_exactAlarmsGranted == false)
              Container(
                margin: const EdgeInsets.only(bottom: 12),
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Colors.orange.withOpacity(0.15),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: Colors.orange.shade400),
                ),
                child: Row(
                  children: [
                    const Icon(
                      Icons.warning_amber_rounded,
                      color: Colors.orange,
                      size: 20,
                    ),
                    const SizedBox(width: 10),
                    const Expanded(
                      child: Text(
                        'Exact alarms need permission.\n'
                        'Go to Settings → Apps → FlexiTrack → '
                        'Alarms & Reminders → Allow.',
                        style: TextStyle(fontSize: 12),
                      ),
                    ),
                  ],
                ),
              ),


            const SizedBox(height: 8),


            const SizedBox(height: 32),
            const Divider(),
            const SizedBox(height: 24),
            _buildProGateSection(),
          ],
        ),
      ),
    );
  }

  Widget _buildProGateSection() {
    final appState = Provider.of<AppState>(context);
    final isPro = appState.userTier == 'pro' || appState.userTier == 'advanced';
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            const Text(
              'Premium Customization',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
            ),
            if (!isPro)
              const Icon(Icons.lock_rounded, size: 18, color: Colors.amber),
          ],
        ),
        const SizedBox(height: 16),
        Opacity(
          opacity: isPro ? 1.0 : 0.4,
          child: AbsorbPointer(
            absorbing: !isPro,
            child: Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: isDark ? AppTheme.surfaceDark : AppTheme.surfaceLight,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(
                  color: isDark ? Colors.grey[800]! : Colors.grey[300]!,
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      const Icon(
                        Icons.edit_notifications,
                        color: AppTheme.primary,
                      ),
                      const SizedBox(width: 8),
                      Text(
                        'Custom Message',
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          color: isDark ? Colors.white : Colors.black,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  const Text(
                    'Set a specific text to receive when this tracker triggers.',
                    style: TextStyle(fontSize: 12, color: Colors.grey),
                  ),
                  const SizedBox(height: 16),
                  Showcase(
                    key: _exactAlarmKey,
                    description:
                        'Pro Feature: Create custom AI-driven pings for your habits.',
                    child: ElevatedButton(
                      onPressed: () {
                        appState.logHighIntentClick('customize_notif');
                        if (!isPro) {
                          Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (context) => const SubscriptionPage(
                                featureName: 'Custom Notifications',
                              ),
                            ),
                          );
                        } else {
                          // Implement custom message editor
                        }
                      },
                      style: ElevatedButton.styleFrom(
                        backgroundColor: isPro
                            ? AppTheme.primary
                            : Colors.grey[800],
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      child: Text(
                        isPro ? 'Edit Message' : 'Unlock Custom Pings',
                        style: const TextStyle(color: Colors.white),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        if (!isPro)
          Padding(
            padding: const EdgeInsets.only(top: 12.0),
            child: TextButton(
              onPressed: () {
                appState.logHighIntentClick('customize_notif');
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (context) => const SubscriptionPage(
                      featureName: 'Custom Notifications',
                    ),
                  ),
                );
              },
              child: const Text('Why use custom messages?'),
            ),
          ),
      ],
    );
  }
}
