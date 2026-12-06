import 'dart:convert';
import 'dart:developer' as developer;
import 'package:intl/intl.dart';
import 'package:shared_preferences/shared_preferences.dart';

class AgentMemoryService {
  static final AgentMemoryService instance = AgentMemoryService._internal();
  AgentMemoryService._internal();

  static const String _storageKey = 'flexiagent_memory_v1';
  Map<String, dynamic> _memory = {};
  bool _isLoaded = false;

  Map<String, dynamic> get memory => Map.unmodifiable(_memory);

  Future<void> init() async {
    if (_isLoaded) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_storageKey);
      if (raw != null && raw.isNotEmpty) {
        _memory = Map<String, dynamic>.from(jsonDecode(raw));
      }
      _isLoaded = true;
    } catch (e) {
      developer.log('Error loading Agent memory: $e', name: 'AgentMemoryService');
      _memory = {};
      _isLoaded = true;
    }
  }

  /// Updates memory with newly extracted facts from the AI conversation turn.
  Future<void> updateMemory(Map<String, dynamic>? newFacts) async {
    if (newFacts == null || newFacts.isEmpty) return;
    await init();

    bool changed = false;
    newFacts.forEach((key, value) {
      if (value != null && value.toString().trim().isNotEmpty) {
        final cleanKey = key.trim().toLowerCase().replaceAll(' ', '_');
        if (_memory[cleanKey] != value) {
          _memory[cleanKey] = value;
          changed = true;
        }
      }
    });

    if (changed) {
      await _save();
      developer.log('AgentMemory updated: $_memory', name: 'AgentMemoryService');
    }
  }

  /// Records a generated Daily Report into the agent's brain memory.
  Future<void> recordDailyReportMemory(Map<String, dynamic> report, DateTime date) async {
    await init();
    final dateStr = report['report_date']?.toString() ?? DateFormat('EEEE, MMM d').format(date);
    final score = report['daily_score'] ?? 0;
    final label = report['score_label'] ?? 'Evaluated';
    final summary = report['summary'] ?? '';
    final coachInsight = report['coach_insight'] ?? '';
    final completed = (report['completed_habits'] as List?)?.map((e) => e.toString()).toList() ?? [];
    final pending = (report['pending_or_missed'] as List?)?.map((e) => e.toString()).toList() ?? [];
    final actions = (report['action_items'] as List?)?.map((e) => e.toString()).toList() ?? [];

    _memory['last_daily_report_date'] = dateStr;
    _memory['last_daily_score'] = '$score/100 ($label)';
    if (summary.isNotEmpty) _memory['last_daily_summary'] = summary;
    if (coachInsight.isNotEmpty) _memory['last_daily_coach_insight'] = coachInsight;
    if (completed.isNotEmpty) _memory['last_daily_completed_habits'] = completed.take(3).join(', ');
    if (pending.isNotEmpty) _memory['last_daily_missed_habits'] = pending.take(3).join(', ');
    if (actions.isNotEmpty) _memory['last_daily_next_steps'] = actions.take(2).join('; ');

    await _save();
    developer.log('AgentMemory recorded daily report for $dateStr', name: 'AgentMemoryService');
  }

  /// Records a generated Period Analysis into the agent's brain memory.
  Future<void> recordPeriodAnalysisMemory(Map<String, dynamic> analysis, String timeRange, DateTime date) async {
    await init();
    final dateStr = DateFormat('MMM d, y').format(date);
    final summary = analysis['summary'] ?? '';
    final correlations = (analysis['correlations'] as List?) ?? [];
    final trends = (analysis['trends'] as List?) ?? [];

    _memory['last_period_analysis_range'] = timeRange.toUpperCase();
    _memory['last_period_analysis_date'] = dateStr;
    if (summary.isNotEmpty) _memory['last_period_analysis_summary'] = summary;

    if (correlations.isNotEmpty) {
      final topCorr = correlations.take(2).map((c) => "${c['variable1']} ↔ ${c['variable2']} (${c['strength'] ?? 'corr'})").join(' | ');
      _memory['last_discovered_correlations'] = topCorr;
    }
    if (trends.isNotEmpty) {
      final topTrend = trends.take(2).map((t) => "${t['metric']}: ${t['description']}").join(' | ');
      _memory['last_behavioral_trends'] = topTrend;
    }

    await _save();
    developer.log('AgentMemory recorded period analysis ($timeRange)', name: 'AgentMemoryService');
  }

  Future<void> setFact(String key, dynamic value) async {
    await init();
    _memory[key.toLowerCase().replaceAll(' ', '_')] = value;
    await _save();
  }

  Future<void> removeFact(String key) async {
    await init();
    _memory.remove(key.toLowerCase().replaceAll(' ', '_'));
    await _save();
  }

  Future<void> clearMemory() async {
    _memory.clear();
    await _save();
  }

  Future<void> _save() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_storageKey, jsonEncode(_memory));
    } catch (e) {
      developer.log('Error saving Agent memory: $e', name: 'AgentMemoryService');
    }
  }

  /// Formats all known facts and recent analyses for LLM prompt context injection.
  String getFormattedMemoryForPrompt() {
    if (_memory.isEmpty) return 'No personal facts or reports known yet. If relevant, ask politely for vital context.';

    final profileFacts = <String, dynamic>{};
    final analysisFacts = <String, dynamic>{};

    _memory.forEach((key, value) {
      if (key.startsWith('last_daily_') ||
          key.startsWith('last_period_') ||
          key.startsWith('last_discovered_') ||
          key.startsWith('last_behavioral_')) {
        analysisFacts[key] = value;
      } else {
        profileFacts[key] = value;
      }
    });

    final buffer = StringBuffer();

    if (profileFacts.isNotEmpty) {
      buffer.writeln('### USER PROFILE & PERSONAL FACTS:');
      profileFacts.forEach((key, value) {
        final readableKey = key
            .split('_')
            .map((w) => w.isNotEmpty ? '${w[0].toUpperCase()}${w.substring(1)}' : '')
            .join(' ');
        buffer.writeln('- $readableKey: $value');
      });
    }

    if (analysisFacts.isNotEmpty) {
      if (profileFacts.isNotEmpty) buffer.writeln('');
      buffer.writeln('### RECENT PERFORMANCE & AI REPORTS (BRAIN MEMORY):');
      analysisFacts.forEach((key, value) {
        final readableKey = key
            .split('_')
            .map((w) => w.isNotEmpty ? '${w[0].toUpperCase()}${w.substring(1)}' : '')
            .join(' ');
        buffer.writeln('- $readableKey: $value');
      });
    }

    return buffer.toString().trim();
  }

  int get factsCount => _memory.length;
}

