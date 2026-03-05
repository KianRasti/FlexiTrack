import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../models/models.dart';
import '../providers/app_state.dart';
import '../services/database_service.dart';
import '../utils/theme.dart';

class SchemaEditorScreen extends StatefulWidget {
  final Tracker? tracker;
  final String? initialSchema;

  const SchemaEditorScreen({Key? key, this.tracker, this.initialSchema})
    : super(key: key);

  @override
  State<SchemaEditorScreen> createState() => _SchemaEditorScreenState();
}

class _SchemaEditorScreenState extends State<SchemaEditorScreen> {
  late Map<String, dynamic> schema;
  bool _saving = false;

  final TextEditingController _nameController = TextEditingController();
  final TextEditingController _descController = TextEditingController();

  List<dynamic> _dataPoints = [];

  @override
  void initState() {
    super.initState();
    try {
      final sourceSchemaStr =
          widget.tracker?.schema ?? widget.initialSchema ?? '{}';
      schema = jsonDecode(sourceSchemaStr);
    } catch (e) {
      final sourceSchemaStr =
          widget.tracker?.schema ?? widget.initialSchema ?? '{}';
      String sanitized = sourceSchemaStr.replaceAll("'", '"');
      try {
        schema = jsonDecode(sanitized);
      } catch (e2) {
        schema = {
          'tracker_name': widget.tracker?.name ?? 'New Tracker',
          'description': widget.tracker?.description ?? '',
          'data_points': [],
        };
      }
    }

    _nameController.text =
        schema['tracker_name']?.toString() ?? widget.tracker?.name ?? '';
    _descController.text =
        schema['description']?.toString() ?? widget.tracker?.description ?? '';
    if (schema['data_points'] != null) {
      _dataPoints = List.from(schema['data_points']);
    }
  }

  void _addField() {
    setState(() {
      _dataPoints.add({
        'id': 'field_\${DateTime.now().millisecondsSinceEpoch}',
        'label': 'New Field',
        'data_type': 'number',
      });
    });
  }

  void _removeField(int index) {
    setState(() {
      _dataPoints.removeAt(index);
    });
  }

