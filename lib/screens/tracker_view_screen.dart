import 'dart:io';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:path_provider/path_provider.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';
import 'package:fl_chart/fl_chart.dart';
import '../providers/app_state.dart';
import '../services/database_service.dart';
import '../models/models.dart';
import '../utils/theme.dart';
import '../widgets/goal_configure_sheet.dart';
import 'notification_builder_screen.dart';
import 'log_history_screen.dart';
import '../utils/error_mapper.dart';
import '../widgets/flexi_error_ui.dart';

class TrackerViewScreen extends StatefulWidget {
  final Tracker tracker;
  final bool isDemoTour;

  const TrackerViewScreen({
    Key? key,
    required this.tracker,
    this.isDemoTour = false,
  }) : super(key: key);

  @override
  State<TrackerViewScreen> createState() => _TrackerViewScreenState();
}

class _TrackerViewScreenState extends State<TrackerViewScreen> {
  late Tracker _tracker;
  List<Entry> _entries = [];
  bool _loading = true;
  bool _submitting = false;
  final Map<String, dynamic> _formData = {};
  DateTime _entryDate = DateTime.now(); // Custom entry date
  int _tourStep = 1;

  // For charts
  String _chartType = 'line';
  String _chartGrouping = 'daily';
  List<String> _selectedChartFields = [];
  Map<String, Color> _fieldColors = {};

