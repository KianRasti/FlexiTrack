import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:showcaseview/showcaseview.dart';
import '../providers/app_state.dart';
import '../services/ai_service.dart';
import '../services/database_service.dart';
import '../services/notification_service.dart';
import '../models/models.dart';
import '../utils/theme.dart';
import '../services/purchases_service.dart';
import '../services/ad_service.dart';
import '../utils/error_mapper.dart';
import '../widgets/flexi_error_ui.dart';

class NotificationBuilderScreen extends StatefulWidget {
  final Tracker tracker;

  const NotificationBuilderScreen({super.key, required this.tracker});

  @override
  State<NotificationBuilderScreen> createState() =>
      _NotificationBuilderScreenState();
}

class _NotificationBuilderScreenState extends State<NotificationBuilderScreen> {
  final TextEditingController _promptController = TextEditingController();
  bool _loading = false;
  Map<String, dynamic>? _generatedRoutine;
  bool _notificationsEnabled = false;
  bool? _exactAlarmsGranted;
  final GlobalKey _exactAlarmKey = GlobalKey();

  @override
  void initState() {
    super.initState();
    _notificationsEnabled = widget.tracker.notificationsEnabled;
    _checkPermissions();
    if (widget.tracker.notificationRoutine != null) {
      try {
        _generatedRoutine = jsonDecode(widget.tracker.notificationRoutine!);
      } catch (_) {}
    }
  }

  Future<void> _checkPermissions() async {
    final granted = await NotificationService().canScheduleExactAlarms();
    if (mounted) {
      setState(() {
        _exactAlarmsGranted = granted;
      });
    }
  }

  Future<void> _generateRoutine() async {
    final prompt = _promptController.text.trim();
    if (prompt.isEmpty) return;

    final appState = Provider.of<AppState>(context, listen: false);

    // Check monetization limits (2 free per tracker)
    if (!appState.canGenerateRoutine(widget.tracker)) {
      setState(() => _loading = true);
      final bool adSuccess = await AdService.instance.showRewardedAd(
        onRewardEarned: () {
          // Reward earned logic is inside _generateRoutine when it successfully completes/saves
        },
        onFailed: () {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('No ads available currently. Please try again later or upgrade.'),
              backgroundColor: Colors.orange,
            ),
          );
        },
      );

