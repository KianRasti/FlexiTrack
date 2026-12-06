import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../models/models.dart';
import '../providers/app_state.dart';
import '../services/database_service.dart';
import '../utils/theme.dart';
import 'package:flutter/services.dart';
import '../services/purchases_service.dart';
import '../widgets/create_category_bottom_sheet.dart';

class SchemaEditorScreen extends StatefulWidget {
  final Tracker? tracker;
  final String? initialSchema;

  const SchemaEditorScreen({super.key, this.tracker, this.initialSchema});

  @override
  State<SchemaEditorScreen> createState() => _SchemaEditorScreenState();
}

class _SchemaEditorScreenState extends State<SchemaEditorScreen> {
  late Map<String, dynamic> schema;
  bool _saving = false;

  final TextEditingController _nameController = TextEditingController();
  final TextEditingController _descController = TextEditingController();

  List<dynamic> _dataPoints = [];
  String? _selectedCategory;

  @override
  void initState() {
    super.initState();
    if (widget.initialSchema != null) {
      try {
        final parsed = jsonDecode(widget.initialSchema!) as Map<String, dynamic>;
        final rawData = parsed['data_points'] ?? parsed['schema'] ?? [];
        final List<dynamic> rawFields = rawData is List ? rawData : [];
        schema = {
          'tracker_name': (parsed['tracker_name'] ?? parsed['title'] ?? 'New Tracker').toString(),
          'description': (parsed['description'] ?? '').toString(),
          'data_points': rawFields,
        };
      } catch (e) {
        schema = {
          'tracker_name': 'New Tracker',
          'description': '',
          'data_points': [],
        };
      }
      _selectedCategory = null;
    } else {
      final fields = widget.tracker?.fields ?? [];
      _selectedCategory = widget.tracker?.categoryId;
      schema = {
        'tracker_name': widget.tracker?.name ?? 'New Tracker',
        'description': widget.tracker?.description ?? '',
        'data_points': fields.map((f) => f.toMap()).toList(),
      };
    }

    _nameController.text = schema['tracker_name']?.toString() ?? '';
    _descController.text = schema['description']?.toString() ?? '';

    if (schema['data_points'] != null) {
      _dataPoints = List.from(schema['data_points']);
      final Set<String> seenIds = {};
      for (int i = 0; i < _dataPoints.length; i++) {
        final Map<String, dynamic> dp = Map<String, dynamic>.from(_dataPoints[i]);
        String fieldId = dp['id']?.toString() ?? '';
        if (fieldId.isEmpty || seenIds.contains(fieldId)) {
          fieldId = 'field_${i}_${DateTime.now().millisecondsSinceEpoch}';
          dp['id'] = fieldId;
        }
        dp['label'] = (dp['label'] ?? dp['name'] ?? dp['title'] ?? 'Field ${i + 1}').toString();
        _dataPoints[i] = dp;
        seenIds.add(fieldId);
      }
    }
  }

  void _addField() {
    setState(() {
      _dataPoints.insert(0, {
        'id': 'field_${DateTime.now().millisecondsSinceEpoch}_${_dataPoints.length}',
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
      categoryId: _selectedCategory,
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
    final appState = Provider.of<AppState>(context);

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
            if (widget.tracker != null) ...[
              const SizedBox(height: 24),
              Text(
                'CATEGORY',
                style: TextStyle(
                  fontSize: 10,
                  fontWeight: FontWeight.bold,
                  letterSpacing: 1.2,
                  color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.6),
                ),
              ),
              const SizedBox(height: 8),
              SizedBox(
                height: 48,
                child: ListView(
                  scrollDirection: Axis.horizontal,
                  children: [
                    ChoiceChip(
                      label: const Text('Uncategorized'),
                      selected: _selectedCategory == null,
                      onSelected: (selected) {
                        if (selected) {
                          setState(() => _selectedCategory = null);
                        }
                      },
                      avatar: const Icon(Icons.category, size: 16),
                      selectedColor: colors.primary,
                      labelStyle: TextStyle(
                        color: _selectedCategory == null ? Colors.white : null,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(20),
                      ),
                    ),
                    const SizedBox(width: 8),
                    ...appState.categories.map((c) {
                      final catColor = _parseColor(c.color);
                      final catIcon = _getCategoryIcon(c.icon);
                      final isSelected = _selectedCategory == c.id;
                      return Padding(
                        padding: const EdgeInsets.only(right: 8.0),
                        child: ChoiceChip(
                          label: Text(c.name),
                          selected: isSelected,
                          onSelected: (selected) {
                            if (selected) {
                              setState(() => _selectedCategory = c.id);
                            }
                          },
                          avatar: Icon(
                            catIcon,
                            size: 16,
                            color: isSelected ? Colors.white : catColor,
                          ),
                          selectedColor: catColor,
                          labelStyle: TextStyle(
                            color: isSelected ? Colors.white : null,
                          ),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(20),
                          ),
                        ),
                      );
                    }),
                    ActionChip(
                      avatar: const Icon(Icons.add, size: 16),
                      label: const Text('Custom'),
                      onPressed: _showCreateCategoryBottomSheet,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(20),
                      ),
                    ),
                  ],
                ),
              ),
            ],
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
              // ignore: deprecated_member_use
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
                          text: (dp['label'] ?? dp['name'] ?? dp['title'] ?? '').toString(),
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
                        initialValue: dp['type']?.toString() ?? (dp['data_type']?.toString() ?? 'number'),
                        decoration: const InputDecoration(labelText: 'Data Type'),
                        items: const [
                          // ── Pro ─────────────────────────────────────────
                          DropdownMenuItem(
                            value: 'photo',
                            child: Text('⭐ Photo (Camera)'),
                          ),
                          DropdownMenuItem(
                            value: 'location',
                            child: Text('⭐ Location (GPS)'),
                          ),
                          // ── Standard ─────────────────────────────────────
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

  void _showCreateCategoryBottomSheet() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) => const CreateCategoryBottomSheet(),
    ).then((newCategory) {
      if (newCategory != null && newCategory is Category) {
        setState(() {
          _selectedCategory = newCategory.id;
        });
      }
    });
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
}
