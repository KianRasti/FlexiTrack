import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:flutter_markdown/flutter_markdown.dart';
import '../services/purchases_service.dart';
import '../providers/app_state.dart';
import '../services/ai_service.dart';
import '../models/models.dart';
import '../utils/theme.dart';
import '../utils/constants.dart';
import '../services/ad_service.dart';
import 'package:intl/intl.dart';
import '../utils/error_mapper.dart';
import '../widgets/flexi_error_ui.dart';
import '../utils/string_utils.dart';
import '../widgets/sakura_background.dart';
import '../widgets/app_scrollable_container.dart';
import '../widgets/spotlight_chalk_overlay.dart';

class AnalysisScreen extends StatefulWidget {
  final bool isDemoMode;
  const AnalysisScreen({Key? key, this.isDemoMode = false}) : super(key: key);

  @override
  State<AnalysisScreen> createState() => _AnalysisScreenState();
}

class _AnalysisScreenState extends State<AnalysisScreen> {
  final GlobalKey _refreshBtnKey = GlobalKey();
  String _timeRange = "30d";
  bool _loading = false;
  Map<String, dynamic>? _analysis;
  DateTime? _analysisDate;
  bool _showDeepDive = false;

  void _runDemoAnalysis() {
    setState(() {
      _loading = false;
      _analysisDate = DateTime.now();
      _analysis = {
        'summary': '### 🤖 AI Multi-Metric Correlation Report (Demo)\n\n'
            '**Key Insight Identified:**\n'
            'Your recorded **Energy Level ≥ 7** directly predicts a **35% increase in Focus & Habit Streak**.\n\n'
            '**Detailed Breakdown:**\n'
            '* **Sleep & Morning Energy:** Sleeping 7.5+ hours produces peak morning energy.\n'
            '* **Habit Completion:** 85% of workouts were logged on high-energy days.\n'
            '* **Actionable Tip:** Schedule high-priority tasks between 9:00 AM and 11:30 AM.',
        'correlation_matrix': {'Energy Level': 0.85, 'Workout': 0.72},
        'created_at': DateTime.now().toIso8601String(),
      };
    });
  }

