import 'dart:io';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:intl/intl.dart';
import 'package:share_plus/share_plus.dart';
import 'package:gal/gal.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';
import '../models/models.dart';
import '../providers/app_state.dart';
import '../utils/theme.dart';
import '../services/purchases_service.dart';
import '../utils/error_mapper.dart';
import '../widgets/flexi_error_ui.dart';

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
                        final bool? confirm = await showDialog<bool>(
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
                                            child: _buildValueWidget(fieldValue, field, isDark),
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

  Widget _buildValueWidget(dynamic fieldValue, TrackerField field, bool isDark) {
    if (field.type == TrackerFieldType.photo) {
      return _buildImageThumbnail(fieldValue.toString());
    }
    return Text(
      _formatValue(fieldValue, field),
      style: TextStyle(
        fontSize: 13,
        fontWeight: _sortField == field.id
            ? FontWeight.bold
            : FontWeight.normal,
        color: isDark ? Colors.white : Colors.black87,
      ),
    );
  }

  Widget _buildImageThumbnail(String path) {
    final colors = Theme.of(context).extension<AppThemeColors>()!;
    final isNetwork = path.startsWith('http://') || path.startsWith('https://');

    return GestureDetector(
      onTap: () => _openImagePreviewModal(path),
      child: Container(
        width: 50,
        height: 50,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(8),
          color: Colors.grey[900],
          border: Border.all(color: colors.primary.withValues(alpha: 0.3), width: 1.5),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.2),
              blurRadius: 4,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(6),
          child: isNetwork
              ? Image.network(
                  path,
                  fit: BoxFit.cover,
                  errorBuilder: (context, error, stackTrace) =>
                      const Icon(Icons.broken_image, size: 20, color: Colors.grey),
                  loadingBuilder: (context, child, loadingProgress) {
                    if (loadingProgress == null) return child;
                    return const Center(
                      child: SizedBox(
                        width: 15,
                        height: 15,
                        child: CircularProgressIndicator(strokeWidth: 1.5),
                      ),
                    );
                  },
                )
              : Image.file(
                  File(path),
                  fit: BoxFit.cover,
                  errorBuilder: (context, error, stackTrace) =>
                      const Icon(Icons.broken_image, size: 20, color: Colors.grey),
                ),
        ),
      ),
    );
  }

  void _openImagePreviewModal(String path) {
    final colors = Theme.of(context).extension<AppThemeColors>()!;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final appState = Provider.of<AppState>(context, listen: false);
    final isNetwork = path.startsWith('http://') || path.startsWith('https://');

    showDialog(
      context: context,
      barrierColor: Colors.black.withValues(alpha: 0.8),
      builder: (context) {
        return Dialog(
          backgroundColor: Colors.transparent,
          insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
          child: Align(
            alignment: Alignment.center,
            child: FractionallySizedBox(
              heightFactor: 0.67,
              child: Container(
                decoration: BoxDecoration(
                  color: isDark ? colors.surfaceContainerLow : Colors.white,
                  borderRadius: BorderRadius.circular(24),
                  boxShadow: colors.ambientShadow,
                ),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(24),
                  child: Column(
                    children: [
                      // Header
                      Padding(
                        padding: const EdgeInsets.all(16.0),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              'Photo Preview',
                              style: TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.bold,
                                color: colors.primary,
                              ),
                            ),
                            IconButton(
                              icon: const Icon(Icons.close),
                              onPressed: () => Navigator.pop(context),
                            ),
                          ],
                        ),
                      ),
                      
                      // Image Viewer
                      Expanded(
                        child: Container(
                          color: Colors.black.withValues(alpha: 0.05),
                          width: double.infinity,
                          child: InteractiveViewer(
                            minScale: 0.5,
                            maxScale: 3.0,
                            child: Center(
                              child: isNetwork
                                  ? Image.network(
                                      path,
                                      fit: BoxFit.contain,
                                      errorBuilder: (context, error, stackTrace) =>
                                          const Icon(Icons.broken_image, size: 48, color: Colors.grey),
                                    )
                                  : Image.file(
                                      File(path),
                                      fit: BoxFit.contain,
                                      errorBuilder: (context, error, stackTrace) =>
                                          const Icon(Icons.broken_image, size: 48, color: Colors.grey),
                                    ),
                            ),
                          ),
                        ),
                      ),

                      // Actions panel
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 8.0),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                          children: [
                            ElevatedButton.icon(
                              style: ElevatedButton.styleFrom(
                                backgroundColor: colors.primary.withValues(alpha: 0.1),
                                foregroundColor: colors.primary,
                                elevation: 0,
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(12),
                                ),
                              ),
                              onPressed: () {
                                Navigator.pop(context);
                                _sharePhoto(path);
                              },
                              icon: const Icon(Icons.share),
                              label: const Text('Share'),
                            ),
                            ElevatedButton.icon(
                              style: ElevatedButton.styleFrom(
                                backgroundColor: colors.primary.withValues(alpha: 0.1),
                                foregroundColor: colors.primary,
                                elevation: 0,
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(12),
                                ),
                              ),
                              onPressed: () {
                                Navigator.pop(context);
                                _saveToGallery(path);
                              },
                              icon: const Icon(Icons.save_alt),
                              label: const Text('Save'),
                            ),
                          ],
                        ),
                      ),

                      const Divider(height: 1),

                      // FlexiCloud Backup Status
                      Container(
                        color: isDark ? Colors.grey[900]?.withValues(alpha: 0.5) : Colors.grey[50]?.withValues(alpha: 0.5),
                        padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 12.0),
                        child: Row(
                          children: [
                            Icon(
                              isNetwork ? Icons.cloud_done : Icons.cloud_off,
                              color: isNetwork ? Colors.green : Colors.grey,
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Text(
                                    isNetwork ? 'FlexiCloud Backup: Active' : 'FlexiCloud Backup: Inactive',
                                    style: const TextStyle(
                                      fontWeight: FontWeight.bold,
                                      fontSize: 12,
                                    ),
                                  ),
                                  Text(
                                    isNetwork 
                                        ? 'Your photo is securely saved in the cloud.'
                                        : 'Photos are stored locally on this device.',
                                    style: TextStyle(
                                      fontSize: 10,
                                      color: isDark ? Colors.grey[400] : Colors.grey[600],
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            if (!appState.isPro)
                              TextButton.icon(
                                style: TextButton.styleFrom(
                                  foregroundColor: colors.primary,
                                  textStyle: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold),
                                ),
                                onPressed: () {
                                  Navigator.pop(context);
                                  _showProPaywall(context);
                                },
                                icon: const Icon(Icons.upgrade, size: 16),
                                label: const Text('Upgrade'),
                              ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  Future<void> _sharePhoto(String path) async {
    try {
      final isNetwork = path.startsWith('http://') || path.startsWith('https://');
      if (isNetwork) {
        await Share.share(path, subject: 'My Tracker Photo');
      } else {
        await Share.shareXFiles([XFile(path)], text: 'My Tracker Photo');
      }
    } catch (e) {
      if (mounted) {
        FlexiUI.showErrorSnackBar(
          context,
          message: 'Failed to share: ${ErrorMapper.map(e)}',
        );
      }
    }
  }

  Future<void> _saveToGallery(String path) async {
    try {
      final isNetwork = path.startsWith('http://') || path.startsWith('https://');
      String localPath = path;

      if (isNetwork) {
        showDialog(
          context: context,
          barrierDismissible: false,
          builder: (context) => const Center(child: CircularProgressIndicator()),
        );
        
        final response = await http.get(Uri.parse(path));
        if (mounted) {
          Navigator.pop(context); // Close loading dialog
        }
        
        if (response.statusCode == 200) {
          final tempDir = await getTemporaryDirectory();
          final tempFile = File('${tempDir.path}/temp_download_${DateTime.now().millisecondsSinceEpoch}.jpg');
          await tempFile.writeAsBytes(response.bodyBytes);
          localPath = tempFile.path;
        } else {
          throw Exception('Failed to download image from cloud');
        }
      }

      final hasAccess = await Gal.hasAccess();
      if (!hasAccess) {
        final granted = await Gal.requestAccess();
        if (!granted) {
          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(content: Text('Gallery permission is required to save photos.')),
            );
          }
          return;
        }
      }

      await Gal.putImage(localPath);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Photo saved to gallery successfully!')),
        );
      }
    } catch (e) {
      if (mounted) {
        FlexiUI.showErrorSnackBar(
          context,
          message: 'Failed to save photo: ${ErrorMapper.map(e)}',
        );
      }
    }
  }

  void _showProPaywall(BuildContext context) {
    attemptProAction(context, () {});
  }
}
