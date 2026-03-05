import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../models/models.dart';
import '../providers/app_state.dart';
import '../services/ai_service.dart';
import '../services/database_service.dart';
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
  bool _loading = false;
  Map<String, dynamic>? _generatedRoutine;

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

      await DatabaseService.instance.updateTracker(updatedTracker);
      await appState.fetchData();

      if (!mounted) return;
      Navigator.pop(context, true); // Return true indicating success
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Failed to save routine: $e')));
    } finally {
      if (mounted) {
        setState(() => _loading = false);
      }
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

      await DatabaseService.instance.updateTracker(updatedTracker);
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

  String _formatDays(List<dynamic> daysList) {
    if (daysList.isEmpty || daysList.length == 7) return "Every day";

    const dayNames = ['Sun', 'Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat'];
    final selectedNames = daysList
        .map((d) {
          if (d is int && d >= 0 && d <= 6) return dayNames[d];
          return '';
        })
        .where((s) => s.isNotEmpty)
        .toList();

    return selectedNames.join(', ');
  }

  Widget _buildRoutinePreview() {
    if (_generatedRoutine == null) return const SizedBox.shrink();

    final isDark = Theme.of(context).brightness == Brightness.dark;
    final routineList = _generatedRoutine!['routine'] as List?;
    final message = _generatedRoutine!['message'] as String?;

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
          const Text(
            'Generated Schedule',
            style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 16),
          if (routineList != null)
            ...routineList.map((r) {
              final time = r['time']?.toString() ?? '12:00';
              final days = r['days'] as List? ?? [];
              return Padding(
                padding: const EdgeInsets.only(bottom: 8.0),
                child: Row(
                  children: [
                    const Icon(
                      Icons.schedule,
                      size: 18,
                      color: AppTheme.primary,
                    ),
                    const SizedBox(width: 8),
                    Text(
                      '$time - ${_formatDays(days)}',
                      style: const TextStyle(fontSize: 16),
                    ),
                  ],
                ),
              );
            }).toList(),
          const SizedBox(height: 16),
          const Text(
            'Notification Message:',
            style: TextStyle(fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 4),
          Text(
            message ?? 'Time to log your entry!',
            style: TextStyle(
              fontStyle: FontStyle.italic,
              color: isDark ? Colors.grey[400] : Colors.grey[600],
            ),
          ),
          const SizedBox(height: 24),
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
                'Save Routine',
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
          ],
        ),
      ),
    );
  }
}