      if (adSuccess) {
        _generateRoutine();
      } else {
        if (mounted) setState(() => _loading = false);
      }
      return;
    }

    setState(() {
      _loading = true;
      _generatedRoutine = null;
    });

    try {
      final result = await AIService.generateNotificationRoutine(
        prompt,
        widget.tracker.name,
        widget.tracker.description,
        appState.isPro,
      );

      // Increment routine count (tracked per-tracker in DB)
      await appState.incrementRoutineCount(widget.tracker);

      setState(() {
        _generatedRoutine = result;
      });
    } catch (e) {
      if (!mounted) return;
      FlexiUI.showErrorSnackBar(
        context,
        message: 'Failed to generate routine: ${ErrorMapper.map(e)}',
      );
    } finally {
      if (mounted) {
        setState(() => _loading = false);
      }
    }
  }

  Future<void> _saveRoutine({bool popOnSave = true}) async {
    if (_generatedRoutine == null) return;

    setState(() => _loading = true);

    try {
      final appState = Provider.of<AppState>(context, listen: false);
      final updatedTracker = Tracker(
        id: widget.tracker.id,
        name: widget.tracker.name,
        description: widget.tracker.description,
        fields: widget.tracker.fields,
        notificationRoutine: jsonEncode(_generatedRoutine),
        notificationsEnabled: true,
        categoryId: widget.tracker.categoryId,
        pinned: widget.tracker.pinned,
        notificationType: widget.tracker.notificationType,
        customMsgText: widget.tracker.customMsgText,
        scheduledTime: widget.tracker.scheduledTime,
        sharableId: widget.tracker.sharableId,
        routinesGenerated: widget.tracker.routinesGenerated,
        createdAt: widget.tracker.createdAt,
      );

      final isPro = appState.isPro;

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
      if (mounted) {
        setState(() => _notificationsEnabled = true);
      }
      if (popOnSave) {
        Navigator.pop(context, true);
      }
    } catch (e) {
      if (!mounted) return;
      FlexiUI.showErrorSnackBar(
        context,
        message: 'Failed to save routine: ${ErrorMapper.map(e)}',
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
        fields: widget.tracker.fields,
        notificationRoutine: widget.tracker.notificationRoutine,
        notificationsEnabled: false,
        categoryId: widget.tracker.categoryId,
        pinned: widget.tracker.pinned,
        notificationType: widget.tracker.notificationType,
        customMsgText: widget.tracker.customMsgText,
        scheduledTime: widget.tracker.scheduledTime,
        sharableId: widget.tracker.sharableId,
        routinesGenerated: widget.tracker.routinesGenerated,
        createdAt: widget.tracker.createdAt,
      );

      final isPro = appState.isPro;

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
      FlexiUI.showErrorSnackBar(
        context,
        message: 'Failed to disable notifications: ${ErrorMapper.map(e)}',
      );
    } finally {
      if (mounted) {
        setState(() => _loading = false);
      }
    }
  }

  void _toggleDay(int day) {
    if (_generatedRoutine == null) return;
    final List<dynamic>? scheduleList =
        _generatedRoutine!['schedule'] as List<dynamic>?;
    if (scheduleList == null) return;

    bool isActiveAnywhere = false;
    for (var entry in scheduleList) {
      final slot = entry as Map<String, dynamic>;
      List<int> days = ((slot['days'] as List<dynamic>?) ?? [])
          .map((d) => (d as num).toInt())
          .toList();
      if (days.isEmpty || days.contains(day)) {
        isActiveAnywhere = true;
        break;
      }
    }

    setState(() {
      for (var entry in scheduleList) {
        final slot = entry as Map<String, dynamic>;
        List<int> days = ((slot['days'] as List<dynamic>?) ?? [])
            .map((d) => (d as num).toInt())
            .toList();

        if (days.isEmpty) {
          days = [1, 2, 3, 4, 5, 6, 7];
        }

        if (isActiveAnywhere) {
          days.remove(day);
        } else {
          if (!days.contains(day)) {
            days.add(day);
          }
        }

        if (days.length == 7) {
          days = [];
        }

        slot['days'] = days;
      }
    });

    // Auto-save the schedule so it immediately affects alarms without closing the screen
    _saveRoutine(popOnSave: false);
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

  Future<void> _editCustomMessage() async {
    if (_generatedRoutine == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please generate a routine first.')),
      );
      return;
    }

    final currentMessage =
        (_generatedRoutine!['message'] as String?) ?? 'Time to log your entry!';
    final TextEditingController messageController = TextEditingController(
      text: currentMessage,
    );

    final String? newMessage = await showDialog<String>(
      context: context,
      builder: (context) {
        return AlertDialog(
          title: const Text('Edit Notification Message'),
          content: TextField(
            controller: messageController,
            maxLength: 40,
            decoration: const InputDecoration(
              hintText: 'Enter your custom ping...',
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Cancel'),
            ),
            ElevatedButton(
              onPressed: () {
                Navigator.pop(context, messageController.text.trim());
              },
              child: const Text('Save'),
            ),
          ],
        );
      },
    );

    if (newMessage != null && newMessage.isNotEmpty) {
      if (!mounted) return;
      setState(() {
        _generatedRoutine!['message'] = newMessage;
      });
      _saveRoutine(popOnSave: false);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Custom message updated and alarms rescheduled.',
          ),
        ),
      );
    }
  }

  Widget _buildWeeklyScheduleView(
    List<dynamic> scheduleList,
    AppThemeColors colors,
    bool isDark,
  ) {
    final Map<int, List<String>> dayToTimes = {
      1: [],
      2: [],
      3: [],
      4: [],
      5: [],
      6: [],
      7: [],
    };

    for (var entry in scheduleList) {
      final slot = entry as Map<String, dynamic>;
      final int h = (slot['hour'] as num?)?.toInt() ?? 9;
      final int m = (slot['minute'] as num?)?.toInt() ?? 0;
      final String ampm = h >= 12 ? 'PM' : 'AM';
      final int hour12 = h == 0 ? 12 : (h > 12 ? h - 12 : h);
      final String timeStr = '$hour12:${m.toString().padLeft(2, '0')} $ampm';

      List<int> days = ((slot['days'] as List<dynamic>?) ?? [])
          .map((d) => (d as num).toInt())
          .toList();
      if (days.isEmpty) days = [1, 2, 3, 4, 5, 6, 7];

      for (var d in days) {
        if (dayToTimes.containsKey(d)) {
          dayToTimes[d]!.add(timeStr);
        }
      }
    }

    return Container(
      margin: const EdgeInsets.only(top: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Weekly Schedule (Tap to toggle):',
            style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
          ),
          const SizedBox(height: 8),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [1, 2, 3, 4, 5, 6, 7].map((day) {
                final times = dayToTimes[day]!;
                final bool hasAlarms = times.isNotEmpty;
                return Container(
                  width: 60,
                  margin: const EdgeInsets.only(right: 8),
                  child: Column(
                    children: [
                      GestureDetector(
                        onTap: () => _toggleDay(day),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            vertical: 4,
                            horizontal: 8,
                          ),
                          decoration: BoxDecoration(
                            color: hasAlarms
                                ? colors.primary.withValues(alpha: 0.1)
                                : (isDark
                                      ? Colors.grey[800]
                                      : Colors.grey[200]),
                            borderRadius: BorderRadius.circular(8),
                            border: hasAlarms
                                ? Border.all(
                                    color: colors.primary.withValues(
                                      alpha: 0.3,
                                    ),
                                  )
                                : null,
                          ),
                          child: Text(
                            _dayLabel(day),
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.bold,
                              color: hasAlarms ? colors.primary : Colors.grey,
                            ),
                            textAlign: TextAlign.center,
                          ),
                        ),
                      ),
                      const SizedBox(height: 8),
                      if (hasAlarms)
                        ...times.map(
                          (t) => Padding(
                            padding: const EdgeInsets.only(bottom: 4),
                            child: Text(
                              t,
                              style: const TextStyle(fontSize: 11),
                              textAlign: TextAlign.center,
                            ),
                          ),
                        )
                      else
                        const Text('-', style: TextStyle(color: Colors.grey)),
                    ],
                  ),
                );
              }).toList(),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildRoutinePreview() {
    if (_generatedRoutine == null) return const SizedBox.shrink();
    final colors = Theme.of(context).extension<AppThemeColors>()!;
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
        color: colors.surfaceContainerLowest,
        borderRadius: BorderRadius.circular(16),
        border: isDark ? Border.all(color: Colors.grey[800]!) : null,
        boxShadow: isDark ? [] : colors.ambientShadow,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.schedule, size: 20, color: colors.primary),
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
              color: colors.primary.withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Row(
              children: [
                Icon(Icons.repeat, size: 16, color: colors.primary),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    displayLabel,
                    style: TextStyle(
                      color: colors.primary,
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
            _buildWeeklyScheduleView(scheduleList, colors, isDark),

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
                backgroundColor: colors.primary,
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
    final colors = Theme.of(context).extension<AppThemeColors>()!;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Scaffold(
      backgroundColor: colors.background,
      appBar: AppBar(
        title: const Text('Notification Builder'),
        backgroundColor: Colors.transparent,
        elevation: 0,
        actions: [
          if (_notificationsEnabled)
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
                fillColor: colors.surfaceContainerLowest,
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
                  backgroundColor: colors.primary,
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
                  color: Colors.orange.withValues(alpha: 0.15),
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
    final colors = Theme.of(context).extension<AppThemeColors>()!;
    final appState = Provider.of<AppState>(context);
    final isPro = appState.isPro;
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
                color: colors.surfaceContainerLowest,
                borderRadius: BorderRadius.circular(16),
                border: isDark ? Border.all(color: Colors.grey[800]!) : null,
                boxShadow: isDark ? [] : colors.ambientShadow,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Icon(Icons.edit_notifications, color: colors.primary),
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
                          attemptProAction(context, () {});
                        } else {
                          _editCustomMessage();
                        }
                      },
                      style: ElevatedButton.styleFrom(
                        backgroundColor: isPro
                            ? colors.primary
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
                showDialog(
                  context: context,
                  builder: (ctx) => AlertDialog(
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(20),
                    ),
                    title: Row(
                      children: [
                        Icon(Icons.psychology, color: colors.primary),
                        const SizedBox(width: 8),
                        const Text('Custom AI Messages'),
                      ],
                    ),
                    content: const Text(
                      'Standard notifications can quickly become repetitive and easy to ignore. With Custom AI Messages, you define a focus or coach persona, and FlexiTrack generates dynamic, context-aware pings that keep your routines engaging.\n\nFor example, instead of a static "Log your evening routine" ping, the AI might prompt you with: "Hey! Ready to wind down with a short session? Let\'s secure that streak!"',
                      style: TextStyle(height: 1.4),
                    ),
                    actions: [
                      TextButton(
                        onPressed: () => Navigator.pop(ctx),
                        child: const Text('Close'),
                      ),
                      ElevatedButton(
                        onPressed: () {
                          Navigator.pop(ctx);
                          attemptProAction(context, () {});
                        },
                        style: ElevatedButton.styleFrom(
                          backgroundColor: colors.primary,
                          foregroundColor: Colors.white,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(10),
                          ),
                        ),
                        child: const Text('Get Pro'),
                      ),
                    ],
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
