import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:flutter_markdown/flutter_markdown.dart';
import 'package:intl/intl.dart';
import '../providers/app_state.dart';
import '../utils/theme.dart';
import '../models/models.dart';
import '../utils/string_utils.dart';
import '../services/analysis_file_service.dart';

void showAnalysisHistoryModal({
  required BuildContext context,
  required ValueChanged<TrackerAnalysis> onSelect,
}) {
  showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (ctx) => _AnalysisHistoryModal(onSelect: onSelect),
  );
}

class _AnalysisHistoryModal extends StatefulWidget {
  final ValueChanged<TrackerAnalysis> onSelect;
  const _AnalysisHistoryModal({required this.onSelect});

  @override
  State<_AnalysisHistoryModal> createState() => _AnalysisHistoryModalState();
}

class _AnalysisHistoryModalState extends State<_AnalysisHistoryModal> {
  int _activeTab = 0; // 0: Reports, 1: Device Files
  List<File> _deviceFiles = [];
  String _storagePath = '';
  bool _loadingFiles = false;

  @override
  void initState() {
    super.initState();
    _loadDeviceFiles();
  }

  Future<void> _loadDeviceFiles() async {
    setState(() => _loadingFiles = true);
    try {
      final dir = await AnalysisFileService.getStorageDirectory();
      final files = await AnalysisFileService.getSavedFiles();
      if (mounted) {
        setState(() {
          _storagePath = dir.path;
          _deviceFiles = files;
          _loadingFiles = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _loadingFiles = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).extension<AppThemeColors>()!;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final appState = context.watch<AppState>();
    final history = appState.overallAnalyses;

    return Container(
      height: MediaQuery.of(context).size.height * 0.88,
      padding: const EdgeInsets.only(top: 16),
      decoration: BoxDecoration(
        color: isDark ? colors.surfaceContainerLowest : Colors.white,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
      ),
      child: Column(
        children: [
          // Drag handle
          Container(
            width: 40,
            height: 4,
            decoration: BoxDecoration(
              color: Colors.grey[400],
              borderRadius: BorderRadius.circular(2),
            ),
          ),
          const SizedBox(height: 16),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text(
                  'Saved AI Analyses & Files',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                ),
                IconButton(
                  icon: const Icon(Icons.close_rounded),
                  onPressed: () => Navigator.pop(context),
                ),
              ],
            ),
          ),
          const SizedBox(height: 8),

          // Tab Selector
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: Container(
              decoration: BoxDecoration(
                color: isDark ? colors.surfaceContainerLow : Colors.grey[200],
                borderRadius: BorderRadius.circular(12),
              ),
              padding: const EdgeInsets.all(4),
              child: Row(
                children: [
                  Expanded(
                    child: GestureDetector(
                      onTap: () => setState(() => _activeTab = 0),
                      child: Container(
                        padding: const EdgeInsets.symmetric(vertical: 8),
                        decoration: BoxDecoration(
                          color: _activeTab == 0 ? colors.primary : Colors.transparent,
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Center(
                          child: Text(
                            'Reports History (${history.length})',
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.bold,
                              color: _activeTab == 0 ? Colors.white : (isDark ? Colors.grey[400] : Colors.grey[700]),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                  Expanded(
                    child: GestureDetector(
                      onTap: () {
                        setState(() => _activeTab = 1);
                        _loadDeviceFiles();
                      },
                      child: Container(
                        padding: const EdgeInsets.symmetric(vertical: 8),
                        decoration: BoxDecoration(
                          color: _activeTab == 1 ? colors.primary : Colors.transparent,
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Center(
                          child: Text(
                            'Device Files (${_deviceFiles.length})',
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.bold,
                              color: _activeTab == 1 ? Colors.white : (isDark ? Colors.grey[400] : Colors.grey[700]),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 8),
          const Divider(height: 1),

          // Body Content
          Expanded(
            child: _activeTab == 0
                ? _buildReportsList(history, colors, isDark)
                : _buildDeviceFilesList(colors, isDark),
          ),
        ],
      ),
    );
  }

  Widget _buildReportsList(List<TrackerAnalysis> history, AppThemeColors colors, bool isDark) {
    if (history.isEmpty) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.history_rounded, size: 48, color: Colors.grey.withValues(alpha: 0.4)),
            const SizedBox(height: 12),
            const Text(
              'No past analyses found.',
              style: TextStyle(color: Colors.grey, fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 4),
            const Text(
              'Generate a Daily Report or Period Analysis to save it here.',
              style: TextStyle(color: Colors.grey, fontSize: 12),
            ),
          ],
        ),
      );
    }

    return ListView.builder(
      padding: const EdgeInsets.only(top: 8, bottom: 24),
      itemCount: history.length,
      itemBuilder: (context, index) {
        return _AnalysisHistoryCard(
          analysis: history[index],
          onSelect: widget.onSelect,
        );
      },
    );
  }

  Widget _buildDeviceFilesList(AppThemeColors colors, bool isDark) {
    if (_loadingFiles) {
      return const Center(child: CircularProgressIndicator());
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Path banner
        Container(
          width: double.infinity,
          margin: const EdgeInsets.all(16),
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: isDark ? colors.surfaceContainerLow : Colors.grey[100],
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: isDark ? Colors.grey[800]! : Colors.grey[300]!),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Icon(Icons.folder_open_rounded, size: 18, color: Colors.amber),
                  const SizedBox(width: 8),
                  const Text(
                    'Direct Device Folder',
                    style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12),
                  ),
                  const Spacer(),
                  IconButton(
                    icon: const Icon(Icons.copy_rounded, size: 16),
                    tooltip: 'Copy path to clipboard',
                    padding: EdgeInsets.zero,
                    constraints: const BoxConstraints(),
                    onPressed: () {
                      Clipboard.setData(ClipboardData(text: _storagePath));
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(content: Text('Folder path copied to clipboard!')),
                      );
                    },
                  ),
                ],
              ),
              const SizedBox(height: 4),
              SelectableText(
                _storagePath,
                style: TextStyle(
                  fontFamily: 'monospace',
                  fontSize: 11,
                  color: isDark ? Colors.grey[400] : Colors.grey[700],
                ),
              ),
            ],
          ),
        ),

        // Files list
        Expanded(
          child: _deviceFiles.isEmpty
              ? Center(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(Icons.insert_drive_file_outlined, size: 48, color: Colors.grey.withValues(alpha: 0.4)),
                      const SizedBox(height: 12),
                      const Text(
                        'No physical analysis files found on device.',
                        style: TextStyle(color: Colors.grey, fontWeight: FontWeight.w600),
                      ),
                    ],
                  ),
                )
              : ListView.separated(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                  itemCount: _deviceFiles.length,
                  separatorBuilder: (_, _) => const Divider(height: 1),
                  itemBuilder: (context, index) {
                    final file = _deviceFiles[index];
                    final fileName = file.path.split(Platform.pathSeparator).last;
                    final isMd = fileName.endsWith('.md');
                    final modified = file.lastModifiedSync();
                    final kb = (file.lengthSync() / 1024).toStringAsFixed(1);

                    return ListTile(
                      contentPadding: const EdgeInsets.symmetric(vertical: 4, horizontal: 8),
                      leading: Container(
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          color: (isMd ? Colors.blue : Colors.teal).withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Icon(
                          isMd ? Icons.description_rounded : Icons.code_rounded,
                          color: isMd ? Colors.blue : Colors.teal,
                          size: 20,
                        ),
                      ),
                      title: Text(
                        fileName,
                        style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      subtitle: Text(
                        '${DateFormat('MMM d, HH:mm').format(modified)} • $kb KB',
                        style: const TextStyle(fontSize: 11, color: Colors.grey),
                      ),
                      trailing: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          IconButton(
                            icon: const Icon(Icons.share_rounded, size: 18),
                            tooltip: 'Share / Export',
                            onPressed: () {
                              AnalysisFileService.shareFile(file);
                            },
                          ),
                          IconButton(
                            icon: const Icon(Icons.delete_outline, size: 18, color: Colors.redAccent),
                            tooltip: 'Delete file',
                            onPressed: () async {
                              try {
                                await file.delete();
                                _loadDeviceFiles();
                              } catch (_) {}
                            },
                          ),
                        ],
                      ),
                    );
                  },
                ),
        ),
      ],
    );
  }
}

