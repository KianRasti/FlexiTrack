import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../models/models.dart';
import '../providers/app_state.dart';
import '../services/database_service.dart';
import '../utils/theme.dart';
import 'package:flutter/services.dart';
import '../services/purchases_service.dart';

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
    final fields = widget.tracker?.fields ?? [];
    schema = {
      'tracker_name': widget.tracker?.name ?? 'New Tracker',
      'description': widget.tracker?.description ?? '',
      'data_points': fields.map((f) => f.toMap()).toList(),
    };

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
        'type': 'number',
      });
    });
  }

  void _removeField(int index) {
    setState(() {
      _dataPoints.removeAt(index);
    });
  }

  void _handleReorder(int oldIndex, int newIndex) {
    setState(() {
      if (oldIndex < newIndex) {
        newIndex -= 1;
      }
      final movedField = _dataPoints.removeAt(oldIndex);
      _dataPoints.insert(newIndex, movedField);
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
      fields: _dataPoints.map((dp) => TrackerField.fromMap(dp as Map<String, dynamic>)).toList(),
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
    final colors = Theme.of(context).extension<AppThemeColors>()!;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Scaffold(
      backgroundColor: isDark
          ? colors.background
          : colors.background,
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
                  icon: Icon(Icons.check, color: colors.primary),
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
                    ? colors.surfaceContainerLowest
                    : colors.surfaceContainerLowest,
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
                    ? colors.surfaceContainerLowest
                    : colors.surfaceContainerLowest,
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
            ReorderableListView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: _dataPoints.length,
              onReorderStart: (int index) {
                HapticFeedback.heavyImpact();
              },
              onReorder: (oldIndex, newIndex) {
                HapticFeedback.mediumImpact();
                _handleReorder(oldIndex, newIndex);
              },
              itemBuilder: (context, idx) {
                Map<String, dynamic> dp = Map<String, dynamic>.from(_dataPoints[idx]);
                final String fieldId = dp['id']?.toString() ?? 'field_$idx';

                return Container(
                  key: ValueKey(fieldId),
                  margin: const EdgeInsets.only(bottom: 16),
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: isDark ? colors.surfaceContainerLowest : colors.surfaceContainerLowest,
                    borderRadius: BorderRadius.circular(16),
                    border: isDark ? Border.all(color: Colors.grey[800]!) : null,
                    boxShadow: isDark ? [] : colors.ambientShadow,
                  ),
                  child: Column(
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Row(
                            children: [
                              const Icon(Icons.drag_handle, color: Colors.grey),
                              const SizedBox(width: 8),
                              Text(
                                'Field ${idx + 1}',
                                style: TextStyle(
                                  fontWeight: FontWeight.bold,
                                  color: colors.primary,
                                ),
                              ),
                            ],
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
                        value: dp['type']?.toString() ?? (dp['data_type']?.toString() ?? 'number'),
                        decoration: const InputDecoration(labelText: 'Data Type'),
                        items: const [
                          DropdownMenuItem(
                            value: 'number',
                            child: Text('Number (Input)'),
                          ),
                          DropdownMenuItem(value: 'text', child: Text('Text (Input)')),
                          DropdownMenuItem(
                            value: 'boolean',
                            child: Text('Boolean (Checkbox)'),
                          ),
                          DropdownMenuItem(
                            value: 'datetime',
                            child: Text('Date & Time'),
                          ),
                          DropdownMenuItem(
                            value: 'list',
                            child: Text('Select (Dropdown)'),
                          ),
                          DropdownMenuItem(
                            value: 'slider',
                            child: Text('Slider (Scale)'),
                          ),
                          DropdownMenuItem(
                            value: 'duration',
                            child: Text('Duration (Timer)'),
                          ),
                          DropdownMenuItem(
                            value: 'photo',
                            child: Text('Photo (Camera)'),
                          ),
                          DropdownMenuItem(
                            value: 'location',
                            child: Text('Location (GPS)'),
                          ),
                        ],
                        onChanged: (val) {
                          setState(() {
                            _dataPoints[idx]['type'] = val;
                            // Remove legacy key if it exists
                            _dataPoints[idx].remove('data_type');
                          });
                        },
                      ),
                      if (dp['type'] == 'number' || dp['data_type'] == 'number') ...[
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
                      if (dp['type'] == 'list' || dp['data_type'] == 'select' || dp['data_type'] == 'list') ...[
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
                      if (dp['type'] == 'photo' || dp['data_type'] == 'photo') ...[
                        const SizedBox(height: 16),
                        SwitchListTile(
                          title: const Text('FlexiCloud Backup (Pro)'),
                          subtitle: const Text('Back up your photos securely to the cloud'),
                          value: dp['cloud_backup_enabled'] == 1 || dp['cloud_backup_enabled'] == true,
                          activeThumbColor: colors.primary,
                          onChanged: (val) {
                            final appState = Provider.of<AppState>(context, listen: false);
                            if (!appState.isPro) {
                              _showProPaywall(context);
                            } else {
                              setState(() {
                                _dataPoints[idx]['cloud_backup_enabled'] = val;
                              });
                            }
                          },
                        ),
                      ],
                    ],
                  ),
                );
              },
            ),
            const SizedBox(height: 64),
          ],
        ),
      ),
    );
  }

  void _showProPaywall(BuildContext context) {
    attemptProAction(context, () {});
  }
}