  Future<void> _saveSchema() async {
    setState(() => _saving = true);
    schema['tracker_name'] = _nameController.text;
    schema['description'] = _descController.text;
    schema['data_points'] = _dataPoints;

    final updatedSchemaStr = jsonEncode(schema);

    if (widget.tracker == null) {
      setState(() => _saving = false);
      if (!mounted) return;
      Navigator.pop(context, updatedSchemaStr);
      return;
    }

    final updatedTracker = Tracker(
      id: widget.tracker!.id,
      name: _nameController.text,
      description: _descController.text,
      schema: updatedSchemaStr,
      notificationRoutine: widget.tracker!.notificationRoutine,
      notificationsEnabled: widget.tracker!.notificationsEnabled,
      categoryId: widget.tracker!.categoryId,
      pinned: widget.tracker!.pinned,
      createdAt: widget.tracker!.createdAt,
    );

    await DatabaseService.instance.updateTracker(updatedTracker);
    if (!mounted) return;
    await Provider.of<AppState>(context, listen: false).fetchData();

    setState(() => _saving = false);
    if (!mounted) return;
    Navigator.pop(context, true); // Return true to indicate changed
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Scaffold(
      backgroundColor: isDark
          ? AppTheme.backgroundDark
          : AppTheme.backgroundLight,
      appBar: AppBar(
        title: const Text('Edit Tracker Schema'),
        backgroundColor: Colors.transparent,
        elevation: 0,
        actions: [
          _saving
              ? const Center(
                  child: Padding(
                    padding: EdgeInsets.only(right: 16.0),
                    child: SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
                  ),
                )
              : IconButton(
                  icon: const Icon(Icons.check, color: AppTheme.primary),
                  onPressed: _saveSchema,
                ),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'General Info',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 16),
            TextField(
              controller: _nameController,
              decoration: InputDecoration(
                labelText: 'Tracker Name',
                filled: true,
                fillColor: isDark
                    ? AppTheme.surfaceDark
                    : AppTheme.surfaceLight,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: BorderSide.none,
                ),
              ),
            ),
            const SizedBox(height: 16),
            TextField(
              controller: _descController,
              maxLines: 2,
              decoration: InputDecoration(
                labelText: 'Description',
                filled: true,
                fillColor: isDark
                    ? AppTheme.surfaceDark
                    : AppTheme.surfaceLight,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: BorderSide.none,
                ),
              ),
            ),
            const SizedBox(height: 32),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text(
                  'Data Points',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                ),
                TextButton.icon(
                  onPressed: _addField,
                  icon: const Icon(Icons.add),
                  label: const Text('Add Field'),
                ),
              ],
            ),
            const SizedBox(height: 16),
            ..._dataPoints.asMap().entries.map((entry) {
              int idx = entry.key;
              Map<String, dynamic> dp = Map<String, dynamic>.from(entry.value);

              return Container(
                margin: const EdgeInsets.only(bottom: 16),
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: isDark ? AppTheme.surfaceDark : AppTheme.surfaceLight,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(
                    color: isDark ? Colors.grey[800]! : Colors.grey[300]!,
                  ),
                ),
                child: Column(
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          'Field ${idx + 1}',
                          style: TextStyle(
                            fontWeight: FontWeight.bold,
                            color: AppTheme.primary,
                          ),
                        ),
                        IconButton(
                          icon: const Icon(
                            Icons.delete_outline,
                            color: Colors.red,
                          ),
                          onPressed: () => _removeField(idx),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    TextField(
                      controller: TextEditingController(
                        text: dp['label']?.toString(),
                      ),
                      decoration: const InputDecoration(
                        labelText: 'Label (e.g. Weight)',
                      ),
                      onChanged: (val) {
                        _dataPoints[idx]['label'] = val;
                      },
                    ),
                    const SizedBox(height: 16),
                    DropdownButtonFormField<String>(
                      value: dp['data_type']?.toString() ?? 'number',
                      decoration: const InputDecoration(labelText: 'Data Type'),
                      items: const [
                        DropdownMenuItem(
                          value: 'number',
                          child: Text('Number'),
                        ),
                        DropdownMenuItem(value: 'text', child: Text('Text')),
                        DropdownMenuItem(
                          value: 'boolean',
                          child: Text('Boolean (Checkbox)'),
                        ),
                        DropdownMenuItem(
                          value: 'datetime',
                          child: Text('Date & Time'),
                        ),
                        DropdownMenuItem(
                          value: 'select',
                          child: Text('Select (Dropdown)'),
                        ),
                      ],
                      onChanged: (val) {
                        setState(() {
                          _dataPoints[idx]['data_type'] = val;
                        });
                      },
                    ),
                    if (dp['data_type'] == 'number') ...[
                      const SizedBox(height: 16),
                      TextField(
                        controller: TextEditingController(
                          text: dp['unit']?.toString(),
                        ),
                        decoration: const InputDecoration(
                          labelText: 'Unit (optional, e.g. kg, lbs, oz)',
                        ),
                        onChanged: (val) {
                          _dataPoints[idx]['unit'] = val;
                        },
                      ),
                    ],
                    if (dp['data_type'] == 'select') ...[
                      const SizedBox(height: 16),
                      TextField(
                        controller: TextEditingController(
                          text: (dp['options'] as List?)?.join(', ') ?? '',
                        ),
                        decoration: const InputDecoration(
                          labelText: 'Options (comma separated)',
                          hintText: 'Happy, Sad, Angry',
                        ),
                        onChanged: (val) {
                          _dataPoints[idx]['options'] = val
                              .split(',')
                              .map((e) => e.trim())
                              .where((e) => e.isNotEmpty)
                              .toList();
                        },
                      ),
                    ],
                  ],
                ),
              );
            }).toList(),
            const SizedBox(height: 64),
          ],
        ),
      ),
    );
  }
}