class _AnalysisHistoryCard extends StatefulWidget {
  final TrackerAnalysis analysis;
  final ValueChanged<TrackerAnalysis> onSelect;

  const _AnalysisHistoryCard({
    required this.analysis,
    required this.onSelect,
  });

  @override
  State<_AnalysisHistoryCard> createState() => _AnalysisHistoryCardState();
}

class _AnalysisHistoryCardState extends State<_AnalysisHistoryCard> {
  bool _expanded = false;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).extension<AppThemeColors>()!;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final appState = Provider.of<AppState>(context, listen: false);

    Map<String, dynamic> data = {};
    try {
      data = jsonDecode(widget.analysis.analysisData);
    } catch (_) {}

    final isDaily = data['analysis_type'] == 'daily' || data.containsKey('daily_score');
    final dateStr = DateFormat('MMM d, y • h:mm a').format(widget.analysis.createdAt.toLocal());
    final tagLabel = isDaily ? '☀️ Daily Report' : '📈 ${data['time_range'] ?? '30d'} Trends';
    final summary = data['summary'] ?? 'No summary available.';

    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
      decoration: BoxDecoration(
        color: isDark ? colors.surfaceContainerLowest : Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: isDark ? Colors.grey[800]! : Colors.grey[200]!,
        ),
        boxShadow: isDark ? [] : [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.03),
            blurRadius: 8,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Header Tappable Area
          InkWell(
            borderRadius: BorderRadius.circular(16),
            onTap: () => setState(() => _expanded = !_expanded),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        dateStr,
                        style: TextStyle(
                          fontSize: 12,
                          color: isDark ? Colors.grey[400] : Colors.grey[500],
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                        decoration: BoxDecoration(
                          color: (isDaily ? Colors.amber : colors.primary).withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          tagLabel,
                          style: TextStyle(
                            color: isDaily ? Colors.amber[800] : colors.primary,
                            fontSize: 10,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                    ],
                  ),
                  if (isDaily && data['daily_score'] != null) ...[
                    const SizedBox(height: 6),
                    Row(
                      children: [
                        Text(
                          'Score: ${data['daily_score']}/100',
                          style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: Colors.green),
                        ),
                        if (data['score_label'] != null) ...[
                          const SizedBox(width: 6),
                          Text(
                            '• ${data['score_label']}',
                            style: TextStyle(fontSize: 12, color: isDark ? Colors.grey[400] : Colors.grey[600]),
                          ),
                        ],
                      ],
                    ),
                  ],
                  const SizedBox(height: 8),
                  Text(
                    summary,
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: isDark ? Colors.white : Colors.black87,
                      height: 1.3,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Align(
                    alignment: Alignment.centerRight,
                    child: Icon(
                      _expanded ? Icons.keyboard_arrow_up : Icons.keyboard_arrow_down,
                      color: Colors.grey,
                      size: 20,
                    ),
                  ),
                ],
              ),
            ),
          ),

          // Expanded Area
          if (_expanded) ...[
            const Divider(height: 1),
            Container(
              padding: const EdgeInsets.all(16),
              color: isDark ? Colors.grey[850]?.withValues(alpha: 0.3) : Colors.grey[50],
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (isDaily) ...[
                    if (data['coach_insight'] != null) ...[
                      const Text(
                        '🧠 Felix Coaching Insight',
                        style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        data['coach_insight'].toString(),
                        style: const TextStyle(fontSize: 12, height: 1.4),
                      ),
                      const SizedBox(height: 12),
                    ],
                    if (data['completed_habits'] != null && (data['completed_habits'] as List).isNotEmpty) ...[
                      const Text(
                        '✅ Completed Habits',
                        style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
                      ),
                      const SizedBox(height: 4),
                      ...(data['completed_habits'] as List).map((h) => Padding(
                        padding: const EdgeInsets.only(bottom: 2),
                        child: Text('• $h', style: const TextStyle(fontSize: 12)),
                      )),
                      const SizedBox(height: 12),
                    ],
                  ] else ...[
                    if (data['deep_dive'] != null) ...[
                      const Text(
                        'Deep Dive',
                        style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
                      ),
                      const SizedBox(height: 8),
                      MarkdownBody(
                        data: data['deep_dive'],
                        selectable: true,
                      ),
                      const SizedBox(height: 14),
                    ],
                    if (data['correlations'] != null && (data['correlations'] as List).isNotEmpty) ...[
                      const Text(
                        'Correlations',
                        style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
                      ),
                      const SizedBox(height: 6),
                      ...(data['correlations'] as List).map((corr) {
                        return Padding(
                          padding: const EdgeInsets.only(bottom: 4),
                          child: Text(
                            '• ${formatMetricName(corr["variable1"] ?? "")} ↔ ${formatMetricName(corr["variable2"] ?? "")}: ${corr["description"]}',
                            style: const TextStyle(fontSize: 12),
                          ),
                        );
                      }),
                      const SizedBox(height: 14),
                    ],
                  ],

                  // Action Buttons
                  Row(
                    children: [
                      Expanded(
                        child: ElevatedButton.icon(
                          onPressed: () {
                            widget.onSelect(widget.analysis);
                            Navigator.pop(context);
                          },
                          icon: const Icon(Icons.open_in_new, size: 16),
                          label: const Text('Load into View', style: TextStyle(fontSize: 12)),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: colors.primary,
                            foregroundColor: Colors.white,
                            padding: const EdgeInsets.symmetric(vertical: 10),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      IconButton(
                        tooltip: 'Share / Export File',
                        icon: const Icon(Icons.share_rounded, size: 20),
                        style: IconButton.styleFrom(
                          backgroundColor: isDark ? colors.surfaceContainerLow : Colors.white,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(10),
                            side: BorderSide(color: isDark ? Colors.grey[700]! : Colors.grey[300]!),
                          ),
                        ),
                        onPressed: () async {
                          if (isDaily) {
                            final file = await AnalysisFileService.saveDailyReportToFile(data, widget.analysis.createdAt);
                            AnalysisFileService.shareFile(file);
                          } else {
                            final file = await AnalysisFileService.savePeriodAnalysisToFile(
                              data,
                              data['time_range'] ?? '30d',
                              widget.analysis.createdAt,
                            );
                            AnalysisFileService.shareFile(file);
                          }
                        },
                      ),
                      const SizedBox(width: 4),
                      IconButton(
                        tooltip: 'Delete report',
                        icon: const Icon(Icons.delete_outline, size: 20, color: Colors.redAccent),
                        style: IconButton.styleFrom(
                          backgroundColor: isDark ? colors.surfaceContainerLow : Colors.white,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(10),
                            side: BorderSide(color: isDark ? Colors.grey[700]! : Colors.grey[300]!),
                          ),
                        ),
                        onPressed: () async {
                          final confirmed = await showDialog<bool>(
                            context: context,
                            builder: (dCtx) => AlertDialog(
                              title: const Text('Delete Saved Analysis?'),
                              content: const Text('This will delete this report from your saved history.'),
                              actions: [
                                TextButton(onPressed: () => Navigator.pop(dCtx, false), child: const Text('Cancel')),
                                TextButton(
                                  onPressed: () => Navigator.pop(dCtx, true),
                                  child: const Text('Delete', style: TextStyle(color: Colors.redAccent)),
                                ),
                              ],
                            ),
                          );
                          if (confirmed == true) {
                            await appState.deleteOverallAnalysis(widget.analysis.id);
                          }
                        },
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}
