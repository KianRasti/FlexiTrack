import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:intl/intl.dart';
import '../models/models.dart';
import '../providers/app_state.dart';
import '../utils/theme.dart';

class LogHistoryScreen extends StatefulWidget {
  final Tracker tracker;

  const LogHistoryScreen({Key? key, required this.tracker}) : super(key: key);

  @override
  State<LogHistoryScreen> createState() => _LogHistoryScreenState();
}

class _LogHistoryScreenState extends State<LogHistoryScreen> {
  String? _sortField;
  bool _ascending = false;
  List<Entry> _entries = [];
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _loadEntries();
  }

  Future<void> _loadEntries() async {
    setState(() => _isLoading = true);
    final appState = Provider.of<AppState>(context, listen: false);

    List<Entry> fetchedEntries;
    if (_sortField == null) {
      // Default: show all entries for this tracker, sorted by date (handled by query usually or we sort locally)
      // Actually, let's use the new getEntriesSorted if we want custom sorting.
      // For default date sorting, we can just use getEntries if it exists or use getEntriesSorted with 'created_at' if supported.
      // But 'created_at' is a top level column, not in JSON.
      // Let's assume for now if _sortField is null, we want created_at DESC.
      fetchedEntries = await appState.getEntries(widget.tracker.id);
    } else {
      fetchedEntries = await appState.getEntriesSorted(
        trackerId: widget.tracker.id,
        fieldId: _sortField!,
        ascending: _ascending,
      );
    }

    if (mounted) {
      setState(() {
        _entries = fetchedEntries;
        _isLoading = false;
      });
    }
  }

  void _showSortDialog() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) {
        final colors = Theme.of(context).extension<AppThemeColors>()!;
        final isDark = Theme.of(context).brightness == Brightness.dark;

        return ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.of(context).size.height * 0.8,
          ),
          child: Container(
            decoration: BoxDecoration(
              color: isDark ? colors.surfaceContainerLow : Colors.white,
              borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const SizedBox(height: 12),
                Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: Colors.grey[400],
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
                const Padding(
                  padding: EdgeInsets.all(20),
                  child: Text(
                    'Sort Entries By',
                    style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                  ),
                ),
                Flexible(
                  child: SingleChildScrollView(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        ListTile(
                          leading: const Icon(Icons.calendar_today),
                          title: const Text('Date (Default)'),
                          trailing: _sortField == null ? Icon(Icons.check, color: colors.primary) : null,
                          onTap: () {
                            setState(() {
                              _sortField = null;
                              _ascending = false;
                            });
                            Navigator.pop(context);
                            _loadEntries();
                          },
                        ),
                        ...widget.tracker.fields.map((field) {
                          final isSelected = _sortField == field.id;
                          return ListTile(
                            leading: Icon(field.type == TrackerFieldType.number
                                ? Icons.numbers
                                : field.type == TrackerFieldType.duration
                                    ? Icons.timer
                                    : Icons.text_fields),
                            title: Text(field.label),
                            trailing: isSelected
                                ? Icon(
                                    _ascending ? Icons.arrow_upward : Icons.arrow_downward,
                                    color: colors.primary,
                                  )
                                : null,
                            onTap: () {
                              if (isSelected) {
                                setState(() => _ascending = !_ascending);
                              } else {
                                setState(() {
                                  _sortField = field.id;
                                  _ascending = false;
                                });
                              }
                              Navigator.pop(context);
                              _loadEntries();
                            },
                          );
                        }),
                        const SizedBox(height: 20),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).extension<AppThemeColors>()!;
    final appState = Provider.of<AppState>(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Scaffold(
      appBar: AppBar(
        title: Text(
          '${widget.tracker.name} History',
          style: const TextStyle(fontSize: 18),
        ),
        actions: [
          IconButton(
            icon: Icon(_sortField == null ? Icons.sort : Icons.filter_list_alt),
            onPressed: _showSortDialog,
            tooltip: 'Sort Entries',
          ),
        ],
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : _entries.isEmpty
              ? Center(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(
                        Icons.history,
                        size: 64,
                        color: isDark ? Colors.grey[800] : Colors.grey[200],
                      ),
                      const SizedBox(height: 16),
                      Text(
                        'No entries found.',
                        style: TextStyle(
                          color: isDark ? Colors.grey[400] : Colors.grey[600],
                        ),
                      ),
                    ],
                  ),
                )
              : ListView.separated(
                  padding: const EdgeInsets.all(16),
                  itemCount: _entries.length,
                  separatorBuilder: (context, index) => const SizedBox(height: 8),
                  itemBuilder: (context, index) {
                    final entry = _entries[index];
                    final Map<String, dynamic> data = entry.values;

                    // Count non-null fields for the subtitle preview
                    final nonNullFields = widget.tracker.fields
                        .where((f) => data[f.id] != null)
                        .toList();

                    return Dismissible(
                      key: Key(entry.id),
                      direction: DismissDirection.endToStart,
                      background: Container(
                        padding: const EdgeInsets.only(right: 20),
                        alignment: Alignment.centerRight,
                        decoration: BoxDecoration(
                          color: Colors.red,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: const Icon(Icons.delete, color: Colors.white),
                      ),
                      confirmDismiss: (direction) async {
                        bool confirm = await showDialog(
                          context: context,
                          builder: (ctx) => AlertDialog(
                            title: const Text('Delete Entry?'),
                            content: const Text(
                              'This entry will be permanently deleted.',
                            ),
                            actions: [
                              TextButton(
                                onPressed: () => Navigator.pop(ctx, false),
                                child: const Text('Cancel'),
                              ),
                              TextButton(
                                onPressed: () => Navigator.pop(ctx, true),
                                child: const Text(
                                  'Delete',
                                  style: TextStyle(color: Colors.red),
                                ),
                              ),
                            ],
                          ),
                        );
                        if (confirm == true) {
                          await appState.deleteEntry(entry.id);
                          setState(() {
                            _entries.removeAt(index);
                          });
                          return true;
                        }
                        return false;
                      },
                      child: Card(
                        elevation: 0,
                        color: colors.surfaceContainerLowest,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                          side: BorderSide(
                            color: isDark ? Colors.grey[800]! : Colors.grey[200]!,
                          ),
                        ),
                        child: ExpansionTile(
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                          collapsedShape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                          tilePadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                          title: Text(
                            DateFormat('EEE, MMM d • h:mm a').format(entry.createdAt),
                            style: TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.bold,
                              color: colors.primary,
                            ),
                          ),
                          subtitle: Text(
                            '${nonNullFields.length} field${nonNullFields.length == 1 ? '' : 's'} logged',
                            style: TextStyle(
                              fontSize: 12,
                              color: isDark ? Colors.grey[500] : Colors.grey[500],
                            ),
                          ),
                          trailing: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              if (_sortField != null && data.containsKey(_sortField))
                                Container(
                                  margin: const EdgeInsets.only(right: 4),
                                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                  decoration: BoxDecoration(
                                    color: colors.primary.withValues(alpha: 0.1),
                                    borderRadius: BorderRadius.circular(6),
                                  ),
                                  child: Text(
                                    'Sorted',
                                    style: TextStyle(
                                      fontSize: 10,
                                      color: colors.primary,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                ),
                              const Icon(Icons.expand_more),
                            ],
                          ),
                          children: [
                            Padding(
                              padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  const Divider(height: 1),
                                  const SizedBox(height: 12),
                                  ...widget.tracker.fields.map((field) {
                                    final fieldValue = data[field.id];
                                    if (fieldValue == null) return const SizedBox.shrink();
                                    return Padding(
                                      padding: const EdgeInsets.only(bottom: 8.0),
                                      child: Row(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          Expanded(
                                            flex: 2,
                                            child: Text(
                                              '${field.label}:',
                                              style: TextStyle(
                                                fontWeight: FontWeight.w600,
                                                fontSize: 13,
                                                color: isDark ? Colors.grey[400] : Colors.grey[600],
                                              ),
                                            ),
                                          ),
                                          Expanded(
                                            flex: 3,
                                            child: Text(
                                              _formatValue(fieldValue, field),
                                              style: TextStyle(
                                                fontSize: 13,
                                                fontWeight: _sortField == field.id
                                                    ? FontWeight.bold
                                                    : FontWeight.normal,
                                                color: isDark ? Colors.white : Colors.black87,
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                                    );
                                  }),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
    );
  }

  String _formatValue(dynamic value, TrackerField field) {
    if (value == null) return '-';
    if (field.type == TrackerFieldType.boolean) {
      return (value as bool) ? 'Yes' : 'No';
    }
    if (field.type == TrackerFieldType.duration) {
      final seconds = int.tryParse(value.toString()) ?? 0;
      final duration = Duration(seconds: seconds);
      final hours = duration.inHours;
      final minutes = duration.inMinutes.remainder(60);
      final secs = duration.inSeconds.remainder(60);
      
      if (hours > 0) {
        return '${hours}h ${minutes}m ${secs}s';
      } else if (minutes > 0) {
        return '${minutes}m ${secs}s';
      } else {
        return '${secs}s';
      }
    }
    return value.toString();
  }
}