  @override
  void initState() {
    super.initState();
    _tracker = widget.tracker;
    _fetchData();
    _loadFieldColors();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        context.read<AppState>().markTrackerAsOpened(_tracker.id);
      }
    });
  }

  Future<void> _loadFieldColors() async {
    final prefs = await SharedPreferences.getInstance();
    
    final List<Color> beautifulColors = [
      const Color(0xFF6750A4), // Purple
      Colors.orange,
      Colors.green,
      Colors.blue,
      Colors.redAccent,
      Colors.teal,
      Colors.pink,
      Colors.indigo,
      Colors.amber,
      Colors.cyan,
    ];

    final Map<String, Color> loadedColors = {};
    int index = 0;
    for (var field in _tracker.fields) {
      final key = 'tracker_field_color_${_tracker.id}_${field.id}';
      final savedHex = prefs.getString(key);
      if (savedHex != null) {
        loadedColors[field.id] = Color(int.parse(savedHex.replaceFirst('#', 'ff'), radix: 16));
      } else {
        final defaultColor = beautifulColors[index % beautifulColors.length];
        final hexStr = defaultColor.value.toRadixString(16).substring(2);
        await prefs.setString(key, '#$hexStr');
        loadedColors[field.id] = defaultColor;
      }
      index++;
    }
    if (mounted) {
      setState(() {
        _fieldColors = loadedColors;
      });
    }
  }

  void _showColorPicker(TrackerField field) {
    final colors = [
      const Color(0xFF6750A4),
      Colors.blue,
      Colors.cyan,
      Colors.teal,
      Colors.green,
      Colors.lightGreen,
      Colors.amber,
      Colors.orange,
      Colors.deepOrange,
      Colors.redAccent,
      Colors.pink,
      Colors.purple,
      Colors.indigo,
      Colors.blueGrey,
    ];

    showDialog(
      context: context,
      builder: (context) {
        final isDark = Theme.of(context).brightness == Brightness.dark;
        return AlertDialog(
          title: Text('Select Color for ${field.label}'),
          content: SingleChildScrollView(
            child: Wrap(
              spacing: 12,
              runSpacing: 12,
              alignment: WrapAlignment.center,
              children: colors.map((color) {
                final isCurrent = _fieldColors[field.id]?.value == color.value;
                return GestureDetector(
                  onTap: () async {
                    Navigator.pop(context);
                    final prefs = await SharedPreferences.getInstance();
                    final key = 'tracker_field_color_${_tracker.id}_${field.id}';
                    final hexStr = color.value.toRadixString(16).substring(2);
                    await prefs.setString(key, '#$hexStr');
                    setState(() {
                      _fieldColors[field.id] = color;
                    });
                  },
                  child: Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      color: color,
                      shape: BoxShape.circle,
                      border: isCurrent
                          ? Border.all(
                              color: isDark ? Colors.white : Colors.black,
                              width: 3,
                            )
                          : null,
                    ),
                  ),
                );
              }).toList(),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Cancel'),
            ),
          ],
        );
      },
    );
  }

  Future<void> _fetchData() async {
    final appState = Provider.of<AppState>(context, listen: false);
    
    final refreshedTracker = await DatabaseService.instance.getTracker(_tracker.id);
    if (refreshedTracker != null) {
      _tracker = refreshedTracker;
    } else {
      final idx = appState.trackers.indexWhere((t) => t.id == _tracker.id);
      if (idx != -1) {
        _tracker = appState.trackers[idx];
      }
    }

    final allEntries = await appState.getEntries(_tracker.id);

    setState(() {
      _entries = (allEntries as List).cast<Entry>();
      _loading = false;

      // Load Chart Preferences
      appState.getChartType(_tracker.id).then((value) {
        if (mounted) setState(() => _chartType = value);
      });
      appState.getChartGrouping(_tracker.id).then((value) {
        if (mounted) setState(() => _chartGrouping = value);
      });

      final plottableFields = _tracker.fields
          .where((f) =>
              f.type == TrackerFieldType.number ||
              f.type == TrackerFieldType.slider ||
              f.type == TrackerFieldType.duration)
          .toList();

      if (_selectedChartFields.isEmpty && plottableFields.isNotEmpty) {
        _selectedChartFields = [plottableFields.first.id];
      }
    });

    await _checkNotificationOnboarding();
  }

  Future<void> _checkNotificationOnboarding() async {
    final prefs = await SharedPreferences.getInstance();
    final hasSeen = prefs.getBool('has_seen_tracker_notification_onboarding') ?? false;
    if (!hasSeen && mounted) {
      await prefs.setBool('has_seen_tracker_notification_onboarding', true);
      if (mounted) {
        _showNotificationInfoDialog();
      }
    }
  }

  void _showNotificationInfoDialog() {
    final colors = Theme.of(context).extension<AppThemeColors>()!;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) {
        return AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
          backgroundColor: colors.surfaceContainerLowest,
          title: Row(
            children: [
              Icon(Icons.notifications_active, color: colors.primary, size: 28),
              const SizedBox(width: 10),
              const Text(
                'Logging Reminders',
                style: TextStyle(fontWeight: FontWeight.bold),
              ),
            ],
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Configure notifications to stay consistent and log entries right on time!',
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: isDark ? Colors.grey[300] : Colors.grey[700],
                ),
              ),
              const SizedBox(height: 16),
              _buildOnboardingStep(
                context,
                Icons.alarm,
                'Smart Schedule Reminders',
                'Set daily hours or specific weekdays (like Sleep at 10 PM) for each tracker.',
              ),
              const SizedBox(height: 12),
              _buildOnboardingStep(
                context,
                Icons.chat_bubble_outline,
                'Custom Text Prompts',
                'Write custom messages (e.g., "Time to log water!") to display in push alerts.',
              ),
              const SizedBox(height: 12),
              _buildOnboardingStep(
                context,
                Icons.settings_suggest,
                'Simple Management',
                'Change hours on any tracker screen, or delete all schedules under the settings tab.',
              ),
            ],
          ),
          actions: [
            ElevatedButton(
              onPressed: () => Navigator.pop(context),
              style: ElevatedButton.styleFrom(
                backgroundColor: colors.primary,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
              ),
              child: const Text(
                'Got It!',
                style: TextStyle(fontWeight: FontWeight.bold),
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _buildOnboardingStep(BuildContext context, IconData icon, String title, String description) {
    final colors = Theme.of(context).extension<AppThemeColors>()!;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(
            color: colors.primary.withValues(alpha: 0.1),
            borderRadius: BorderRadius.circular(8),
          ),
          child: Icon(icon, color: colors.primary, size: 20),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
              ),
              const SizedBox(height: 2),
              Text(
                description,
                style: TextStyle(
                  fontSize: 12,
                  color: isDark ? Colors.grey[400] : Colors.grey[600],
                  height: 1.3,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  String _formatEntryDate(DateTime date) {
    final now = DateTime.now();
    final isToday =
        date.year == now.year && date.month == now.month && date.day == now.day;
    if (isToday) return 'Today';
    final months = [
      'Jan',
      'Feb',
      'Mar',
      'Apr',
      'May',
      'Jun',
      'Jul',
      'Aug',
      'Sep',
      'Oct',
      'Nov',
      'Dec',
    ];
    return '${months[date.month - 1]} ${date.day}, ${date.hour.toString().padLeft(2, '0')}:${date.minute.toString().padLeft(2, '0')}';
  }

  void _showDatePicker(
    BuildContext context,
    AppThemeColors colors,
    bool isDark,
  ) {
    DateTime tempDate = _entryDate;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => Container(
        height: 440,
        decoration: BoxDecoration(
          color: isDark ? const Color(0xFF1C1C1E) : Colors.white,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
        ),
        child: Column(
          children: [
            // Handle bar
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: isDark ? Colors.grey[700] : Colors.grey[300],
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    'Entry Date & Time',
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                      color: isDark ? Colors.white : Colors.black87,
                    ),
                  ),
                  TextButton(
                    onPressed: () {
                      setState(() => _entryDate = tempDate);
                      Navigator.pop(ctx);
                    },
                    child: Text(
                      'Done',
                      style: TextStyle(
                        color: colors.primary,
                        fontWeight: FontWeight.bold,
                        fontSize: 16,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            Divider(
              height: 1,
              color: isDark ? Colors.grey[800] : Colors.grey[200],
            ),
            Expanded(
              child: CupertinoDatePicker(
                mode: CupertinoDatePickerMode.dateAndTime,
                initialDateTime: _entryDate,
                maximumDate: DateTime.now().add(const Duration(minutes: 1)),
                use24hFormat: true,
                onDateTimeChanged: (date) => tempDate = date,
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _handleInputChange(String fieldId, dynamic value) {
    setState(() {
      _formData[fieldId] = value;
    });
  }

  Future<void> _handleSubmit() async {
    setState(() => _submitting = true);
    try {
      final colors = Theme.of(context).extension<AppThemeColors>()!;
      final isDark = Theme.of(context).brightness == Brightness.dark;
      final appState = Provider.of<AppState>(context, listen: false);

      // 1. Process Advanced Fields (Photo Uploads & Duration)
      final Map<String, dynamic> processedData = Map.from(_formData);

      for (var field in _tracker.fields) {
        final val = processedData[field.id];
        if (val == null) continue;

        if (field.type == TrackerFieldType.photo &&
            !val.toString().startsWith('http')) {
          final localPath = val.toString();
          final localFile = File(localPath);
          String permanentPath = localPath;

          if (await localFile.exists()) {
            final appDir = await getApplicationDocumentsDirectory();
            final savedFileName = 'photo_${DateTime.now().millisecondsSinceEpoch}_${field.id}.jpg';
            final permanentFile = await localFile.copy('${appDir.path}/$savedFileName');
            permanentPath = permanentFile.path;
          }

          if (appState.isPro && field.cloudBackupEnabled == true) {
            final fileName = 'entry_${DateTime.now().millisecondsSinceEpoch}_${field.id}.jpg';
            final publicUrl = await DatabaseService.instance.uploadImage(
              permanentPath,
              fileName,
            );
            if (publicUrl != null) {
              processedData[field.id] = publicUrl;
            } else {
              processedData[field.id] = permanentPath;
            }
          } else {
            processedData[field.id] = permanentPath;
          }
        }
      }

      if (widget.isDemoTour) {
        final mockEntry = Entry(
          id: 'demo_entry_${DateTime.now().millisecondsSinceEpoch}',
          trackerId: _tracker.id,
          values: processedData,
          createdAt: _entryDate,
        );
        setState(() {
          _entries.insert(0, mockEntry);
          _formData.clear();
          _submitting = false;
        });
        final isBlossom = appState.activeTheme == 'blossom';
        final questMsg = isBlossom
            ? '🦋 Blossom Quest Advanced! Flower 1/7 bloomed! (Streak: 1 Day Active)'
            : '🚀 Quest Progress Advanced! Planet 1/7 unlocked! (Streak: 1 Day Active)';

        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            backgroundColor: colors.primary,
            behavior: SnackBarBehavior.floating,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
            content: Row(
              children: [
                Text(isBlossom ? '🌸' : '🌌', style: const TextStyle(fontSize: 18)),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    questMsg,
                    style: const TextStyle(fontWeight: FontWeight.bold, color: Colors.white, fontSize: 13),
                  ),
                ),
              ],
            ),
            duration: const Duration(seconds: 4),
          ),
        );
        return;
      }

      final newlyUnlocked = await appState.logDailyEntry(
        _tracker.id,
        processedData,
        entryDate: _entryDate,
      );

      _formData.clear();
      setState(() => _entryDate = DateTime.now()); // Reset date after save
      await _fetchData();

      if (newlyUnlocked.isNotEmpty && mounted) {
        _showAchievementUnlockedDialog(context, newlyUnlocked, colors, isDark);
      }

      if (mounted) {
        final isBlossom = appState.activeTheme == 'blossom';
        final streak = appState.dailyStreak;
        final daysInLevel = streak == 0 ? 1 : ((streak - 1) % 7) + 1;
        final questMsg = isBlossom
            ? '🦋 Blossom Quest Advanced! Flower $daysInLevel/7 bloomed! (Streak: $streak Days)'
            : '🚀 Quest Progress Advanced! Planet $daysInLevel/7 unlocked! (Streak: $streak Days)';

        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            backgroundColor: colors.primary,
            behavior: SnackBarBehavior.floating,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
            content: Row(
              children: [
                Text(isBlossom ? '🌸' : '🌌', style: const TextStyle(fontSize: 18)),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    questMsg,
                    style: const TextStyle(fontWeight: FontWeight.bold, color: Colors.white, fontSize: 13),
                  ),
                ),
              ],
            ),
            duration: const Duration(seconds: 4),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        FlexiUI.showErrorSnackBar(
          context,
          message: 'Failed to save entry: ${ErrorMapper.map(e)}',
        );
      }
    } finally {
      setState(() => _submitting = false);
    }
  }

  Future<void> _toggleNotifications() async {
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => NotificationBuilderScreen(tracker: _tracker),
      ),
    );

    if (mounted) {
      final appState = Provider.of<AppState>(context, listen: false);
      final refreshedTracker = await DatabaseService.instance.getTracker(
        _tracker.id,
      );
      if (refreshedTracker != null && mounted) {
        setState(() {
          _tracker = refreshedTracker;
        });
        await appState.fetchData();
        final plottableFields = _tracker.fields
            .where((f) =>
                f.type == TrackerFieldType.number ||
                f.type == TrackerFieldType.slider ||
                f.type == TrackerFieldType.duration)
            .toList();

        if (_selectedChartFields.isEmpty && plottableFields.isNotEmpty) {
          _selectedChartFields = [plottableFields.first.id];
        }
      }
    }
  }

  // --- Chart Calculation Logic ---
  List<Map<String, dynamic>> _getGroupedData() {
    if (_entries.isEmpty) return [];

    final revEntries = _entries.reversed.toList();
    final Map<String, Map<String, dynamic>> grouped = {};
    final Map<String, Map<String, int>> fieldCounts = {};

    // Find if the schema has a dedicated date or datetime field
    String? dateFieldId;
    for (var f in _tracker.fields) {
      if (f.type == TrackerFieldType.text &&
          (f.label.toLowerCase().contains('date') ||
              f.label.toLowerCase().contains('time'))) {
        dateFieldId = f.id;
        break;
      }
    }

    for (var entry in revEntries) {
      final data = entry.values;

      DateTime date = entry.createdAt;
      // If the user mapped a custom date field, attempt parsing it
      if (dateFieldId != null && data.containsKey(dateFieldId)) {
        try {
          date = DateTime.parse(data[dateFieldId].toString());
        } catch (_) {}
      }

      String groupKey;

      if (_chartGrouping == 'daily') {
        groupKey =
            '${date.year}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}';
      } else if (_chartGrouping == 'weekly') {
        int dayOffset = date.weekday % 7;
        final startOfWeek = date.subtract(Duration(days: dayOffset));
        groupKey = 'Wk of ${startOfWeek.month}/${startOfWeek.day}';
      } else {
        // monthly
        groupKey = '${date.year}-${date.month.toString().padLeft(2, '0')}';
      }

      if (!grouped.containsKey(groupKey)) {
        grouped[groupKey] = {'label': groupKey};
        fieldCounts[groupKey] = {};
        for (var fieldId in _selectedChartFields) {
          grouped[groupKey]![fieldId] = 0.0;
          fieldCounts[groupKey]![fieldId] = 0;
        }
      }

      for (var fieldId in _selectedChartFields) {
        final val = data[fieldId];
        double numVal = 0.0;
        if (val is num) {
          numVal = val.toDouble();
        } else if (val is bool) {
          numVal = val ? 1.0 : 0.0;
        } else if (val != null) {
          final parsed = double.tryParse(val.toString());
          if (parsed != null) numVal = parsed;
        }
        grouped[groupKey]![fieldId] =
            (grouped[groupKey]![fieldId] as double) + numVal;
        fieldCounts[groupKey]![fieldId] =
            (fieldCounts[groupKey]![fieldId] ?? 0) + 1;
      }
    }

    // Post-process slider fields to compute daily average and clamp within [min, max]
    for (var groupKey in grouped.keys) {
      for (var fieldId in _selectedChartFields) {
        final field = _tracker.fields.firstWhere(
          (f) => f.id == fieldId,
          orElse: () => TrackerField(id: fieldId, label: '', type: TrackerFieldType.number),
        );
        if (field.type == TrackerFieldType.slider) {
          final total = grouped[groupKey]![fieldId] as double;
          final count = fieldCounts[groupKey]?[fieldId] ?? 1;
          final avg = count > 0 ? total / count : total;
          final minVal = field.minValue ?? 0.0;
          final maxVal = field.maxValue ?? 10.0;
          grouped[groupKey]![fieldId] = avg.clamp(minVal, maxVal);
        }
      }
    }

    return grouped.values.toList();
  }

  void _showAchievementUnlockedDialog(
    BuildContext context,
    List<TrackerAchievement> unlocked,
    AppThemeColors colors,
    bool isDark,
  ) {
    final first = unlocked.first;
    showDialog(
      context: context,
      builder: (ctx) => Dialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        child: Container(
          padding: const EdgeInsets.all(24),
          decoration: BoxDecoration(
            color: isDark ? const Color(0xFF1E1E2E) : Colors.white,
            borderRadius: BorderRadius.circular(24),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: Colors.amber.withValues(alpha: 0.2),
                  shape: BoxShape.circle,
                ),
                child: const Text('🏆', style: TextStyle(fontSize: 42)),
              ),
              const SizedBox(height: 16),
              const Text(
                'Achievement Unlocked!',
                style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 8),
              Text(
                first.title,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                  color: colors.primary,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                first.description,
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 13, color: Colors.grey),
              ),
              const SizedBox(height: 16),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                decoration: BoxDecoration(
                  color: Colors.amber.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Text('🪙 ', style: TextStyle(fontSize: 16)),
                    Text(
                      '+${first.rewardCoins} Coins Earned',
                      style: const TextStyle(
                        fontWeight: FontWeight.bold,
                        color: Colors.amber,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 20),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  onPressed: () => Navigator.pop(ctx),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: colors.primary,
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                  child: const Text(
                    'Awesome!',
                    style: TextStyle(fontWeight: FontWeight.bold),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).extension<AppThemeColors>()!;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Scaffold(
      appBar: AppBar(
        title: Text(_tracker.name),
        actions: [
          IconButton(
            icon: Icon(
              _tracker.reminderHour != null
                  ? Icons.notifications_active
                  : Icons.notifications_none,
              color: _tracker.reminderHour != null ? colors.primary : null,
            ),
            onPressed: _toggleNotifications,
          ),
          IconButton(
            icon: const Icon(Icons.history_rounded),
            onPressed: () {
              Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (context) => LogHistoryScreen(tracker: _tracker),
                ),
              );
            },
          ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Description
                  if (_tracker.description.isNotEmpty) ...[
                    Text(
                      _tracker.description,
                      style: TextStyle(
                        fontSize: 14,
                        color: isDark ? Colors.grey[400] : Colors.grey[600],
                      ),
                    ),
                    const SizedBox(height: 16),
                  ],

                  // Goal Progress Banner Card (if set)
                  if (_tracker.hasGoal && _tracker.goal != null)
                    FutureBuilder<QuestProgressInfo>(
                      future: Provider.of<AppState>(context).getQuestProgressInfo(_tracker.goal!),
                      builder: (context, snapshot) {
                        final info = snapshot.data ?? QuestProgressInfo(progressRatio: 0.0, currentValueLabel: 'Loading...');
                        final goal = _tracker.goal!;
                        final isComplete = info.progressRatio >= 1.0;

                        return Container(
                          margin: const EdgeInsets.only(bottom: 20),
                          padding: const EdgeInsets.all(16),
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              colors: isComplete
                                  ? [Colors.amber.shade700, Colors.orange.shade800]
                                  : [colors.primary, colors.secondary],
                            ),
                            borderRadius: BorderRadius.circular(16),
                            boxShadow: [
                              BoxShadow(
                                color: (isComplete ? Colors.amber : colors.primary).withValues(alpha: 0.3),
                                blurRadius: 10,
                                offset: const Offset(0, 4),
                              ),
                            ],
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                children: [
                                  Row(
                                    children: [
                                      Text(isComplete ? '🏆' : '🎯', style: const TextStyle(fontSize: 20)),
                                      const SizedBox(width: 8),
                                      Text(
                                        isComplete ? 'Goal Achieved!' : 'Active Target Goal',
                                        style: const TextStyle(
                                          color: Colors.white,
                                          fontWeight: FontWeight.bold,
                                          fontSize: 15,
                                        ),
                                      ),
                                    ],
                                  ),
                                  IconButton(
                                    icon: const Icon(Icons.edit_rounded, color: Colors.white, size: 18),
                                    onPressed: () {
                                      showModalBottomSheet(
                                        context: context,
                                        isScrollControlled: true,
                                        backgroundColor: Colors.transparent,
                                        builder: (_) => GoalConfigureSheet(tracker: _tracker),
                                      );
                                    },
                                  ),
                                ],
                              ),
                              const SizedBox(height: 8),
                              Row(
                                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                children: [
                                  Text(
                                    info.currentValueLabel,
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontWeight: FontWeight.bold,
                                      fontSize: 13,
                                    ),
                                  ),
                                  Text(
                                    '${(info.progressRatio * 100).toInt()}%',
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontWeight: FontWeight.bold,
                                      fontSize: 14,
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 8),
                              ClipRRect(
                                borderRadius: BorderRadius.circular(6),
                                child: LinearProgressIndicator(
                                  value: info.progressRatio,
                                  minHeight: 8,
                                  backgroundColor: Colors.white.withValues(alpha: 0.3),
                                  valueColor: const AlwaysStoppedAnimation<Color>(Colors.white),
                                ),
                              ),
                              const SizedBox(height: 8),
                              Row(
                                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                children: [
                                  Text(
                                    'Reward: 🪙 ${goal.rewardCoins} Coins',
                                    style: const TextStyle(color: Colors.white70, fontSize: 11.5, fontWeight: FontWeight.w600),
                                  ),
                                  if (goal.targetDate != null)
                                    Text(
                                      'Target: ${goal.targetDate!.month}/${goal.targetDate!.day}/${goal.targetDate!.year}',
                                      style: const TextStyle(color: Colors.white70, fontSize: 11.5, fontWeight: FontWeight.w600),
                                    ),
                                ],
                              ),
                            ],
                          ),
                        );
                      },
                    ),

                  // Quick Form Logger Box
                  Card(
                    elevation: 0,
                    color: isDark ? colors.surfaceContainerLowest : Colors.white,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(20),
                      side: BorderSide(
                        color: isDark ? Colors.grey[800]! : Colors.grey[200]!,
                      ),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.all(20),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Row(
                                children: [
                                  Icon(Icons.edit_calendar_rounded, color: colors.primary, size: 20),
                                  const SizedBox(width: 8),
                                  const Text(
                                    'Log New Entry',
                                    style: TextStyle(
                                      fontSize: 16,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                ],
                              ),
                              InkWell(
                                onTap: () => _showDatePicker(context, colors, isDark),
                                borderRadius: BorderRadius.circular(20),
                                child: Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                                  decoration: BoxDecoration(
                                    color: colors.primary.withValues(alpha: 0.1),
                                    borderRadius: BorderRadius.circular(20),
                                    border: Border.all(color: colors.primary.withValues(alpha: 0.3)),
                                  ),
                                  child: Row(
                                    children: [
                                      Icon(Icons.access_time_rounded, size: 14, color: colors.primary),
                                      const SizedBox(width: 5),
                                      Text(
                                        _formatEntryDate(_entryDate),
                                        style: TextStyle(
                                          fontSize: 12,
                                          fontWeight: FontWeight.bold,
                                          color: colors.primary,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 16),
                          ..._tracker.fields.map((field) {
                            return Padding(
                              padding: const EdgeInsets.only(bottom: 16),
                              child: _buildFormField(field),
                            );
                          }).toList(),
                          const SizedBox(height: 8),
                          SizedBox(
                            width: double.infinity,
                            child: ElevatedButton.icon(
                              onPressed: _submitting ? null : _handleSubmit,
                              icon: _submitting
                                  ? const SizedBox(
                                      width: 18,
                                      height: 18,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2,
                                        color: Colors.white,
                                      ),
                                    )
                                  : const Icon(Icons.check_rounded),
                              label: Text(
                                _submitting ? 'Saving...' : 'Save Entry',
                                style: const TextStyle(fontWeight: FontWeight.bold),
                              ),
                              style: ElevatedButton.styleFrom(
                                backgroundColor: colors.primary,
                                foregroundColor: Colors.white,
                                padding: const EdgeInsets.symmetric(vertical: 14),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(14),
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),

                  const SizedBox(height: 24),

                  // Analytics / Charts Section
                  if (_entries.isNotEmpty) ...[
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text(
                          'Analytics & Trends',
                          style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        Row(
                          children: [
                            // Chart Type Toggle
                            IconButton(
                              icon: Icon(
                                _chartType == 'line'
                                    ? Icons.show_chart
                                    : Icons.bar_chart,
                                color: colors.primary,
                              ),
                              onPressed: () {
                                final next = _chartType == 'line' ? 'bar' : 'line';
                                setState(() => _chartType = next);
                                Provider.of<AppState>(context, listen: false)
                                    .setChartType(_tracker.id, next);
                              },
                            ),
                          ],
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    _buildChartCard(colors, isDark),
                  ],
                ],
              ),
            ),
    );
  }

  Widget _buildFormField(TrackerField field) {
    final colors = Theme.of(context).extension<AppThemeColors>()!;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    switch (field.type) {
      case TrackerFieldType.number:
        return TextField(
          keyboardType: TextInputType.number,
          decoration: InputDecoration(
            labelText: field.label,
            suffixText: field.unit,
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
          ),
          onChanged: (val) => _handleInputChange(field.id, double.tryParse(val)),
        );

      case TrackerFieldType.text:
        return TextField(
          decoration: InputDecoration(
            labelText: field.label,
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
          ),
          onChanged: (val) => _handleInputChange(field.id, val),
        );

      case TrackerFieldType.boolean:
        return SwitchListTile(
          title: Text(field.label, style: const TextStyle(fontWeight: FontWeight.w600)),
          value: _formData[field.id] == true,
          onChanged: (val) => _handleInputChange(field.id, val),
          contentPadding: EdgeInsets.zero,
        );

      case TrackerFieldType.slider:
        final min = field.minValue ?? 1.0;
        final max = field.maxValue ?? 10.0;
        final currentVal = (_formData[field.id] as double?) ?? min;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(field.label, style: const TextStyle(fontWeight: FontWeight.w600)),
                Text(
                  '${currentVal.toInt()}',
                  style: TextStyle(fontWeight: FontWeight.bold, color: colors.primary),
                ),
              ],
            ),
            Slider(
              value: currentVal,
              min: min,
              max: max,
              divisions: (max - min).toInt(),
              onChanged: (val) => _handleInputChange(field.id, val),
            ),
          ],
        );

      case TrackerFieldType.duration:
        final currentSecs = (_formData[field.id] as int?) ?? 0;
        final mins = currentSecs ~/ 60;
        final secs = currentSecs % 60;

        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(field.label, style: const TextStyle(fontWeight: FontWeight.w600)),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    keyboardType: TextInputType.number,
                    decoration: InputDecoration(
                      labelText: 'Minutes',
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                    ),
                    controller: TextEditingController(text: mins > 0 ? '$mins' : ''),
                    onChanged: (val) {
                      final m = int.tryParse(val) ?? 0;
                      _handleInputChange(field.id, (m * 60) + secs);
                    },
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: TextField(
                    keyboardType: TextInputType.number,
                    decoration: InputDecoration(
                      labelText: 'Seconds',
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                    ),
                    controller: TextEditingController(text: secs > 0 ? '$secs' : ''),
                    onChanged: (val) {
                      final s = int.tryParse(val) ?? 0;
                      _handleInputChange(field.id, (mins * 60) + s);
                    },
                  ),
                ),
              ],
            ),
          ],
        );

      case TrackerFieldType.photo:
        final imagePath = _formData[field.id] as String?;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(field.label, style: const TextStyle(fontWeight: FontWeight.w600)),
            const SizedBox(height: 8),
            if (imagePath != null) ...[
              ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: imagePath.startsWith('http')
                    ? Image.network(imagePath, height: 160, width: double.infinity, fit: BoxFit.cover)
                    : Image.file(File(imagePath), height: 160, width: double.infinity, fit: BoxFit.cover),
              ),
              const SizedBox(height: 8),
            ],
            OutlinedButton.icon(
              onPressed: () async {
                final picker = ImagePicker();
                final picked = await picker.pickImage(source: ImageSource.gallery);
                if (picked != null) {
                  _handleInputChange(field.id, picked.path);
                }
              },
              icon: const Icon(Icons.add_a_photo_rounded),
              label: Text(imagePath != null ? 'Change Photo' : 'Select Photo'),
            ),
          ],
        );

      default:
        return const SizedBox.shrink();
    }
  }

  Widget _buildChartCard(AppThemeColors colors, bool isDark) {
    final data = _getGroupedData();
    if (data.isEmpty) return const SizedBox.shrink();

    return Card(
      elevation: 0,
      color: isDark ? colors.surfaceContainerLowest : Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: BorderSide(
          color: isDark ? Colors.grey[800]! : Colors.grey[200]!,
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Plottable Field Chips
            Wrap(
              spacing: 8,
              children: _tracker.fields
                  .where((f) =>
                      f.type == TrackerFieldType.number ||
                      f.type == TrackerFieldType.slider ||
                      f.type == TrackerFieldType.duration)
                  .map((f) {
                final isSelected = _selectedChartFields.contains(f.id);
                final fieldColor = _fieldColors[f.id] ?? colors.primary;

                return GestureDetector(
                  onLongPress: () => _showColorPicker(f),
                  child: FilterChip(
                    label: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          width: 8,
                          height: 8,
                          decoration: BoxDecoration(
                            color: fieldColor,
                            shape: BoxShape.circle,
                          ),
                        ),
                        const SizedBox(width: 6),
                        Text(f.label),
                      ],
                    ),
                    selected: isSelected,
                    onSelected: (selected) {
                      setState(() {
                        if (selected) {
                          _selectedChartFields.add(f.id);
                        } else {
                          if (_selectedChartFields.length > 1) {
                            _selectedChartFields.remove(f.id);
                          }
                        }
                      });
                    },
                    selectedColor: fieldColor.withValues(alpha: 0.2),
                    checkmarkColor: fieldColor,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
                  ),
                );
              }).toList(),
            ),
            const SizedBox(height: 20),
            SizedBox(
              height: 220,
              child: _chartType == 'line'
                  ? _buildLineChart(data, colors, isDark)
                  : _buildBarChart(data, colors, isDark),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildLineChart(List<Map<String, dynamic>> data, AppThemeColors colors, bool isDark) {
    return LineChart(
      LineChartData(
        gridData: FlGridData(
          show: true,
          drawVerticalLine: false,
          getDrawingHorizontalLine: (value) => FlLine(
            color: isDark ? Colors.grey[800]! : Colors.grey[200]!,
            strokeWidth: 1,
          ),
        ),
        titlesData: FlTitlesData(
          leftTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
          rightTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
          topTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
          bottomTitles: AxisTitles(
            sideTitles: SideTitles(
              showTitles: true,
              getTitlesWidget: (val, meta) {
                final idx = val.toInt();
                if (idx < 0 || idx >= data.length) return const SizedBox.shrink();
                final label = data[idx]['label'].toString();
                final parts = label.split('-');
                final shortLabel = parts.length >= 3 ? '${parts[1]}/${parts[2]}' : label;
                return Padding(
                  padding: const EdgeInsets.only(top: 8.0),
                  child: Text(
                    shortLabel,
                    style: TextStyle(
                      fontSize: 10,
                      color: isDark ? Colors.grey[400] : Colors.grey[600],
                    ),
                  ),
                );
              },
            ),
          ),
        ),
        borderData: FlBorderData(show: false),
        lineBarsData: _selectedChartFields.map((fieldId) {
          final color = _fieldColors[fieldId] ?? colors.primary;
          final spots = <FlSpot>[];

          for (int i = 0; i < data.length; i++) {
            final y = (data[i][fieldId] as double?) ?? 0.0;
            spots.add(FlSpot(i.toDouble(), y));
          }

          return LineChartBarData(
            spots: spots,
            isCurved: true,
            color: color,
            barWidth: 3,
            isStrokeCapRound: true,
            dotData: const FlDotData(show: true),
            belowBarData: BarAreaData(
              show: true,
              color: color.withValues(alpha: 0.15),
            ),
          );
        }).toList(),
      ),
    );
  }

  Widget _buildBarChart(List<Map<String, dynamic>> data, AppThemeColors colors, bool isDark) {
    return BarChart(
      BarChartData(
        gridData: FlGridData(
          show: true,
          drawVerticalLine: false,
          getDrawingHorizontalLine: (value) => FlLine(
            color: isDark ? Colors.grey[800]! : Colors.grey[200]!,
            strokeWidth: 1,
          ),
        ),
        titlesData: FlTitlesData(
          leftTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
          rightTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
          topTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
          bottomTitles: AxisTitles(
            sideTitles: SideTitles(
              showTitles: true,
              getTitlesWidget: (val, meta) {
                final idx = val.toInt();
                if (idx < 0 || idx >= data.length) return const SizedBox.shrink();
                final label = data[idx]['label'].toString();
                final parts = label.split('-');
                final shortLabel = parts.length >= 3 ? '${parts[1]}/${parts[2]}' : label;
                return Padding(
                  padding: const EdgeInsets.only(top: 8.0),
                  child: Text(
                    shortLabel,
                    style: TextStyle(
                      fontSize: 10,
                      color: isDark ? Colors.grey[400] : Colors.grey[600],
                    ),
                  ),
                );
              },
            ),
          ),
        ),
        borderData: FlBorderData(show: false),
        barGroups: List.generate(data.length, (i) {
          return BarChartGroupData(
            x: i,
            barRods: _selectedChartFields.map((fieldId) {
              final color = _fieldColors[fieldId] ?? colors.primary;
              final y = (data[i][fieldId] as double?) ?? 0.0;
              return BarChartRodData(
                toY: y,
                color: color,
                width: 12,
                borderRadius: BorderRadius.circular(4),
              );
            }).toList(),
          );
        }),
      ),
    );
  }
}