  Future<void> _handleAnalysisRequest(BuildContext context, VoidCallback onGranted) async {
    final appState = Provider.of<AppState>(context, listen: false);

    // 1. Verify we have enough entries FIRST, before showing ads or paywalls
    if (appState.recentEntries.length < 4) {
      if (!mounted) return;
      showDialog(
        context: context,
        builder: (ctx) => AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          title: const Row(
            children: [
              Icon(Icons.info_outline, color: Colors.orange),
              SizedBox(width: 8),
              Text('More Data Needed', style: TextStyle(fontWeight: FontWeight.bold)),
            ],
          ),
          content: const Text(
            'To generate a meaningful AI analysis, you need to log at least 4 entries across all trackers first.\n\nPlease log a few entries and try again!',
            style: TextStyle(fontSize: 14, height: 1.4),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('OK'),
            ),
          ],
        ),
      );
      return;
    }

    // 2. Pro users generate analysis instantly without ads
    if (appState.isPro) {
      onGranted();
      return;
    }

    // 3. Free users: Notify that a short video ad will play before generating unlimited AI analysis
    if (!mounted) return;
    final colors = Theme.of(context).extension<AppThemeColors>()!;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        backgroundColor: colors.surfaceContainerLowest,
        title: const Row(
          children: [
            Icon(Icons.video_library_rounded, color: Colors.amber),
            SizedBox(width: 10),
            Text(
              'Watch Ad to Generate',
              style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18),
            ),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'You are about to watch a short video ad to unlock your AI analysis.',
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w600,
                color: isDark ? Colors.grey[300] : Colors.grey[700],
                height: 1.4,
              ),
            ),
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Colors.amber.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: Colors.amber.withValues(alpha: 0.3)),
              ),
              child: const Row(
                children: [
                  Icon(Icons.all_inclusive, color: Colors.amber, size: 20),
                  SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'AI Analyses are 100% Unlimited for free users with video ads!',
                      style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Colors.amber),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          ElevatedButton.icon(
            onPressed: () async {
              Navigator.pop(ctx);
              await AdService.instance.showRewardedAd(
                onRewardEarned: () {
                  appState.logAdWatched('ai_analysis_unlimited');
                },
                onFailed: () {
                  if (context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        content: Text('No ad available currently. Proceeding with AI analysis!'),
                        backgroundColor: Colors.green,
                      ),
                    );
                  }
                },
              );

              // Allow generation after ad completes or fallback
              onGranted();
            },
            icon: const Icon(Icons.play_arrow_rounded),
            label: const Text('Watch Ad & Generate'),
            style: ElevatedButton.styleFrom(
              backgroundColor: colors.primary,
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
            ),
          ),
        ],
      ),
    );
  }

  final Map<String, String> _timeRangeLabels = {
    "7d": "7 Days",
    "14d": "14 Days",
    "30d": "30 Days",
    "3m": "3 Months",
  };

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final appState = Provider.of<AppState>(context, listen: false);
      if (appState.overallAnalyses.isNotEmpty) {
        setState(() {
          final firstAnalysis = appState.overallAnalyses.first;
          final Map<String, dynamic> decoded = jsonDecode(firstAnalysis.analysisData);
          _analysis = decoded;
          _analysisDate = firstAnalysis.createdAt;
          
          final savedRangeText = decoded['time_range'];
          if (savedRangeText != null) {
            final matchedKey = _timeRangeLabels.entries
                .firstWhere(
                  (entry) => entry.value == savedRangeText,
                  orElse: () => const MapEntry('30d', '30 Days'),
                )
                .key;
            _timeRange = matchedKey;
          }
        });
      }
    });
  }

  Future<void> _fetchAndAnalyze(String range, {bool force = false}) async {
    final appState = Provider.of<AppState>(context, listen: false);
    // No local API key check needed. Handled by Supabase Edge Function.

    setState(() {
      _loading = true;
    });

    try {
      // Check overall entry count
      if (appState.recentEntries.length < 4) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              "You need at least 4 entries across all trackers to generate an analysis.",
            ),
          ),
        );
        setState(() => _loading = false);
        return;
      }

      // 1. Fetch trackers and entries
      final trackers = appState.trackers;
      final Map<String, List<Entry>> trackerEntries = {};

      final cutoffDate = DateTime.now().subtract(_getDurationForRange(range));

      for (var t in trackers) {
        final entries = await appState.getEntries(t.id);
        final List<Entry> typedEntries = entries;
        final filtered = typedEntries
            .where((e) => e.createdAt.isAfter(cutoffDate))
            .toList();
        if (filtered.isNotEmpty) {
          trackerEntries[t.id] = filtered;
        }
      }

      if (trackerEntries.isEmpty) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              "No data found in the selected time range to analyze.",
            ),
          ),
        );
        setState(() => _loading = false);
        return;
      }

      // Convert to format for AI
      final activeTrackerData = [];
      for (var t in trackers) {
        if (trackerEntries.containsKey(t.id)) {
          // get schema points
          activeTrackerData.add({
            'tracker_name': t.name,
            'description': t.description,
            'entries': trackerEntries[t.id]!
                .map(
                  (e) => {
                    'date': e.createdAt.toIso8601String(),
                    ...e.values,
                  },
                )
                .toList(),
          });
        }
      }

      if (!mounted) return;
      setState(() => _timeRange = range);

      final result = await AIService.generateAnalysis(
        activeTrackerData,
        _timeRangeLabels[range]!,
        appState.isPro,
      );

      result['time_range'] = _timeRangeLabels[range];

      await appState.consumeAnalysisToken();
      await appState.saveAnalysisResult(result);

      setState(() {
        _analysis = result;
        _analysisDate = appState.overallAnalyses.isNotEmpty
            ? appState.overallAnalyses.first.createdAt
            : DateTime.now();
        _showDeepDive = false;
      });
    } catch (e) {
      if (!mounted) return;
      FlexiUI.showErrorSnackBar(context, message: ErrorMapper.map(e));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Duration _getDurationForRange(String range) {
    switch (range) {
      case '7d':
        return const Duration(days: 7);
      case '14d':
        return const Duration(days: 14);
      case '30d':
        return const Duration(days: 30);
      case '3m':
        return const Duration(days: 90);
      default:
        return const Duration(days: 30);
    }
  }

  Widget _buildTimeRangeButtons() {
    final colors = Theme.of(context).extension<AppThemeColors>()!;
    return AppHorizontalScrollView(
      child: Row(
        children: _timeRangeLabels.keys.map((range) {
          final isSelected = _timeRange == range;
          return Padding(
            padding: const EdgeInsets.only(right: 8),
            child: ChoiceChip(
              label: Text(_timeRangeLabels[range]!),
              selected: isSelected,
              onSelected: _loading
                  ? null
                  : (selected) {
                      if (selected) {
                        _handleAnalysisRequest(context, () {
                          _fetchAndAnalyze(range);
                        });
                      }
                    },
              selectedColor: colors.primary,
              labelStyle: TextStyle(
                color: isSelected
                    ? colors.onPrimary
                    : colors.onSurfaceVariant,
                fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
              ),
              backgroundColor: colors.surfaceContainerLow,
              shape: const StadiumBorder(side: BorderSide(color: Colors.transparent)),
            ),
          );
        }).toList(),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).extension<AppThemeColors>()!;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final appState = Provider.of<AppState>(context);

    // Sync displayed analysis with the latest generated analysis in AppState (only if not in demo mode)
    if (!widget.isDemoMode) {
      if (appState.overallAnalyses.isNotEmpty) {
        final latest = appState.overallAnalyses.first;
        try {
          _analysis = jsonDecode(latest.analysisData);
          _analysisDate = latest.createdAt;
        } catch (e) {
          debugPrint("Error decoding latest analysis in build: $e");
        }
      } else {
        _analysis = null;
        _analysisDate = null;
      }
    }

    return SakuraBackground(
      isEnabled: appState.activeTheme == 'blossom',
      child: Scaffold(
        backgroundColor: appState.activeTheme == 'blossom' ? Colors.transparent : (isDark ? colors.surfaceContainerLowest : Colors.white),
        appBar: AppBar(
          title: const Text(
            'AI Analysis & Correlations',
            style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18),
          ),
          actions: [
            IconButton(
              key: _refreshBtnKey,
              icon: _loading
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.refresh),
              onPressed: _loading
                  ? null
                  : () {
                      if (widget.isDemoMode) {
                        _runDemoAnalysis();
                      } else {
                        _handleAnalysisRequest(context, () {
                          _fetchAndAnalyze(_timeRange, force: true);
                        });
                      }
                    },
            ),
          ],
        ),
        body: Stack(
          children: [
            ListView(
              padding: EdgeInsets.only(
                left: 16,
                right: 16,
                top: widget.isDemoMode ? 160 : 16,
                bottom: 24,
              ),
              children: [
                _buildTimeRangeButtons(),
          const SizedBox(height: 24),

          if (_loading)
            const Padding(
              padding: EdgeInsets.only(top: 64),
              child: Center(
                child: Column(
                  children: [
                    CircularProgressIndicator(),
                    SizedBox(height: 16),
                    Text(
                      'Analyzing your data...',
                      style: TextStyle(color: Colors.grey),
                    ),
                  ],
                ),
              ),
            )
          else if (_analysis == null)
            Padding(
              padding: const EdgeInsets.only(top: 64),
              child: Center(
                child: Column(
                  children: [
                    Icon(
                      Icons.auto_awesome,
                      size: 64,
                      color: isDark ? Colors.grey[700] : Colors.grey[300],
                    ),
                    const SizedBox(height: 16),
                    Text(
                      'Ready for Insights?',
                      style: TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.bold,
                        color: isDark ? Colors.white : Colors.black,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'Generate your deep AI analysis for the selected time range.',
                      style: TextStyle(
                        color: isDark ? Colors.grey[400] : Colors.grey[600],
                      ),
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 32),
                    ElevatedButton.icon(
                      onPressed: () {
                        _handleAnalysisRequest(context, () {
                          _fetchAndAnalyze(_timeRange);
                        });
                      },
                      icon: const Icon(Icons.analytics),
                      label: const Text('Generate Analysis'),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: colors.primary,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 32,
                          vertical: 16,
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(16),
                        ),
                      ),
                    ),
                    const SizedBox(height: 40),
                    Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: isDark ? colors.surfaceContainerLowest : Colors.grey[50],
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(
                          color: isDark ? Colors.grey[800]! : Colors.grey[200]!,
                        ),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Icon(Icons.info_outline, color: colors.primary, size: 20),
                              const SizedBox(width: 8),
                              Text(
                                'How AI Analysis Works',
                                style: TextStyle(
                                  fontWeight: FontWeight.bold,
                                  color: isDark ? Colors.white : Colors.black,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 12),
                          Text(
                            'FlexiTrack uses advanced AI models to scan your daily habit logs, find hidden patterns, and generate correlations.',
                            style: TextStyle(
                              fontSize: 12,
                              height: 1.4,
                              color: isDark ? Colors.grey[400] : Colors.grey[600],
                            ),
                          ),
                          const SizedBox(height: 8),
                          Text(
                            '💡 Tip: For best results, track at least one objective metric (like meditation duration or steps) alongside a subjective rating (like mood or energy) for at least 7 days.',
                            style: TextStyle(
                              fontSize: 12,
                              height: 1.4,
                              fontWeight: FontWeight.w500,
                              color: colors.primary,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            )
          else if (_analysis != null) ...[
            // AI Insights
            Row(
              children: [
                Icon(
                  Icons.auto_awesome,
                  color: colors.primary,
                  size: 24,
                ),
                const SizedBox(width: 8),
                Text(
                  'AI Insights',
                  style: TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.bold,
                    color: isDark ? Colors.white : Colors.black,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: [colors.primary, colors.secondary],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
                borderRadius: BorderRadius.circular(20),
                boxShadow: [
                  BoxShadow(
                    color: colors.primary.withValues(alpha: 0.3),
                    blurRadius: 10,
                    offset: const Offset(0, 4),
                  ),
                ],
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        'Targeted Insights: ${_timeRangeLabels[_timeRange]}',
                        style: const TextStyle(
                          color: Colors.white70,
                          fontSize: 12,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      if (_analysisDate != null)
                        Text(
                          DateFormat('MMM d, y • h:mm a').format(_analysisDate!.toLocal()),
                          style: const TextStyle(
                            color: Colors.white70,
                            fontSize: 12,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Text(
                    _analysis!['summary'] ?? '',
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                      height: 1.3,
                    ),
                  ),
                  const SizedBox(height: 16),
                  ElevatedButton.icon(
                    onPressed: () =>
                        setState(() => _showDeepDive = !_showDeepDive),
                    icon: const Icon(
                      Icons.psychology,
                      size: 18,
                      color: Colors.white,
                    ),
                    label: Text(
                      _showDeepDive ? 'Hide Deep Dive' : 'Read Deep Dive',
                      style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.white.withValues(alpha: 0.2),
                      elevation: 0,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            if (_showDeepDive && _analysis!['deep_dive'] != null) ...[
              const SizedBox(height: 16),
              Container(
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  color: isDark ? colors.surfaceContainerLowest : Colors.white,
                  borderRadius: BorderRadius.circular(20),
                  border: isDark ? Border.all(color: Colors.grey[800]!) : null,
                      boxShadow: isDark ? [] : colors.ambientShadow,

                ),
                child: MarkdownBody(
                  data: _analysis!['deep_dive'],
                  styleSheet: MarkdownStyleSheet(
                    p: TextStyle(
                      color: isDark ? Colors.grey[300] : Colors.grey[800],
                      fontSize: 14,
                      height: 1.5,
                    ),
                  ),
                ),
              ),
            ],

            const SizedBox(height: 32),

            // Correlations
            if (_analysis!['correlations'] != null &&
                (_analysis!['correlations'] as List).isNotEmpty) ...[
              Text(
                'Correlations',
                style: TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.bold,
                  color: isDark ? Colors.white : Colors.black,
                ),
              ),
              const SizedBox(height: 16),
              ...(_analysis!['correlations'] as List).map((corr) {
                return Container(
                  margin: const EdgeInsets.only(bottom: 12),
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: isDark ? colors.surfaceContainerLowest : Colors.white,
                    borderRadius: BorderRadius.circular(16),
                    border: isDark ? Border.all(color: Colors.grey[800]!) : null,
                      boxShadow: isDark ? [] : colors.ambientShadow,

                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Row(
                            children: [
                              Container(
                                padding: const EdgeInsets.all(8),
                                decoration: BoxDecoration(
                                  color: isDark
                                      ? Colors.grey[800]
                                      : Colors.grey[100],
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: Text(
                                  analysisIcons[corr['var1_icon_key']] ?? '📊',
                                  style: const TextStyle(fontSize: 16),
                                ),
                              ),
                              Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                ),
                                child: Icon(
                                  Icons.sync_alt,
                                  size: 16,
                                  color: Colors.grey[400],
                                ),
                              ),
                              Container(
                                padding: const EdgeInsets.all(8),
                                decoration: BoxDecoration(
                                  color: isDark
                                      ? Colors.grey[800]
                                      : Colors.grey[100],
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: Text(
                                  analysisIcons[corr['var2_icon_key']] ?? '📊',
                                  style: const TextStyle(fontSize: 16),
                                ),
                              ),
                            ],
                          ),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 4,
                            ),
                            decoration: BoxDecoration(
                              color: Colors.green.withValues(alpha: 0.1),
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Text(
                              corr['strength'] ?? '',
                              style: const TextStyle(
                                color: Colors.green,
                                fontSize: 10,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      Text(
                        '${formatMetricName(corr["variable1"] ?? "")} & ${formatMetricName(corr["variable2"] ?? "")}',
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          color: isDark ? Colors.white : Colors.black,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        corr['description'] ?? '',
                        style: TextStyle(
                          fontSize: 12,
                          color: isDark ? Colors.grey[400] : Colors.grey[600],
                        ),
                      ),
                    ],
                  ),
                );
              }),
            ],

            const SizedBox(height: 24),

            // Trends
            if (_analysis!['trends'] != null &&
                (_analysis!['trends'] as List).isNotEmpty) ...[
              Text(
                'Trends',
                style: TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.bold,
                  color: isDark ? Colors.white : Colors.black,
                ),
              ),
              const SizedBox(height: 16),
              GridView.builder(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: 2,
                  crossAxisSpacing: 12,
                  mainAxisSpacing: 12,
                  childAspectRatio: 0.85,
                ),
                itemCount: (_analysis!['trends'] as List).length,
                itemBuilder: (context, index) {
                  final trend = _analysis!['trends'][index];
                  IconData icon = Icons.trending_flat;
                  Color iconColor = Colors.grey;
                  if (trend['direction'] == 'up') {
                    icon = Icons.trending_up;
                    iconColor = Colors.green;
                  }
                  if (trend['direction'] == 'down') {
                    icon = Icons.trending_down;
                    iconColor = Colors.red;
                  }

                  return Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: isDark ? colors.surfaceContainerLowest : Colors.white,
                      borderRadius: BorderRadius.circular(16),
                      border: isDark ? Border.all(color: Colors.grey[800]!) : null,
                      boxShadow: isDark ? [] : colors.ambientShadow,

                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Expanded(
                              child: Text(
                                formatMetricName(trend['metric'] ?? '').toUpperCase(),
                                style: TextStyle(
                                  fontSize: 10,
                                  fontWeight: FontWeight.bold,
                                  color: isDark
                                      ? Colors.grey[500]
                                      : Colors.grey[400],
                                ),
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            Icon(icon, color: iconColor, size: 20),
                          ],
                        ),
                        if (trend['percentage'] != null)
                          Builder(
                            builder: (context) {
                              final text = trend['percentage'] as String;
                              final parenIndex = text.indexOf('(');
                              if (parenIndex == -1) {
                                return Text(
                                  text,
                                  style: TextStyle(
                                    fontSize: 24,
                                    fontWeight: FontWeight.bold,
                                    color: isDark ? Colors.white : Colors.black,
                                  ),
                                );
                              }
                              final mainText = text.substring(0, parenIndex).trim();
                              final subText = text.substring(parenIndex).trim();
                              return Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Text(
                                    mainText,
                                    style: TextStyle(
                                      fontSize: 24,
                                      fontWeight: FontWeight.bold,
                                      color: isDark ? Colors.white : Colors.black,
                                    ),
                                  ),
                                  Text(
                                    subText,
                                    style: TextStyle(
                                      fontSize: 10,
                                      color: isDark ? Colors.grey[400] : Colors.grey[600],
                                    ),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ],
                              );
                            }
                          ),
                        Flexible(
                          child: Text(
                            trend['description'] ?? '',
                            style: TextStyle(
                              fontSize: 10,
                              color: isDark ? Colors.grey[400] : Colors.grey[600],
                            ),
                            maxLines: 3,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                    ),
                  );
                },
              ),
            ],

            const SizedBox(height: 48), // Bottom padding
          ] else
            Padding(
              padding: const EdgeInsets.only(top: 64),
              child: Center(
                child: Column(
                  children: [
                    Icon(
                      Icons.analytics,
                      size: 64,
                      color: isDark ? Colors.grey[800] : Colors.grey[300],
                    ),
                    const SizedBox(height: 16),
                    Text(
                      'No data found in the selected time range.',
                      style: TextStyle(
                        color: isDark ? Colors.grey[400] : Colors.grey[600],
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'Add some entries to your trackers to generate insights.',
                      style: TextStyle(
                        fontSize: 12,
                        color: isDark ? Colors.grey[500] : Colors.grey[400],
                      ),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
      if (widget.isDemoMode)
        SpotlightChalkOverlay(
          targetKey: _analysis == null ? _refreshBtnKey : null,
          spotlightRadius: 20.0,
          spotlightPadding: 6.0,
          chalkColor: Colors.amberAccent,
          title: 'Interactive AI Correlation Demo Tour',
          description: _analysis == null
              ? 'Step 1: Tap the REAL Refresh icon (🔄) highlighted in the top app bar to run the AI correlation analysis!'
              : 'Step 2: AI Multi-Metric Correlation Report generated! Scroll down to inspect habit insights or close to complete.',
          onClose: () => Navigator.pop(context, true),
          actionWidget: _analysis != null
              ? ElevatedButton.icon(
                  onPressed: () => Navigator.pop(context, true),
                  icon: const Icon(Icons.check_circle_rounded, size: 18),
                  label: const Text('Complete AI Guide & Return to Onboarding ➔', style: TextStyle(fontWeight: FontWeight.bold)),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.white,
                    foregroundColor: Colors.purple[950],
                    minimumSize: const Size.fromHeight(38),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                  ),
                )
              : null,
        ),
      ],
    ),
  ),
);
  }
}
