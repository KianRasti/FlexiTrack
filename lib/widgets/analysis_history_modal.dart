import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:flutter_markdown/flutter_markdown.dart';
import '../providers/app_state.dart';
import '../utils/theme.dart';
import 'package:intl/intl.dart';
import '../models/models.dart';
import '../utils/string_utils.dart';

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

class _AnalysisHistoryModal extends StatelessWidget {
  final ValueChanged<TrackerAnalysis> onSelect;
  const _AnalysisHistoryModal({Key? key, required this.onSelect}) : super(key: key);

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).extension<AppThemeColors>()!;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final appState = context.watch<AppState>();
    final history = appState.overallAnalyses;

    return Container(
      height: MediaQuery.of(context).size.height * 0.85,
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
            padding: const EdgeInsets.symmetric(horizontal: 24),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text(
                  'Analysis History',
                  style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
                ),
                IconButton(
                  icon: const Icon(Icons.close),
                  onPressed: () => Navigator.pop(context),
                ),
              ],
            ),
          ),
          const Divider(),
          Expanded(
            child: history.isEmpty
                ? const Center(
                    child: Text(
                      'No past analyses found.',
                      style: TextStyle(color: Colors.grey),
                    ),
                  )
                : ListView.builder(
                    padding: const EdgeInsets.only(bottom: 24),
                    itemCount: history.length,
                    itemBuilder: (context, index) {
                      return _AnalysisHistoryCard(
                        analysis: history[index],
                        onSelect: onSelect,
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}

class _AnalysisHistoryCard extends StatefulWidget {
  final TrackerAnalysis analysis;
  final ValueChanged<TrackerAnalysis> onSelect;

  const _AnalysisHistoryCard({
    Key? key,
    required this.analysis,
    required this.onSelect,
  }) : super(key: key);

  @override
  State<_AnalysisHistoryCard> createState() => _AnalysisHistoryCardState();
}

class _AnalysisHistoryCardState extends State<_AnalysisHistoryCard> {
  bool _expanded = false;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).extension<AppThemeColors>()!;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    
    Map<String, dynamic> data = {};
    try {
      data = jsonDecode(widget.analysis.analysisData);
    } catch (_) {}

    final dateStr = DateFormat('MMM d, y • h:mm a').format(widget.analysis.createdAt.toLocal());
    final timeRange = data['time_range'] ?? 'General';
    final summary = data['summary'] ?? 'No summary available.';

    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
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
            onTap: () {
              setState(() {
                _expanded = !_expanded;
              });
            },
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
                          color: colors.primary.withValues(alpha: 0.1),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          timeRange,
                          style: TextStyle(
                            color: colors.primary,
                            fontSize: 10,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Text(
                    summary,
                    style: TextStyle(
                      fontSize: 14,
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
                  if (data['deep_dive'] != null) ...[
                    const Text(
                      'Deep Dive',
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 14,
                      ),
                    ),
                    const SizedBox(height: 8),
                    MarkdownBody(
                      data: data['deep_dive'],
                      selectable: true,
                    ),
                    const SizedBox(height: 16),
                  ],
                  // Correlations
                  if (data['correlations'] != null && (data['correlations'] as List).isNotEmpty) ...[
                    const Text(
                      'Correlations',
                      style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
                    ),
                    const SizedBox(height: 8),
                    ...(data['correlations'] as List).map((corr) {
                      return Padding(
                        padding: const EdgeInsets.only(bottom: 6),
                        child: Text(
                          '• ${formatMetricName(corr["variable1"] ?? "")} & ${formatMetricName(corr["variable2"] ?? "")}: ${corr["description"]}',
                          style: const TextStyle(fontSize: 12),
                        ),
                      );
                    }),
                    const SizedBox(height: 16),
                  ],
                  // Trends
                  if (data['trends'] != null && (data['trends'] as List).isNotEmpty) ...[
                    const Text(
                      'Trends',
                      style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
                    ),
                    const SizedBox(height: 8),
                    ...(data['trends'] as List).map((trend) {
                      return Padding(
                        padding: const EdgeInsets.only(bottom: 6),
                        child: Text(
                          '• ${formatMetricName(trend["metric"] ?? "")}: ${trend["description"]}',
                          style: const TextStyle(fontSize: 12),
                        ),
                      );
                    }),
                    const SizedBox(height: 16),
                  ],
                  // Load Button
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton.icon(
                      onPressed: () {
                        widget.onSelect(widget.analysis);
                        Navigator.pop(context);
                      },
                      icon: const Icon(Icons.open_in_new),
                      label: const Text('Load into Dashboard'),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: colors.primary,
                        foregroundColor: Colors.white,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10),
                        ),
                      ),
                    ),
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
