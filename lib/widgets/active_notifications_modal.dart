import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../providers/app_state.dart';
import '../models/models.dart';
import '../utils/theme.dart';

class ActiveNotificationsModal extends StatelessWidget {
  const ActiveNotificationsModal({Key? key}) : super(key: key);

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).extension<AppThemeColors>()!;
    final appState = Provider.of<AppState>(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;

    // Filter to only show active notifications (with a routine defined)
    final activeTrackers = appState.trackers
        .where((t) => t.notificationsEnabled && t.notificationRoutine != null)
        .toList();

    // Last 5 inactive notifications
    final inactiveTrackers = appState.trackers
        .where((t) => !t.notificationsEnabled && t.notificationRoutine != null)
        .toList();
    inactiveTrackers.sort((a, b) => b.createdAt.compareTo(a.createdAt));
    final recentInactiveTrackers = inactiveTrackers.take(5).toList();

    final hasAnySchedules = activeTrackers.isNotEmpty || recentInactiveTrackers.isNotEmpty;

    return Container(
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: isDark ? colors.background : colors.background,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min, // Wrap to content
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'Active Schedules',
                style: TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.bold,
                  color: isDark ? Colors.white : Colors.black,
                ),
              ),
              IconButton(
                icon: Icon(Icons.close, color: Colors.grey[500]),
                onPressed: () => Navigator.pop(context),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            'Manage all your active notification schedules in one place.',
            style: TextStyle(
              fontSize: 14,
              color: isDark ? Colors.grey[400] : Colors.grey[600],
            ),
          ),
          const SizedBox(height: 24),
          
          if (!hasAnySchedules)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 32),
              child: Center(
                child: Column(
                  children: [
                    Icon(
                      Icons.notifications_off_outlined,
                      size: 48,
                      color: isDark ? Colors.grey[700] : Colors.grey[300],
                    ),
                    const SizedBox(height: 16),
                    Text(
                      'No schedules found',
                      style: TextStyle(
                        fontSize: 16,
                        color: isDark ? Colors.grey[500] : Colors.grey[400],
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ],
                ),
              ),
            )
          else
            Flexible(
              child: SingleChildScrollView(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (activeTrackers.isNotEmpty) ...[
                      const Text(
                        'Active',
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.bold,
                          color: Colors.grey,
                        ),
                      ),
                      const SizedBox(height: 8),
                      ListView.separated(
                        physics: const NeverScrollableScrollPhysics(),
                        shrinkWrap: true,
                        itemCount: activeTrackers.length,
                        separatorBuilder: (context, index) => const Divider(),
                        itemBuilder: (context, index) {
                          return _buildTrackerTile(
                              context, activeTrackers[index], appState, isDark);
                        },
                      ),
                    ],
                    if (activeTrackers.isNotEmpty && recentInactiveTrackers.isNotEmpty)
                      const SizedBox(height: 24),
                    if (recentInactiveTrackers.isNotEmpty) ...[
                      const Text(
                        'Recent Inactive',
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.bold,
                          color: Colors.grey,
                        ),
                      ),
                      const SizedBox(height: 8),
                      ListView.separated(
                        physics: const NeverScrollableScrollPhysics(),
                        shrinkWrap: true,
                        itemCount: recentInactiveTrackers.length,
                        separatorBuilder: (context, index) => const Divider(),
                        itemBuilder: (context, index) {
                          return _buildTrackerTile(
                              context, recentInactiveTrackers[index], appState, isDark);
                        },
                      ),
                    ],
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildTrackerTile(
      BuildContext context, Tracker tracker, AppState appState, bool isDark) {
    final colors = Theme.of(context).extension<AppThemeColors>()!;
    final cat = appState.categories
        .where((c) => c.id == tracker.categoryId)
        .firstOrNull;
    final catColor = cat != null ? _parseColor(cat.color) : Colors.grey;
    final catIcon = cat != null ? _getCategoryIcon(cat.icon) : Icons.category;

    String displayTime = 'Custom Schedule';
    try {
      final data = jsonDecode(tracker.notificationRoutine!);
      if (data['display'] != null) {
        displayTime = data['display'];
      }
    } catch (_) {}

    return ListTile(
      contentPadding: EdgeInsets.zero,
      leading: Container(
        width: 48,
        height: 48,
        decoration: BoxDecoration(
          color: catColor.withValues(alpha: 0.1),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Center(
          child: Icon(
            catIcon,
            color: catColor,
            size: 24,
          ),
        ),
      ),
      title: Text(
        tracker.name,
        style: TextStyle(
          fontWeight: FontWeight.bold,
          color: tracker.notificationsEnabled
              ? (isDark ? Colors.white : Colors.black)
              : Colors.grey,
        ),
      ),
      subtitle: Text(
        displayTime,
        style: TextStyle(
          color: tracker.notificationsEnabled ? colors.primary : Colors.grey,
          fontSize: 12,
          fontWeight: FontWeight.w500,
        ),
      ),
      trailing: Switch(
        value: tracker.notificationsEnabled,
        activeColor: colors.primary,
        onChanged: (bool value) {
          appState.toggleTrackerNotification(tracker, value);
        },
      ),
    );
  }
}

IconData _getCategoryIcon(String iconName) {
  switch (iconName) {
    case 'health':
      return Icons.favorite;
    case 'finance':
      return Icons.attach_money;
    case 'productivity':
      return Icons.task_alt;
    case 'fitness':
      return Icons.fitness_center;
    case 'hobbies':
      return Icons.palette;
    case 'home':
      return Icons.home;
    case 'book':
      return Icons.book;
    case 'run':
      return Icons.directions_run;
    case 'food':
      return Icons.fastfood;
    case 'spa':
      return Icons.spa;
    case 'work':
      return Icons.work;
    case 'school':
      return Icons.school;
    case 'travel':
      return Icons.flight;
    case 'social':
      return Icons.people;
    case 'meditation':
      return Icons.self_improvement;
    case 'sleep':
      return Icons.bedtime;
    case 'water':
      return Icons.water_drop;
    case 'pet':
      return Icons.pets;
    case 'music':
      return Icons.music_note;
    case 'shopping':
      return Icons.shopping_cart;
    default:
      return Icons.category;
  }
}

Color _parseColor(String hexStr) {
  try {
    final buffer = StringBuffer();
    if (hexStr.length == 6 || hexStr.length == 7) buffer.write('ff');
    buffer.write(hexStr.replaceFirst('#', ''));
    return Color(int.parse(buffer.toString(), radix: 16));
  } catch (_) {
    return Colors.grey;
  }
}
