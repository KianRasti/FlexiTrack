import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:flutter_markdown/flutter_markdown.dart';
import '../providers/app_state.dart';
import '../utils/theme.dart';
import 'package:intl/intl.dart';

void showAnalysisHistoryModal(BuildContext context) {
  final colors = Theme.of(context).extension<AppThemeColors>()!;
  showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (ctx) => const _AnalysisHistoryModal(),
  );
}

class _AnalysisHistoryModal extends StatelessWidget {
  const _AnalysisHistoryModal({Key? key}) : super(key: key);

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
                    itemCount: history.length,
                    itemBuilder: (context, index) {
                      final analysis = history[index];
                      final dateStr = DateFormat(
                        'MMM d, y • h:mm a',
                      ).format(analysis.createdAt);

                      Map<String, dynamic> data = {};
                      try {
                        data = jsonDecode(analysis.analysisData);
                      } catch (_) {}

                      final snapshot = data['snapshot'] ?? 'Analysis data...';

                      return ExpansionTile(
                        tilePadding: const EdgeInsets.symmetric(
                          horizontal: 24,
                          vertical: 8,
                        ),
                        title: Text(
                          dateStr,
                          style: const TextStyle(fontWeight: FontWeight.bold),
                        ),
                        subtitle: Text(
                          snapshot.toString(),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                        children: [
                          Container(
                            color: isDark ? Colors.grey[850] : Colors.grey[50],
                            padding: const EdgeInsets.all(24),
                            child: MarkdownBody(
                              data: _buildMarkdownFromAnalysis(data),
                              selectable: true,
                            ),
                          ),
                        ],
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }

  String _buildMarkdownFromAnalysis(Map<String, dynamic> analysis) {
    final buffer = StringBuffer();
    if (analysis['snapshot'] != null) {
      buffer.writeln('### Snapshot\\n${analysis['snapshot']}\\n');
    }
    if (analysis['insights'] != null) {
      buffer.writeln('### Core Insights');
      for (var i in analysis['insights']) {
        buffer.writeln('- $i');
      }
      buffer.writeln();
    }
    if (analysis['correlations'] != null) {
      buffer.writeln('### Correlations discovered');
      for (var c in analysis['correlations']) {
        buffer.writeln('- $c');
      }
      buffer.writeln();
    }
    if (analysis['actionable_advice'] != null) {
      buffer.writeln('### Actionable Advice');
      for (var a in analysis['actionable_advice']) {
        buffer.writeln('- $a');
      }
    }
    return buffer.toString();
  }
}
