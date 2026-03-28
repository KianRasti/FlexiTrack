import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:fl_chart/fl_chart.dart';
import '../providers/app_state.dart';
import '../services/database_service.dart';
import '../models/models.dart';
import '../utils/theme.dart';
import 'schema_editor_screen.dart';
import 'notification_builder_screen.dart';
import 'log_history_screen.dart';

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
  Map<String, dynamic> _schemaMap = {};

  // For charts
  bool _showChart = true;
  String _chartType = 'line';
  String _chartGrouping = 'daily';
  List<String> _selectedChartFields = [];

  @override
  void initState() {
    super.initState();
    _tracker = widget.tracker;
    _fetchData();
  }

  Future<void> _fetchData() async {
    final appState = Provider.of<AppState>(context, listen: false);
    final entries = appState.recentEntries;

    final allEntries = await appState.getEntriesForTracker(_tracker.id);

    setState(() {
      _entries = (allEntries as List).cast<Entry>();
      _loading = false;

      try {
        _schemaMap = jsonDecode(_tracker.schema);
      } catch (e) {
        try {
          // If the AI returned an invalid json string with single quotes (e.g "{'tracker_name': ...}")
          String sanitized = _tracker.schema.replaceAll("'", '"');
          _schemaMap = jsonDecode(sanitized);
        } catch (e2) {
          _schemaMap = {};
          print("Schema decode error: $e2");
        }
      }

      // Load Chart Preferences
      appState.getChartType(_tracker.id).then((value) {
        if (mounted) setState(() => _chartType = value);
      });
      appState.getChartGrouping(_tracker.id).then((value) {
        if (mounted) setState(() => _chartGrouping = value);
      });

      if (_schemaMap.containsKey('data_points')) {
        final dataPoints = _schemaMap['data_points'] as List;
        final numericFields = dataPoints
            .where((dp) => dp['data_type'] == 'number')
            .toList();

        if (_selectedChartFields.isEmpty && numericFields.isNotEmpty) {
          _selectedChartFields = [numericFields.first['id']];
        }
      }
    });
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
      await DatabaseService.instance.addEntry(
        _tracker.id,
        jsonEncode(_formData),
      );

      _formData.clear();
      await _fetchData();
      await appState.fetchData(); // Update global state

      // Scheduled notifications via NotificationService.syncTrackerNotifications
      // handle reminders automatically — no manual trigger needed on entry save.

      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('Entry saved!')));
      }
    } catch (e) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Failed to save entry: \$e')));
    } finally {
      setState(() => _submitting = false);
    }
  }

  Future<void> _toggleNotifications() async {
    final updated = await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => NotificationBuilderScreen(tracker: _tracker),
      ),
    );

    if (updated == true && mounted) {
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
    if (_schemaMap.containsKey('data_points')) {
      final dataPoints = _schemaMap['data_points'] as List;
      for (var dp in dataPoints) {
        if (dp['data_type'] == 'date' || dp['data_type'] == 'datetime') {
          dateFieldId = dp['id'];
          break;
        }
      }
    }

    for (var entry in revEntries) {
      final Map<String, dynamic> data;
      try {
        data = jsonDecode(entry.data);
      } catch (e) {
        continue;
      }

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
        final val = data[fieldId] ?? 0;
        final numVal = (val is num) ? val.toDouble() : 0.0;
        grouped[groupKey]![fieldId] =
            (grouped[groupKey]![fieldId] as double) + numVal;
      }
    }

    return grouped.values.toList();
  }

  Color _getChartColor(int index) {
    const colors = [
      AppTheme.primary,
      Colors.orange,
      Colors.green,
      Colors.purple,
      Colors.redAccent,
      Colors.teal,
    ];
    return colors[index % colors.length];
  }
  // --- End Chart Calculation Logic ---

  Widget _buildInput(Map<String, dynamic> dp) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final value = _formData[dp['id']];

    IconData icon = Icons.data_object;
    if (dp['data_type'] == 'number') icon = Icons.tag;
    if (dp['data_type'] == 'text') icon = Icons.notes;
    if (dp['data_type'] == 'timestamp' || dp['data_type'] == 'datetime')
      icon = Icons.schedule;
    if ((dp['label']?.toString() ?? '').toLowerCase().contains('weight'))
      icon = Icons.monitor_weight;
    if ((dp['label']?.toString() ?? '').toLowerCase().contains('calorie'))
      icon = Icons.restaurant;

    final label =
        '${dp["label"]?.toString() ?? "Unknown"} ${dp["unit"] != null ? "(${dp["unit"]})" : ""}';

    if (dp['data_type'] == 'number') {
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
              onChanged: (val) => _handleInputChange(
                dp['id']?.toString() ?? '',
                double.tryParse(val) ?? 0,
              ),
              decoration: InputDecoration(
                filled: true,
                fillColor: isDark
                    ? AppTheme.surfaceDark
                    : AppTheme.surfaceLight,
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
                suffixText: dp['unit'],
              ),
              style: const TextStyle(fontSize: 24, fontWeight: FontWeight.bold),
            ),
          ],
        ),
      );
    }

    if (dp['data_type'] == 'select' || dp['options'] != null) {
      final options = (dp['options'] as List).cast<String>();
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
            DropdownButtonFormField<String>(
              value: value,
              items: options
                  .map((opt) => DropdownMenuItem(value: opt, child: Text(opt)))
                  .toList(),
              onChanged: (val) =>
                  _handleInputChange(dp['id']?.toString() ?? '', val),
              decoration: InputDecoration(
                filled: true,
                fillColor: isDark
                    ? AppTheme.surfaceDark
                    : AppTheme.surfaceLight,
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
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.bold,
                color: isDark ? Colors.white : Colors.black,
              ),
            ),
          ],
        ),
      );
    }

    final isDateType =
        dp['data_type'] == 'datetime' ||
        dp['data_type'] == 'date' ||
        dp['data_type'] == 'timestamp';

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
          isDateType
              ? TextFormField(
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
                      if (dp['data_type'] == 'date') {
                        _handleInputChange(
                          dp['id']?.toString() ?? '',
                          "\${date.year}-\${date.month.toString().padLeft(2, '0')}-\${date.day.toString().padLeft(2, '0')}",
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
                          _handleInputChange(
                            dp['id']?.toString() ?? '',
                            dt.toIso8601String(),
                          );
                        }
                      }
                    }
                  },
                  decoration: InputDecoration(
                    filled: true,
                    fillColor: isDark
                        ? AppTheme.surfaceDark
                        : AppTheme.surfaceLight,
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
                      color: AppTheme.primary,
                    ),
                  ),
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                  ),
                )
              : TextFormField(
                  initialValue: value?.toString() ?? '',
                  onChanged: (val) =>
                      _handleInputChange(dp['id']?.toString() ?? '', val),
                  decoration: InputDecoration(
                    filled: true,
                    fillColor: isDark
                        ? AppTheme.surfaceDark
                        : AppTheme.surfaceLight,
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

  @override
  Widget build(BuildContext context) {
    if (_loading)
      return const Scaffold(body: Center(child: CircularProgressIndicator()));

    final isDark = Theme.of(context).brightness == Brightness.dark;
    final dataPoints = _schemaMap['data_points'] as List? ?? [];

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
            color: _tracker.notificationsEnabled
                ? AppTheme.primary
                : Colors.grey,
            onPressed: _toggleNotifications,
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          // Basic Chart Placeholder or Implementation
          if (_entries.isNotEmpty &&
              dataPoints.any((dp) => dp['data_type'] == 'number')) ...[
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: isDark ? AppTheme.surfaceDark : AppTheme.surfaceLight,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(
                  color: isDark ? Colors.grey[800]! : Colors.grey[200]!,
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Row(
                        children: [
                          const Icon(
                            Icons.analytics,
                            color: AppTheme.primary,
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
                                          ? AppTheme.primary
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
                                          ? AppTheme.primary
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
                  if (dataPoints
                      .where((dp) => dp['data_type'] == 'number')
                      .isNotEmpty) ...[
                    Wrap(
                      spacing: 8.0,
                      runSpacing: 4.0,
                      children: dataPoints
                          .where((dp) => dp['data_type'] == 'number')
                          .map((dp) {
                            final id = dp['id'].toString();
                            final isSelected = _selectedChartFields.contains(
                              id,
                            );
                            return FilterChip(
                              label: Text(
                                dp['label']?.toString() ?? 'Unknown',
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
                              selectedColor: AppTheme.primary,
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
                                      ScaffoldMessenger.of(
                                        context,
                                      ).showSnackBar(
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
                            );
                          })
                          .toList(),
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

                                  final color = _getChartColor(
                                    _selectedChartFields.indexOf(fieldId),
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
                                          return BarTooltipItem(
                                            '$title\n',
                                            TextStyle(
                                              color: isDark
                                                  ? Colors.white
                                                  : Colors.black,
                                              fontWeight: FontWeight.bold,
                                              fontSize: 14,
                                            ),
                                            children: <TextSpan>[
                                              TextSpan(
                                                text: (rod.toY).toStringAsFixed(
                                                  1,
                                                ),
                                                style: const TextStyle(
                                                  color: AppTheme.primary,
                                                  fontSize: 14,
                                                  fontWeight: FontWeight.w500,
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
                                          color: _getChartColor(
                                            _selectedChartFields.indexOf(
                                              fieldId,
                                            ),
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
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: AppTheme.primary.withOpacity(0.1),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Text(
                  'Today',
                  style: TextStyle(
                    color: AppTheme.primary,
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 24),

          // Dynamic Form
          ...dataPoints.map((dp) => _buildInput(dp)).toList(),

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
              backgroundColor: AppTheme.primary,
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
