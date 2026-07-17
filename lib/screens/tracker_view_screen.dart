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
import 'notification_builder_screen.dart';
import 'log_history_screen.dart';
import '../utils/error_mapper.dart';
import '../widgets/flexi_error_ui.dart';

class TrackerViewScreen extends StatefulWidget {
  final Tracker tracker;

  const TrackerViewScreen({Key? key, required this.tracker}) : super(key: key);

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

  // For charts
  bool _showChart = true;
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
              f.type == TrackerFieldType.boolean ||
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

      await appState.logDailyEntry(
        _tracker.id,
        processedData,
        entryDate: _entryDate,
      );

      _formData.clear();
      setState(() => _entryDate = DateTime.now()); // Reset date after save
      await _fetchData();

      // Scheduled notifications via NotificationService.syncTrackerNotifications
      // handle reminders automatically — no manual trigger needed on entry save.

      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('Entry saved!')));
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
      }
    }
  }

  // --- Chart Calculation Logic ---
  List<Map<String, dynamic>> _getGroupedData() {
    if (_entries.isEmpty) return [];

    final revEntries = _entries.reversed.toList();
    final Map<String, Map<String, dynamic>> grouped = {};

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
        for (var fieldId in _selectedChartFields) {
          grouped[groupKey]![fieldId] = 0.0;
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
      }
    }

    return grouped.values.toList();
  }

  Color _getChartColor(int index) {
    final chartColors = [
      const Color(0xFF6750A4),
      Colors.orange,
      Colors.green,
      Colors.purple,
      Colors.redAccent,
      Colors.teal,
    ];
    return chartColors[index % chartColors.length];
  }
  // --- End Chart Calculation Logic ---

  Widget _buildInput(TrackerField field) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final colors = Theme.of(context).extension<AppThemeColors>()!;
    final value = _formData[field.id];

    IconData icon = Icons.data_object;
    if (field.type == TrackerFieldType.number) icon = Icons.tag;
    if (field.type == TrackerFieldType.text) icon = Icons.notes;
    if (field.label.toLowerCase().contains('date') ||
        field.label.toLowerCase().contains('time'))
      icon = Icons.schedule;
    if (field.label.toLowerCase().contains('weight'))
      icon = Icons.monitor_weight;
    if (field.label.toLowerCase().contains('calorie')) icon = Icons.restaurant;

    final label =
        '${field.label} ${field.unit != null ? "(${field.unit})" : ""}';

    switch (field.type) {
      case TrackerFieldType.boolean:
        return Padding(
          padding: const EdgeInsets.only(bottom: 24),
          child: SwitchListTile(
            title: Text(
              field.label,
              style: const TextStyle(fontWeight: FontWeight.bold),
            ),
            subtitle: field.unit != null ? Text(field.unit!) : null,
            value: value ?? false,
            onChanged: (val) => _handleInputChange(field.id, val),
            activeColor: colors.primary,
          ),
        );

      case TrackerFieldType.number:
      case TrackerFieldType.slider:
        if (field.type == TrackerFieldType.slider) {
          final double minVal = field.minValue ?? 0;
          final double maxVal = field.maxValue ?? 10;
          final double step = field.step ?? 1;
          final divisions = step > 0
              ? ((maxVal - minVal) / step).round()
              : null;

          return Padding(
            padding: const EdgeInsets.only(bottom: 24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      label,
                      style: const TextStyle(fontWeight: FontWeight.bold),
                    ),
                    Text(
                      (value ?? minVal).toString(),
                      style: TextStyle(
                        color: colors.primary,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ],
                ),
                Slider(
                  value: (value ?? minVal).toDouble().clamp(minVal, maxVal),
                  min: minVal,
                  max: maxVal,
                  divisions: divisions,
                  label: (value ?? minVal).toString(),
                  onChanged: (val) => _handleInputChange(field.id, val),
                  activeColor: colors.primary,
                ),
              ],
            ),
          );
        }
        return Padding(
          padding: const EdgeInsets.only(bottom: 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(
                    icon,
                    size: 18,
                    color: isDark ? Colors.grey[400] : Colors.grey[600],
                  ),
                  const SizedBox(width: 8),
                  Text(
                    label,
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      color: isDark ? Colors.grey[400] : Colors.grey[600],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              TextFormField(
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                initialValue: value?.toString() ?? '',
                onChanged: (val) =>
                    _handleInputChange(field.id, double.tryParse(val) ?? 0),
                decoration: InputDecoration(
                  filled: true,
                  fillColor: colors.surfaceContainerLowest,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(16),
                    borderSide: BorderSide(
                      color: isDark ? Colors.grey[800]! : Colors.grey[300]!,
                    ),
                  ),
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 20,
                    vertical: 20,
                  ),
                  hintText: '0',
                  suffixText: field.unit,
                ),
                style: const TextStyle(
                  fontSize: 24,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ],
          ),
        );

      case TrackerFieldType.list:
        final options = field.options ?? [];
        final List<String> selected = List<String>.from(value ?? []);
        return Padding(
          padding: const EdgeInsets.only(bottom: 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(label, style: const TextStyle(fontWeight: FontWeight.bold)),
              Wrap(
                spacing: 8,
                children: options.map((opt) {
                  final isSel = selected.contains(opt);
                  return FilterChip(
                    label: Text(opt),
                    selected: isSel,
                    onSelected: (val) {
                      if (val) {
                        selected.add(opt);
                      } else {
                        selected.remove(opt);
                      }
                      _handleInputChange(field.id, selected);
                    },
                  );
                }).toList(),
              ),
            ],
          ),
        );

      case TrackerFieldType.duration:
        final int totalSeconds = value is int
            ? value
            : (value is double ? value.toInt() : 0);
        final durHours = totalSeconds ~/ 3600;
        final durMinutes = (totalSeconds % 3600) ~/ 60;
        final durSeconds = totalSeconds % 60;
        final timeStr = totalSeconds == 0
            ? 'Tap to set duration'
            : '${durHours.toString().padLeft(2, '0')}h '
                  '${durMinutes.toString().padLeft(2, '0')}m '
                  '${durSeconds.toString().padLeft(2, '0')}s';

        return Padding(
          padding: const EdgeInsets.only(bottom: 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(label, style: const TextStyle(fontWeight: FontWeight.bold)),
              const SizedBox(height: 8),
              InkWell(
                borderRadius: BorderRadius.circular(12),
                onTap: () {
                  Duration pickerDuration = Duration(seconds: totalSeconds);
                  showModalBottomSheet(
                    context: context,
                    backgroundColor: Colors.transparent,
                    builder: (ctx) {
                      final isDarkSheet =
                          Theme.of(ctx).brightness == Brightness.dark;
                      return Container(
                        decoration: BoxDecoration(
                          color: isDarkSheet
                              ? const Color(0xFF1C1C1E)
                              : Colors.white,
                          borderRadius: const BorderRadius.vertical(
                            top: Radius.circular(20),
                          ),
                        ),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const SizedBox(height: 12),
                            Container(
                              width: 40,
                              height: 4,
                              decoration: BoxDecoration(
                                color: Colors.grey[500],
                                borderRadius: BorderRadius.circular(2),
                              ),
                            ),
                            Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 16,
                                vertical: 12,
                              ),
                              child: Row(
                                mainAxisAlignment:
                                    MainAxisAlignment.spaceBetween,
                                children: [
                                  TextButton(
                                    onPressed: () => Navigator.pop(ctx),
                                    child: const Text('Cancel'),
                                  ),
                                  Text(
                                    field.label,
                                    style: const TextStyle(
                                      fontWeight: FontWeight.bold,
                                      fontSize: 16,
                                    ),
                                  ),
                                  TextButton(
                                    onPressed: () {
                                      _handleInputChange(
                                        field.id,
                                        pickerDuration.inSeconds,
                                      );
                                      Navigator.pop(ctx);
                                    },
                                    child: const Text(
                                      'Done',
                                      style: TextStyle(
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            SizedBox(
                              height: 200,
                              child: CupertinoTimerPicker(
                                mode: CupertinoTimerPickerMode.hms,
                                initialTimerDuration: Duration(
                                  seconds: totalSeconds,
                                ),
                                onTimerDurationChanged: (Duration d) {
                                  pickerDuration = d;
                                },
                              ),
                            ),
                            const SizedBox(height: 24),
                          ],
                        ),
                      );
                    },
                  );
                },
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 18,
                  ),
                  decoration: BoxDecoration(
                    color: colors.surfaceContainerLowest,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: isDark ? Colors.grey[800]! : Colors.grey[300]!,
                    ),
                  ),
                  child: Row(
                    children: [
                      Icon(Icons.timer_outlined, color: colors.primary),
                      const SizedBox(width: 12),
                      Text(
                        timeStr,
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                          color: totalSeconds == 0
                              ? (isDark ? Colors.grey[500] : Colors.grey[400])
                              : null,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        );

      case TrackerFieldType.photo:
        return Padding(
          padding: const EdgeInsets.only(bottom: 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(label, style: const TextStyle(fontWeight: FontWeight.bold)),
              const SizedBox(height: 8),
              if (value != null) ...[
                ClipRRect(
                  borderRadius: BorderRadius.circular(12),
                  child: value.toString().startsWith('http')
                      ? Image.network(
                          value.toString(),
                          height: 200,
                          width: double.infinity,
                          fit: BoxFit.cover,
                          errorBuilder: (context, error, stackTrace) =>
                              Container(
                                height: 200,
                                color: Colors.grey[300],
                                child: const Icon(Icons.broken_image),
                              ),
                        )
                      : Image.file(
                          File(value.toString()),
                          height: 200,
                          width: double.infinity,
                          fit: BoxFit.cover,
                        ),
                ),
                const SizedBox(height: 8),
              ],
              OutlinedButton.icon(
                onPressed: () async {
                  final picker = ImagePicker();
                  final image = await picker.pickImage(
                    source: ImageSource.camera,
                  );
                  if (image != null) {
                    _handleInputChange(field.id, image.path);
                  }
                },
                icon: const Icon(Icons.camera_alt),
                label: Text(value == null ? 'Take Photo' : 'Retake Photo'),
              ),
            ],
          ),
        );

      case TrackerFieldType.location:
        return Padding(
          padding: const EdgeInsets.only(bottom: 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(label, style: const TextStyle(fontWeight: FontWeight.bold)),
              const SizedBox(height: 8),
              if (value != null && value.toString().isNotEmpty)
                Container(
                  margin: const EdgeInsets.only(bottom: 8),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 10,
                  ),
                  decoration: BoxDecoration(
                    color: colors.primary.withValues(alpha: 0.08),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: colors.primary.withValues(alpha: 0.3),
                    ),
                  ),
                  child: Row(
                    children: [
                      Icon(Icons.location_on, color: colors.primary, size: 18),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          value.toString(),
                          style: TextStyle(
                            color: colors.primary,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              OutlinedButton.icon(
                onPressed: () async {
                  final controller = TextEditingController(
                    text: value?.toString() ?? '',
                  );
                  final result = await showDialog<String>(
                    context: context,
                    builder: (ctx) => AlertDialog(
                      title: const Text('Enter Location'),
                      content: TextField(
                        controller: controller,
                        autofocus: true,
                        decoration: const InputDecoration(
                          hintText: 'e.g. Ataşehir, Istanbul',
                          prefixIcon: Icon(Icons.location_on),
                        ),
                        textCapitalization: TextCapitalization.words,
                      ),
                      actions: [
                        TextButton(
                          onPressed: () => Navigator.pop(ctx),
                          child: const Text('Cancel'),
                        ),
                        ElevatedButton(
                          onPressed: () =>
                              Navigator.pop(ctx, controller.text.trim()),
                          child: const Text('Confirm'),
                        ),
                      ],
                    ),
                  );
                  if (result != null && result.isNotEmpty) {
                    _handleInputChange(field.id, result);
                  }
                },
                icon: const Icon(Icons.pin_drop_outlined),
                label: Text(
                  value == null || value.toString().isEmpty
                      ? '📍 Pick Location'
                      : 'Change Location',
                ),
              ),
            ],
          ),
        );

      case TrackerFieldType.text:
        // Attempt to detect if this text field should be a date picker based on label
        final isDate = field.label.toLowerCase().contains('date');
        final isTime = field.label.toLowerCase().contains('time');

        if (isDate || isTime) {
          return Padding(
            padding: const EdgeInsets.only(bottom: 24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(
                      icon,
                      size: 18,
                      color: isDark ? Colors.grey[400] : Colors.grey[600],
                    ),
                    const SizedBox(width: 8),
                    Text(
                      label,
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        color: isDark ? Colors.grey[400] : Colors.grey[600],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                TextFormField(
                  controller: TextEditingController(
                    text: value?.toString() ?? '',
                  ),
                  readOnly: true,
                  onTap: () async {
                    final date = await showDatePicker(
                      context: context,
                      initialDate: DateTime.now(),
                      firstDate: DateTime(2000),
                      lastDate: DateTime(2100),
                    );
                    if (date != null && mounted) {
                      if (!isTime) {
                        _handleInputChange(
                          field.id,
                          "${date.year}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}",
                        );
                      } else {
                        final time = await showTimePicker(
                          context: context,
                          initialTime: TimeOfDay.now(),
                        );
                        if (time != null) {
                          final dt = DateTime(
                            date.year,
                            date.month,
                            date.day,
                            time.hour,
                            time.minute,
                          );
                          _handleInputChange(field.id, dt.toIso8601String());
                        }
                      }
                    }
                  },
                  decoration: InputDecoration(
                    filled: true,
                    fillColor: colors.surfaceContainerLowest,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(16),
                      borderSide: BorderSide(
                        color: isDark ? Colors.grey[800]! : Colors.grey[300]!,
                      ),
                    ),
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 20,
                      vertical: 20,
                    ),
                    suffixIcon: Icon(
                      Icons.calendar_today,
                      color: colors.primary,
                    ),
                  ),
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ],
            ),
          );
        }

        return Padding(
          padding: const EdgeInsets.only(bottom: 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(
                    icon,
                    size: 18,
                    color: isDark ? Colors.grey[400] : Colors.grey[600],
                  ),
                  const SizedBox(width: 8),
                  Text(
                    label,
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      color: isDark ? Colors.grey[400] : Colors.grey[600],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              TextFormField(
                initialValue: value?.toString() ?? '',
                onChanged: (val) => _handleInputChange(field.id, val),
                decoration: InputDecoration(
                  filled: true,
                  fillColor: colors.surfaceContainerLowest,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(16),
                    borderSide: BorderSide(
                      color: isDark ? Colors.grey[800]! : Colors.grey[300]!,
                    ),
                  ),
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 20,
                    vertical: 20,
                  ),
                ),
                style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ],
          ),
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).extension<AppThemeColors>()!;
    if (_loading)
      return const Scaffold(body: Center(child: CircularProgressIndicator()));

    final isDark = Theme.of(context).brightness == Brightness.dark;
    final plottableFields = _tracker.fields
        .where((f) =>
            f.type == TrackerFieldType.number ||
            f.type == TrackerFieldType.slider ||
            f.type == TrackerFieldType.boolean ||
            f.type == TrackerFieldType.duration)
        .toList();

    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          onPressed: () => Navigator.pop(context),
        ),
        title: Text(_tracker.name, style: const TextStyle(fontSize: 18)),
        actions: [
          IconButton(
            icon: const Icon(Icons.history),
            onPressed: () {
              Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (context) => LogHistoryScreen(tracker: _tracker),
                ),
              );
            },
          ),
          IconButton(
            icon: Icon(
              _tracker.notificationsEnabled
                  ? Icons.notifications_active
                  : Icons.notifications_off,
            ),
            color: _tracker.notificationsEnabled ? colors.primary : Colors.grey,
            onPressed: _toggleNotifications,
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          // Basic Chart Placeholder or Implementation
          if (_entries.isNotEmpty && plottableFields.isNotEmpty) ...[
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: isDark
                    ? colors.surfaceContainerLowest
                    : colors.surfaceContainerLowest,
                borderRadius: BorderRadius.circular(16),
                border: isDark ? Border.all(color: Colors.grey[800]!) : null,
                boxShadow: isDark ? [] : colors.ambientShadow,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Row(
                        children: [
                          Icon(
                            Icons.analytics,
                            color: colors.primary,
                            size: 20,
                          ),
                          const SizedBox(width: 8),
                          const Text(
                            'Overview',
                            style: TextStyle(fontWeight: FontWeight.bold),
                          ),
                        ],
                      ),
                      Row(
                        children: [
                          DropdownButton<String>(
                            value: _chartGrouping,
                            underline: const SizedBox(),
                            icon: const Icon(Icons.arrow_drop_down, size: 16),
                            style: TextStyle(
                              fontSize: 12,
                              color: isDark ? Colors.white : Colors.black,
                            ),
                            items: const [
                              DropdownMenuItem(
                                value: 'daily',
                                child: Text('Daily'),
                              ),
                              DropdownMenuItem(
                                value: 'weekly',
                                child: Text('Weekly'),
                              ),
                              DropdownMenuItem(
                                value: 'monthly',
                                child: Text('Monthly'),
                              ),
                            ],
                            onChanged: (val) {
                              if (val != null) {
                                setState(() => _chartGrouping = val);
                                Provider.of<AppState>(
                                  context,
                                  listen: false,
                                ).setChartGrouping(_tracker.id, val);
                              }
                            },
                          ),
                          const SizedBox(width: 8),
                          // Toggle Chart Type
                          Container(
                            height: 30,
                            decoration: BoxDecoration(
                              color: isDark
                                  ? Colors.grey[800]
                                  : Colors.grey[200],
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Row(
                              children: [
                                GestureDetector(
                                  onTap: () {
                                    setState(() => _chartType = 'line');
                                    Provider.of<AppState>(
                                      context,
                                      listen: false,
                                    ).setChartType(_tracker.id, 'line');
                                  },
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 8,
                                      vertical: 4,
                                    ),
                                    decoration: BoxDecoration(
                                      color: _chartType == 'line'
                                          ? colors.primary
                                          : Colors.transparent,
                                      borderRadius: BorderRadius.circular(8),
                                    ),
                                    child: Icon(
                                      Icons.show_chart,
                                      size: 16,
                                      color: _chartType == 'line'
                                          ? Colors.white
                                          : (isDark
                                                ? Colors.grey[400]
                                                : Colors.grey[600]),
                                    ),
                                  ),
                                ),
                                GestureDetector(
                                  onTap: () {
                                    setState(() => _chartType = 'bar');
                                    Provider.of<AppState>(
                                      context,
                                      listen: false,
                                    ).setChartType(_tracker.id, 'bar');
                                  },
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 8,
                                      vertical: 4,
                                    ),
                                    decoration: BoxDecoration(
                                      color: _chartType == 'bar'
                                          ? colors.primary
                                          : Colors.transparent,
                                      borderRadius: BorderRadius.circular(8),
                                    ),
                                    child: Icon(
                                      Icons.bar_chart,
                                      size: 16,
                                      color: _chartType == 'bar'
                                          ? Colors.white
                                          : (isDark
                                                ? Colors.grey[400]
                                                : Colors.grey[600]),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),

                  // Chart Field Filters
                  if (plottableFields.isNotEmpty) ...[
                    SizedBox(
                      height: 40,
                      child: ListView.builder(
                        scrollDirection: Axis.horizontal,
                        itemCount: plottableFields.length,
                        itemBuilder: (context, index) {
                          final f = plottableFields[index];
                          final id = f.id;
                          final isSelected = _selectedChartFields.contains(id);
                          final fieldColor = _fieldColors[id] ??
                              _getChartColor(
                                _tracker.fields.indexWhere((field) => field.id == id),
                              );
                          return Padding(
                            padding: const EdgeInsets.only(right: 8.0),
                            child: GestureDetector(
                              onLongPress: () => _showColorPicker(f),
                              child: FilterChip(
                                avatar: CircleAvatar(
                                  backgroundColor: fieldColor,
                                  radius: 5,
                                ),
                                label: Text(
                                  f.label,
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: isSelected
                                        ? Colors.white
                                        : (isDark
                                              ? Colors.grey[400]
                                              : Colors.grey[800]),
                                  ),
                                ),
                                selected: isSelected,
                                selectedColor: fieldColor,
                                checkmarkColor: Colors.white,
                                backgroundColor: isDark
                                    ? Colors.grey[800]
                                    : Colors.grey[200],
                                onSelected: (bool selected) {
                                  setState(() {
                                    if (selected) {
                                      _selectedChartFields.add(id);
                                    } else {
                                      if (_selectedChartFields.length > 1) {
                                        _selectedChartFields.remove(id);
                                      } else {
                                        ScaffoldMessenger.of(context).showSnackBar(
                                          const SnackBar(
                                            content: Text(
                                              'At least one field must be selected for the chart.',
                                            ),
                                          ),
                                        );
                                      }
                                    }
                                  });
                                },
                              ),
                            ),
                          );
                        },
                      ),
                    ),
                    const SizedBox(height: 8),
                    Center(
                      child: Text(
                        'Tip: Long-press any tag above to customize its chart color.',
                        style: TextStyle(
                          fontSize: 10,
                          color: isDark ? Colors.grey[500] : Colors.grey[600],
                          fontStyle: FontStyle.italic,
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),
                  ],

                  // Dynamic Chart using fl_chart
                  if (_entries.isNotEmpty && _selectedChartFields.isNotEmpty)
                    SizedBox(
                      height: 200,
                      child: _chartType == 'line'
                          ? LineChart(
                              LineChartData(
                                lineTouchData: LineTouchData(
                                  enabled: true,
                                  touchTooltipData: LineTouchTooltipData(
                                    getTooltipColor: (_) => isDark
                                        ? Colors.grey[850]!
                                        : Colors.white,
                                    getTooltipItems: (List<LineBarSpot> touchedSpots) {
                                      return touchedSpots.map((touchedSpot) {
                                        final fieldId = _selectedChartFields[touchedSpot.barIndex];
                                        final field = _tracker.fields.firstWhere((f) => f.id == fieldId);
                                        final color = _fieldColors[fieldId] ?? colors.primary;
                                        
                                        String valueStr = touchedSpot.y.toStringAsFixed(1);
                                        if (field.type == TrackerFieldType.boolean) {
                                          valueStr = touchedSpot.y >= 1.0 ? 'Yes' : 'No';
                                        } else if (field.type == TrackerFieldType.duration) {
                                          final seconds = touchedSpot.y.toInt();
                                          if (seconds >= 3600) {
                                            valueStr = '${seconds ~/ 3600}h ${(seconds % 3600) ~/ 60}m';
                                          } else if (seconds >= 60) {
                                            valueStr = '${seconds ~/ 60}m ${seconds % 60}s';
                                          } else {
                                            valueStr = '${seconds}s';
                                          }
                                        } else if (field.unit != null && field.unit!.isNotEmpty) {
                                          valueStr = '$valueStr ${field.unit}';
                                        }
                                        
                                        return LineTooltipItem(
                                          '${field.label}: $valueStr',
                                          TextStyle(
                                            color: color,
                                            fontWeight: FontWeight.bold,
                                            fontSize: 12,
                                          ),
                                        );
                                      }).toList();
                                    },
                                  ),
                                ),
                                gridData: const FlGridData(show: false),
                                titlesData: FlTitlesData(
                                  topTitles: const AxisTitles(
                                    sideTitles: SideTitles(showTitles: false),
                                  ),
                                  rightTitles: const AxisTitles(
                                    sideTitles: SideTitles(showTitles: false),
                                  ),
                                  leftTitles: const AxisTitles(
                                    sideTitles: SideTitles(showTitles: false),
                                  ),
                                  bottomTitles: AxisTitles(
                                    sideTitles: SideTitles(
                                      showTitles: true,
                                      reservedSize: 22,
                                      interval: 1,
                                      getTitlesWidget: (value, meta) {
                                        final grouped = _getGroupedData();
                                        if (value.toInt() >= 0 &&
                                            value.toInt() < grouped.length) {
                                          return Padding(
                                            padding: const EdgeInsets.only(
                                              top: 8.0,
                                            ),
                                            child: Text(
                                              grouped[value.toInt()]['label']
                                                  .toString(),
                                              style: TextStyle(
                                                fontSize: 10,
                                                color: isDark
                                                    ? Colors.grey[400]
                                                    : Colors.grey[600],
                                              ),
                                            ),
                                          );
                                        }
                                        return const Text('');
                                      },
                                    ),
                                  ),
                                ),
                                borderData: FlBorderData(show: false),
                                lineBarsData: _selectedChartFields.map((
                                  fieldId,
                                ) {
                                  final grouped = _getGroupedData();
                                  final spots = grouped.asMap().entries.map((
                                    e,
                                  ) {
                                    return FlSpot(
                                      e.key.toDouble(),
                                      e.value[fieldId] ?? 0.0,
                                    );
                                  }).toList();

                                  final color = _fieldColors[fieldId] ??
                                      _getChartColor(
                                        _tracker.fields.indexWhere((f) => f.id == fieldId),
                                      );

                                  return LineChartBarData(
                                    spots: spots,
                                    isCurved: true,
                                    color: color,
                                    barWidth: 3,
                                    isStrokeCapRound: true,
                                    dotData: const FlDotData(show: true),
                                    belowBarData: BarAreaData(show: false),
                                  );
                                }).toList(),
                              ),
                            )
                          : BarChart(
                              BarChartData(
                                gridData: const FlGridData(show: false),
                                titlesData: FlTitlesData(
                                  topTitles: const AxisTitles(
                                    sideTitles: SideTitles(showTitles: false),
                                  ),
                                  rightTitles: const AxisTitles(
                                    sideTitles: SideTitles(showTitles: false),
                                  ),
                                  leftTitles: const AxisTitles(
                                    sideTitles: SideTitles(showTitles: false),
                                  ),
                                  bottomTitles: AxisTitles(
                                    sideTitles: SideTitles(
                                      showTitles: true,
                                      reservedSize: 22,
                                      interval: 1,
                                      getTitlesWidget: (value, meta) {
                                        final grouped = _getGroupedData();
                                        if (value.toInt() >= 0 &&
                                            value.toInt() < grouped.length) {
                                          return Padding(
                                            padding: const EdgeInsets.only(
                                              top: 8.0,
                                            ),
                                            child: Text(
                                              grouped[value.toInt()]['label']
                                                  .toString(),
                                              style: TextStyle(
                                                fontSize: 10,
                                                color: isDark
                                                    ? Colors.grey[400]
                                                    : Colors.grey[600],
                                              ),
                                            ),
                                          );
                                        }
                                        return const Text('');
                                      },
                                    ),
                                  ),
                                ),
                                borderData: FlBorderData(show: false),
                                barTouchData: BarTouchData(
                                  enabled: true,
                                  touchTooltipData: BarTouchTooltipData(
                                    getTooltipColor: (_) => isDark
                                        ? Colors.grey[800]!
                                        : Colors.white,
                                    getTooltipItem:
                                        (group, groupIndex, rod, rodIndex) {
                                          final grouped = _getGroupedData();
                                          final title =
                                              grouped[groupIndex]['label']
                                                  .toString();
                                          final fieldId = _selectedChartFields[rodIndex];
                                          final field = _tracker.fields.firstWhere((f) => f.id == fieldId);
                                          final color = _fieldColors[fieldId] ?? colors.primary;

                                          String valueStr = rod.toY.toStringAsFixed(1);
                                          if (field.type == TrackerFieldType.boolean) {
                                            valueStr = rod.toY >= 1.0 ? 'Yes' : 'No';
                                          } else if (field.type == TrackerFieldType.duration) {
                                            final seconds = rod.toY.toInt();
                                            if (seconds >= 3600) {
                                              valueStr = '${seconds ~/ 3600}h ${(seconds % 3600) ~/ 60}m';
                                            } else if (seconds >= 60) {
                                              valueStr = '${seconds ~/ 60}m ${seconds % 60}s';
                                            } else {
                                              valueStr = '${seconds}s';
                                            }
                                          } else if (field.unit != null && field.unit!.isNotEmpty) {
                                            valueStr = '$valueStr ${field.unit}';
                                          }

                                          return BarTooltipItem(
                                            '$title\n',
                                            TextStyle(
                                              color: isDark
                                                  ? Colors.white
                                                  : Colors.black,
                                              fontWeight: FontWeight.bold,
                                              fontSize: 12,
                                            ),
                                            children: <TextSpan>[
                                              TextSpan(
                                                text: '${field.label}: $valueStr',
                                                style: TextStyle(
                                                  color: color,
                                                  fontSize: 12,
                                                  fontWeight: FontWeight.bold,
                                                ),
                                              ),
                                            ],
                                          );
                                        },
                                  ),
                                ),
                                barGroups: () {
                                  final grouped = _getGroupedData();
                                  return grouped.asMap().entries.map((e) {
                                    return BarChartGroupData(
                                      x: e.key,
                                      barRods: _selectedChartFields.map((
                                        fieldId,
                                      ) {
                                        return BarChartRodData(
                                          toY: e.value[fieldId] ?? 0.0,
                                           color: _fieldColors[fieldId] ??
                                               _getChartColor(
                                                 _tracker.fields.indexWhere((f) => f.id == fieldId),
                                               ),
                                          width: 16,
                                          borderRadius:
                                              const BorderRadius.vertical(
                                                top: Radius.circular(4),
                                              ),
                                        );
                                      }).toList(),
                                    );
                                  }).toList();
                                }(),
                              ),
                            ),
                    ),
                  if (_entries.isEmpty || _selectedChartFields.isEmpty)
                    SizedBox(
                      height: 200,
                      child: Center(
                        child: Text(
                          _entries.isEmpty
                              ? 'No entries yet'
                              : 'No numeric data to chart',
                          style: TextStyle(
                            color: isDark ? Colors.grey[600] : Colors.grey[400],
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 24),
            Divider(color: isDark ? Colors.grey[800] : Colors.grey[200]),
            const SizedBox(height: 24),
          ],

          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text(
                'Log New Entry',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
              ),
              // Tappable date pill
              GestureDetector(
                onTap: () => _showDatePicker(context, colors, isDark),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 200),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: colors.primary.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(
                      color: colors.primary.withValues(alpha: 0.3),
                      width: 1,
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.calendar_month_rounded,
                        size: 14,
                        color: colors.primary,
                      ),
                      const SizedBox(width: 5),
                      Text(
                        _formatEntryDate(_entryDate),
                        style: TextStyle(
                          color: colors.primary,
                          fontSize: 12,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 24),

          // Dynamic Form
          ..._tracker.fields.map((field) => _buildInput(field)),

          const SizedBox(height: 16),
          ElevatedButton.icon(
            onPressed: _submitting ? null : _handleSubmit,
            icon: _submitting
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(
                      color: Colors.white,
                      strokeWidth: 2,
                    ),
                  )
                : const Icon(Icons.check_circle),
            label: const Text(
              'Save Entry',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
            ),
            style: ElevatedButton.styleFrom(
              backgroundColor: colors.primary,
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(vertical: 20),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
              ),
              elevation: 4,
            ),
          ),
          const SizedBox(height: 48),
        ],
      ),
    );
  }
}
