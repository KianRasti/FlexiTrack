import 'dart:convert';
import 'dart:io';
import 'dart:developer' as developer;
import 'package:intl/intl.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

class AnalysisFileService {
  static final AnalysisFileService instance = AnalysisFileService._internal();
  AnalysisFileService._internal();

  /// Gets or creates the directory dedicated to saved FlexiTrack AI reports on device storage.
  static Future<Directory> getStorageDirectory() async {
    final baseDir = await getApplicationDocumentsDirectory();
    final dir = Directory('${baseDir.path}/FlexiTrack/AI_Analyses');
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }
    return dir;
  }

  /// Saves a Daily Report as both Markdown (.md) and JSON (.json) on device.
  static Future<File> saveDailyReportToFile(
    Map<String, dynamic> report,
    DateTime createdAt,
  ) async {
    final dir = await getStorageDirectory();
    final dateSlug = DateFormat('yyyy-MM-dd_HHmm').format(createdAt);
    final mdFile = File('${dir.path}/FlexiTrack_DailyReport_$dateSlug.md');
    final jsonFile = File('${dir.path}/FlexiTrack_DailyReport_$dateSlug.json');

    final mdContent = _formatDailyReportMarkdown(report, createdAt);
    await mdFile.writeAsString(mdContent, flush: true);

    final jsonContent = const JsonEncoder.withIndent('  ').convert(report);
    await jsonFile.writeAsString(jsonContent, flush: true);

    developer.log('Saved daily report file: ${mdFile.path}', name: 'AnalysisFileService');
    return mdFile;
  }

  /// Saves a Period Analysis as both Markdown (.md) and JSON (.json) on device.
  static Future<File> savePeriodAnalysisToFile(
    Map<String, dynamic> analysis,
    String timeRange,
    DateTime createdAt,
  ) async {
    final dir = await getStorageDirectory();
    final dateSlug = DateFormat('yyyy-MM-dd_HHmm').format(createdAt);
    final mdFile = File('${dir.path}/FlexiTrack_PeriodAnalysis_${timeRange}_$dateSlug.md');
    final jsonFile = File('${dir.path}/FlexiTrack_PeriodAnalysis_${timeRange}_$dateSlug.json');

    final mdContent = _formatPeriodAnalysisMarkdown(analysis, timeRange, createdAt);
    await mdFile.writeAsString(mdContent, flush: true);

    final jsonContent = const JsonEncoder.withIndent('  ').convert(analysis);
    await jsonFile.writeAsString(jsonContent, flush: true);

    developer.log('Saved period analysis file: ${mdFile.path}', name: 'AnalysisFileService');
    return mdFile;
  }

  /// Returns all saved analysis files (.md and .json) sorted newest first.
  static Future<List<File>> getSavedFiles() async {
    try {
      final dir = await getStorageDirectory();
      final entities = dir.listSync();
      final files = entities
          .whereType<File>()
          .where((f) => f.path.endsWith('.md') || f.path.endsWith('.json'))
          .toList();
      files.sort((a, b) => b.lastModifiedSync().compareTo(a.lastModifiedSync()));
      return files;
    } catch (e) {
      developer.log('Error reading saved files: $e', name: 'AnalysisFileService');
      return [];
    }
  }

  /// Shares a file with other apps via share sheet.
  static Future<void> shareFile(File file, {String? subject}) async {
    await Share.shareXFiles(
      [XFile(file.path)],
      subject: subject ?? 'FlexiTrack AI Performance Report',
      text: 'FlexiTrack AI Report: ${file.path.split(Platform.pathSeparator).last}',
    );
  }

  /// Formats markdown for Daily Report
  static String _formatDailyReportMarkdown(Map<String, dynamic> report, DateTime createdAt) {
    final buffer = StringBuffer();
    final dateStr = report['report_date']?.toString() ?? DateFormat('EEEE, MMM d, y').format(createdAt);
    final score = report['daily_score'] ?? 0;
    final scoreLabel = report['score_label'] ?? 'Daily Performance';
    final summary = report['summary'] ?? '';
    final coachInsight = report['coach_insight'] ?? '';
    final completed = (report['completed_habits'] as List?)?.map((e) => e.toString()).toList() ?? [];
    final pending = (report['pending_or_missed'] as List?)?.map((e) => e.toString()).toList() ?? [];
    final actions = (report['action_items'] as List?)?.map((e) => e.toString()).toList() ?? [];

    buffer.writeln('# ☀️ FlexiTrack AI Daily Performance Report');
    buffer.writeln('**Report Date:** $dateStr');
    buffer.writeln('**Generated:** ${DateFormat('yyyy-MM-dd HH:mm').format(createdAt)} via Felix');
    buffer.writeln('**Daily Momentum Score:** $score/100 — $scoreLabel');
    buffer.writeln('');
    buffer.writeln('---');
    buffer.writeln('');
    buffer.writeln('## 📋 Executive Summary');
    buffer.writeln(summary);
    buffer.writeln('');

    buffer.writeln('## ✅ Completed Habits');
    if (completed.isEmpty) {
      buffer.writeln('*No completed habits logged today.*');
    } else {
      for (var h in completed) {
        buffer.writeln('- $h');
      }
    }
    buffer.writeln('');

    buffer.writeln('## ⏳ Pending or Missed Habits');
    if (pending.isEmpty) {
      buffer.writeln('*All planned habits completed!*');
    } else {
      for (var p in pending) {
        buffer.writeln('- $p');
      }
    }
    buffer.writeln('');

    buffer.writeln('## 🧠 Felix Coaching Insight');
    buffer.writeln(coachInsight);
    buffer.writeln('');

    buffer.writeln('## 🎯 Recommendations & Action Items');
    if (actions.isEmpty) {
      buffer.writeln('*Maintain current consistency routine.*');
    } else {
      for (var i = 0; i < actions.length; i++) {
        buffer.writeln('${i + 1}. ${actions[i]}');
      }
    }
    buffer.writeln('');
    buffer.writeln('---');
    buffer.writeln('*Generated by FlexiTrack AI Copilot*');
    return buffer.toString();
  }

  /// Formats markdown for Period Analysis
  static String _formatPeriodAnalysisMarkdown(Map<String, dynamic> analysis, String timeRange, DateTime createdAt) {
    final buffer = StringBuffer();
    final summary = analysis['summary'] ?? '';
    final deepDive = analysis['deep_dive'] ?? '';
    final correlations = (analysis['correlations'] as List?) ?? [];
    final trends = (analysis['trends'] as List?) ?? [];

    buffer.writeln('# 📈 FlexiTrack AI Period Analysis (${timeRange.toUpperCase()})');
    buffer.writeln('**Generated:** ${DateFormat('yyyy-MM-dd HH:mm').format(createdAt)} via Felix');
    buffer.writeln('');
    buffer.writeln('---');
    buffer.writeln('');
    buffer.writeln('## 📋 Executive Summary');
    buffer.writeln(summary);
    buffer.writeln('');

    if (deepDive.toString().isNotEmpty) {
      buffer.writeln('## 🔍 Behavioral Deep Dive');
      buffer.writeln(deepDive);
      buffer.writeln('');
    }

    if (correlations.isNotEmpty) {
      buffer.writeln('## 🔄 Discovered Habit Correlations');
      for (var c in correlations) {
        buffer.writeln('### ${c['variable1']} ↔ ${c['variable2']}');
        buffer.writeln('**Strength:** ${c['strength'] ?? 'N/A'}');
        buffer.writeln('${c['description'] ?? ''}');
        buffer.writeln('');
      }
    }

    if (trends.isNotEmpty) {
      buffer.writeln('## 📊 Behavioral Trends');
      for (var t in trends) {
        final direction = t['direction'] == 'up' ? '📈 Upward' : (t['direction'] == 'down' ? '📉 Downward' : '➡️ Stable');
        buffer.writeln('- **${t['metric']}** ($direction • ${t['percentage'] ?? ''}): ${t['description'] ?? ''}');
      }
      buffer.writeln('');
    }

    buffer.writeln('---');
    buffer.writeln('*Generated by FlexiTrack AI Analytics Engine*');
    return buffer.toString();
  }
}
