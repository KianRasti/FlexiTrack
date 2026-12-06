import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:flutter_markdown/flutter_markdown.dart';
import '../providers/app_state.dart';
import '../services/ai_service.dart';
import '../models/models.dart';
import '../utils/theme.dart';
import '../utils/constants.dart';
import '../services/ad_service.dart';
import '../services/ai_quota_service.dart';
import 'package:intl/intl.dart';
import '../utils/error_mapper.dart';
import '../widgets/flexi_error_ui.dart';
import '../widgets/sakura_background.dart';
import '../widgets/app_scrollable_container.dart';
import '../widgets/spotlight_chalk_overlay.dart';
import '../services/analysis_file_service.dart';
import '../services/agent_memory_service.dart';
import '../widgets/analysis_history_modal.dart';
import '../widgets/felix_animations.dart';

class AnalysisScreen extends StatefulWidget {
  final bool isDemoMode;
  const AnalysisScreen({super.key, this.isDemoMode = false});

  @override
  State<AnalysisScreen> createState() => _AnalysisScreenState();
}

class _AnalysisScreenState extends State<AnalysisScreen> {
  final GlobalKey _refreshBtnKey = GlobalKey();
  final GlobalKey _timeRangeKey = GlobalKey();
  final GlobalKey _generateBtnKey = GlobalKey();
  final GlobalKey _trendsSectionKey = GlobalKey();
  final GlobalKey _correlationsSectionKey = GlobalKey();
  final ScrollController _scrollController = ScrollController();

  String _viewMode = 'daily'; // 'daily' or 'period'
  String _timeRange = "30d";
  bool _loading = false;
  bool _loadingDaily = false;
  Map<String, dynamic>? _analysis;
  DateTime? _analysisDate;
  Map<String, dynamic>? _dailyReport;
  DateTime? _dailyReportDate;
  bool _showDeepDive = false;
  int _demoAnalyticsStep = 0; // 0: Time Range, 1: Generate Button, 2: Trends/DeepDive, 3: Correlations

  final Map<String, String> _timeRangeLabels = {
    "7d": "7 Days",
    "14d": "14 Days",
    "30d": "30 Days",
    "3m": "3 Months",
  };

  @override
  void initState() {
    super.initState();
    if (widget.isDemoMode) {
      _viewMode = 'period';
      _demoAnalyticsStep = 0;
    } else {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _loadSavedAnalysesFromDatabase();
      });
    }
  }

  void _loadSavedAnalysesFromDatabase() {
    if (!mounted) return;
    final appState = Provider.of<AppState>(context, listen: false);
    for (final a in appState.overallAnalyses) {
      try {
        final data = jsonDecode(a.analysisData);
        final isDaily = data['analysis_type'] == 'daily' || data.containsKey('daily_score');
        if (isDaily && _dailyReport == null) {
          _dailyReport = data;
          _dailyReportDate = a.createdAt;
        } else if (!isDaily && _analysis == null) {
          _analysis = data;
          _analysisDate = a.createdAt;
          _timeRange = data['time_range'] ?? _timeRange;
        }
      } catch (_) {}
    }
    if (mounted) setState(() {});
  }

  void _runDemoAnalysis() {
    setState(() {
      _loading = false;
      _loadingDaily = false;
      _analysisDate = DateTime.now();
      _dailyReportDate = DateTime.now();
      _showDeepDive = true;
      _demoAnalyticsStep = 2; // Advance to showcasing generated sections
      _dailyReport = {
        'report_date': 'Today, ${DateFormat('MMM d').format(DateTime.now())}',
        'daily_score': 92,
        'score_label': 'Peak Momentum 🔥',
        'summary': 'Flawless morning routine! Logged 45 minutes of Deep Work and a 5.2 km run before 10 AM.',
        'completed_habits': [
          'Morning Run: 5.2 km (Pace 5:35/km, Soreness 2/10)',
          'Hydration: 6 of 8 glasses logged',
          'Deep Work: 45 min sprint completed',
        ],
        'pending_or_missed': [
          'Evening Meditation (Scheduled 9:00 PM)',
        ],
        'coach_insight': 'Your cardiovascular capacity is pacing ahead of your marathon prep timeline. Given your soreness dropped to 2/10, prioritize tonight\'s hydration and mobility work to keep this momentum.',
        'action_items': [
          'Drink 2 more glasses of water before dinner',
          'Complete 10 min wind-down stretch tonight',
        ],
      };
      _analysis = {
        'summary': 'Your recorded Sleep Duration strongly correlates with high Workout Intensity (+38%) and morning Focus Rating (+42%). Maintaining evening wind-downs directly predicts an 85% goal milestone achievement rate.',
        'deep_dive': '### 🔍 Multi-Metric Deep Dive & Habit Stacking\n\n'
            '1. **Optimal Performance Window:**\n'
            '   * Data indicates that sleeping between **10:30 PM – 6:30 AM** (7.5–8.0 hrs) yields peak energy and mental clarity.\n\n'
            '2. **The Habit Loop Synergy:**\n'
            '   * Scheduling **Deep Work Sessions** before noon is **2.4x more consistent** on days following logged morning workouts.\n\n'
            '3. **Actionable Recommendations:**\n'
            '   * Set a 7-day consistency target goal for **Sleep (7.5+ hrs)** to compound your streak multiplier and unlock Trophy Road milestones 🏆!',
        'correlations': [
          {
            'variable1': 'Sleep Quality',
            'variable2': 'Workout Intensity',
            'var1_icon_key': 'mindfulness',
            'var2_icon_key': 'fitness',
            'strength': 'Strong Positive (+0.88)',
            'description': 'Higher sleep quality ratings (4+ stars) directly elevate physical training performance and endurance.',
          },
          {
            'variable1': 'Deep Work Hours',
            'variable2': 'Screen Time',
            'var1_icon_key': 'productivity',
            'var2_icon_key': 'other',
            'strength': 'Strong Negative (-0.74)',
            'description': 'Unscheduled evening screen time inversely impacts next-day deep study focus and completion.',
          },
          {
            'variable1': 'Budget Consistency',
            'variable2': 'Coffee / Dining Out',
            'var1_icon_key': 'finance',
            'var2_icon_key': 'other',
            'strength': 'Strong Negative (-0.81)',
            'description': 'Unplanned weekday coffee purchases account for 78% of variable budget variance.',
          },
        ],
        'trends': [
          {
            'metric': 'Workout Consistency',
            'direction': 'up',
            'percentage': '+28% (4.5x/wk)',
            'description': 'Training volume has steadily climbed over the last 30-day period.',
          },
          {
            'metric': 'Average Sleep Time',
            'direction': 'up',
            'percentage': '7.8 hrs (+12%)',
            'description': 'Rest duration stabilized above the recommended 7.5 hr threshold.',
          },
        ],
        'created_at': DateTime.now().toIso8601String(),
      };
    });
  }

  Future<void> _handleAnalysisRequest(BuildContext context, VoidCallback onGranted, {bool isDailyReport = false}) async {
    final appState = Provider.of<AppState>(context, listen: false);

    // 1. Verify we have enough entries FIRST, before showing ads or paywalls
    final minRequired = isDailyReport ? 1 : 4;
    if (appState.recentEntries.length < minRequired) {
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
          content: Text(
            isDailyReport
                ? 'Please log at least one habit entry today across your trackers to generate your daily report!\n\nOnce logged, tap Generate Daily Report again.'
                : 'To generate a meaningful AI analysis, you need to log at least 4 entries across all trackers first.\n\nPlease log a few entries and try again!',
            style: const TextStyle(fontSize: 14, height: 1.4),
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
        title: Row(
          children: [
            const Icon(Icons.video_library_rounded, color: Colors.amber),
            const SizedBox(width: 10),
            Text(
              isDailyReport ? 'Unlock Daily Report' : 'Watch Ad to Generate',
              style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 18),
            ),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              isDailyReport
                  ? 'You are about to watch a short video ad to unlock today\'s AI Daily Performance Report.'
                  : 'You are about to watch a short video ad to unlock your AI analysis.',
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
                      'AI Reports & Analyses are 100% Unlimited for free users with video ads!',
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
            child: Text('Cancel', style: TextStyle(color: colors.onSurfaceVariant)),
          ),
          ElevatedButton(
            onPressed: () async {
              Navigator.pop(ctx);
              _showAdwallAndExecute(onGranted);
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: colors.primary,
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            ),
            child: const Text('Watch Ad', style: TextStyle(fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    );
  }

  void _showAdwallAndExecute(VoidCallback onGranted) async {
    final bool adSuccess = await AdService.instance.showRewardedAd(
      onRewardEarned: () {},
      onFailed: () {},
    );

    if (adSuccess) {
      onGranted();
      return;
    }

    // No ad could be shown (no fill / offline / SDK error). Proceed only within
    // a small daily allowance, so an AdMob outage is not unlimited free AI.
    if (!mounted) return;
    final bool passAvailable = await AiQuotaService.instance.tryConsumeAdFreePass();
    if (!mounted) return;
    if (passAvailable) {
      FlexiUI.showSnackBar(
        context,
        message: 'No ad available right now — continuing for free this time.',
        backgroundColor: Colors.orange,
      );
      onGranted();
    } else {
      FlexiUI.showSnackBar(
        context,
        message: 'No ads available right now. Please try again in a few minutes.',
        backgroundColor: Colors.red,
      );
    }
  }

  Future<void> _fetchAndGenerateDailyReport({bool force = false}) async {
    final appState = Provider.of<AppState>(context, listen: false);

    setState(() {
      _loadingDaily = true;
    });

    try {
      final now = DateTime.now();
      final dayCutoff = DateTime(now.year, now.month, now.day).subtract(const Duration(hours: 4));

      final List<Map<String, dynamic>> todayLogs = [];
      for (var t in appState.trackers) {
        final entries = await appState.getEntries(t.id);
        final recent = entries.where((e) => e.createdAt.isAfter(dayCutoff)).toList();
        for (var e in recent) {
          todayLogs.add({
            'tracker_name': t.name,
            'logged_at': DateFormat('HH:mm').format(e.createdAt),
            'values': e.values,
          });
        }
      }

      // If nothing found in the last 24h, take the most recent 5 entries so the user still gets a report
      if (todayLogs.isEmpty && appState.recentEntries.isNotEmpty) {
        for (var e in appState.recentEntries.take(5)) {
          final t = appState.trackers.cast<Tracker?>().firstWhere(
            (tr) => tr!.id == e.trackerId,
            orElse: () => null,
          );
          todayLogs.add({
            'tracker_name': t?.name ?? 'Habit Log',
            'logged_at': DateFormat('MMM d, HH:mm').format(e.createdAt),
            'values': e.values,
          });
        }
      }

      if (todayLogs.isEmpty) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('No habit entries found to summarize. Please log at least one tracker entry first!'),
          ),
        );
        setState(() => _loadingDaily = false);
        return;
      }

      final activeTrackers = appState.trackers.map((t) => {
        'name': t.name,
        'is_core': t.isCore,
        'streak': t.currentStreak,
        'fields': t.fields.map((f) => f.label).toList(),
      }).toList();

      final res = await AIService.generateDailyReport(
        todayLogs: todayLogs,
        allActiveTrackers: activeTrackers,
        isPro: appState.isPro,
      );

      if (mounted) {
        final now = DateTime.now();
        // 1. Save to SQLite database via AppState
        await appState.saveAnalysisResult(res, type: 'daily');

        // 2. Save directly to physical device files (.md and .json)
        final savedFile = await AnalysisFileService.saveDailyReportToFile(res, now);

        // 3. Save into FlexiAgent persistent memory
        await AgentMemoryService.instance.recordDailyReportMemory(res, now);

        setState(() {
          _dailyReport = res;
          _dailyReportDate = now;
        });

        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: const Row(
              children: [
                Icon(Icons.check_circle_rounded, color: Colors.greenAccent, size: 18),
                SizedBox(width: 8),
                Expanded(child: Text('Daily Report saved on device & synced with Felix!')),
              ],
            ),
            action: SnackBarAction(
              label: 'Share',
              textColor: Colors.amberAccent,
              onPressed: () => AnalysisFileService.shareFile(savedFile),
            ),
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        FlexiUI.showErrorSnackBar(context, message: ErrorMapper.map(e));
      }
    } finally {
      if (mounted) {
        setState(() => _loadingDaily = false);
      }
    }
  }

  Future<void> _fetchAndAnalyze(String range, {bool force = false}) async {
    final appState = Provider.of<AppState>(context, listen: false);

    setState(() {
      _loading = true;
    });

    try {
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

      final activeTrackerData = [];
      final maxPerTracker = appState.isPro ? 60 : 30;
      for (var t in trackers) {
        if (trackerEntries.containsKey(t.id)) {
          activeTrackerData.add({
            'tracker_name': t.name,
            'description': t.description,
            'entries': trackerEntries[t.id]!
                .take(maxPerTracker)
                .map(
                  (e) => {
                    'date': DateFormat('MM-dd HH:mm').format(e.createdAt),
                    ...e.values,
                  },
                )
                .toList(),
          });
        }
      }

      if (!mounted) return;

      final res = await AIService.generateAnalysis(
        activeTrackerData,
        range,
        appState.isPro,
      );

      if (mounted) {
        final now = DateTime.now();
        // 1. Save to SQLite database via AppState
        await appState.saveAnalysisResult(res, type: 'period', timeRange: range);

        // 2. Save directly to physical device files (.md and .json)
        final savedFile = await AnalysisFileService.savePeriodAnalysisToFile(res, range, now);

        // 3. Save into FlexiAgent persistent memory
        await AgentMemoryService.instance.recordPeriodAnalysisMemory(res, range, now);

        setState(() {
          _analysis = res;
          _analysisDate = now;
          _timeRange = range;
        });

        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: const Row(
              children: [
                Icon(Icons.check_circle_rounded, color: Colors.greenAccent, size: 18),
                SizedBox(width: 8),
                Expanded(child: Text('Analysis saved on device & synced with Felix!')),
              ],
            ),
            action: SnackBarAction(
              label: 'Share',
              textColor: Colors.amberAccent,
              onPressed: () => AnalysisFileService.shareFile(savedFile),
            ),
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        FlexiUI.showErrorSnackBar(context, message: ErrorMapper.map(e));
      }
    } finally {
      if (mounted) {
        setState(() {
          _loading = false;
        });
      }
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
    return Container(
      key: _timeRangeKey,
      child: AppHorizontalScrollView(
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
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).extension<AppThemeColors>()!;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final appState = Provider.of<AppState>(context);

    return SakuraBackground(
      isEnabled: appState.activeTheme == 'blossom',
      child: Scaffold(
        backgroundColor: appState.activeTheme == 'blossom' ? Colors.transparent : (isDark ? colors.surfaceContainerLowest : Colors.white),
        appBar: AppBar(
          title: const Text(
            'AI Performance & Reports',
            style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18),
          ),
          actions: [
            IconButton(
              icon: const Icon(Icons.history_rounded),
              tooltip: 'Saved Reports & Device Files',
              onPressed: () {
                showAnalysisHistoryModal(
                  context: context,
                  onSelect: (selected) {
                    try {
                      final data = jsonDecode(selected.analysisData);
                      final isDaily = data['analysis_type'] == 'daily' || data.containsKey('daily_score');
                      setState(() {
                        if (isDaily) {
                          _viewMode = 'daily';
                          _dailyReport = data;
                          _dailyReportDate = selected.createdAt;
                        } else {
                          _viewMode = 'period';
                          _analysis = data;
                          _analysisDate = selected.createdAt;
                          _timeRange = data['time_range'] ?? _timeRange;
                        }
                      });
                    } catch (_) {}
                  },
                );
              },
            ),
            IconButton(
              key: _refreshBtnKey,
              icon: (_loading || _loadingDaily)
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.refresh),
              onPressed: (_loading || _loadingDaily)
                  ? null
                  : () {
                      if (widget.isDemoMode) {
                        _runDemoAnalysis();
                      } else if (_viewMode == 'daily') {
                        _handleAnalysisRequest(context, () {
                          _fetchAndGenerateDailyReport(force: true);
                        }, isDailyReport: true);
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
              controller: _scrollController,
              padding: EdgeInsets.only(
                left: 16,
                right: 16,
                top: 16,
                bottom: 120 + MediaQuery.of(context).padding.bottom,
              ),
              children: [
                _buildViewModeToggle(colors, isDark),
                if (_viewMode == 'daily')
                  _buildDailyReportContent(colors, isDark)
                else ...[
                  _buildTimeRangeButtons(),
                  const SizedBox(height: 24),
                  _buildPeriodTrendsContent(colors, isDark),
                ],
              ],
            ),
            if (widget.isDemoMode)
              _buildDemoAnalyticsOverlay(colors, isDark),
          ],
        ),
      ),
    );
  }

  Widget _buildViewModeToggle(AppThemeColors colors, bool isDark) {
    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      decoration: BoxDecoration(
        color: isDark ? colors.surfaceContainerLow : Colors.grey[200],
        borderRadius: BorderRadius.circular(16),
      ),
      padding: const EdgeInsets.all(4),
      child: Row(
        children: [
          Expanded(
            child: GestureDetector(
              onTap: () => setState(() => _viewMode = 'daily'),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 200),
                padding: const EdgeInsets.symmetric(vertical: 10),
                decoration: BoxDecoration(
                  color: _viewMode == 'daily' ? colors.primary : Colors.transparent,
                  borderRadius: BorderRadius.circular(12),
                  boxShadow: _viewMode == 'daily'
                      ? [
                          BoxShadow(
                            color: colors.primary.withValues(alpha: 0.3),
                            blurRadius: 6,
                            offset: const Offset(0, 2),
                          ),
                        ]
                      : null,
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(
                      Icons.wb_sunny_rounded,
                      size: 16,
                      color: _viewMode == 'daily' ? Colors.white : (isDark ? Colors.grey[400] : Colors.grey[700]),
                    ),
                    const SizedBox(width: 6),
                    Text(
                      'Daily Report',
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 13,
                        color: _viewMode == 'daily' ? Colors.white : (isDark ? Colors.grey[400] : Colors.grey[700]),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          Expanded(
            child: GestureDetector(
              onTap: () => setState(() => _viewMode = 'period'),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 200),
                padding: const EdgeInsets.symmetric(vertical: 10),
                decoration: BoxDecoration(
                  color: _viewMode == 'period' ? colors.primary : Colors.transparent,
                  borderRadius: BorderRadius.circular(12),
                  boxShadow: _viewMode == 'period'
                      ? [
                          BoxShadow(
                            color: colors.primary.withValues(alpha: 0.3),
                            blurRadius: 6,
                            offset: const Offset(0, 2),
                          ),
                        ]
                      : null,
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(
                      Icons.insights_rounded,
                      size: 16,
                      color: _viewMode == 'period' ? Colors.white : (isDark ? Colors.grey[400] : Colors.grey[700]),
                    ),
                    const SizedBox(width: 6),
                    Text(
                      'Period Trends',
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 13,
                        color: _viewMode == 'period' ? Colors.white : (isDark ? Colors.grey[400] : Colors.grey[700]),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildDailyReportContent(AppThemeColors colors, bool isDark) {
    if (_loadingDaily) {
      return Padding(
        padding: const EdgeInsets.only(top: 64),
        child: FelixEvaluatingOrb(
          colors: colors,
          isDark: isDark,
          title: 'Felix is evaluating today\'s habit momentum',
          subtitle: 'Synthesizing logs, calories, workouts & progress',
        ),
      );
    }

    if (_dailyReport == null) {
      return Padding(
        padding: const EdgeInsets.only(top: 24),
        child: Center(
          child: Column(
            children: [
              Container(
                padding: const EdgeInsets.all(24),
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: [
                      Colors.amber.withValues(alpha: 0.2),
                      colors.primary.withValues(alpha: 0.1),
                    ],
                  ),
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.wb_sunny_rounded,
                  size: 64,
                  color: Colors.amber,
                ),
              ),
              const SizedBox(height: 24),
              Text(
                'Today\'s Habit Briefing',
                style: TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.bold,
                  color: isDark ? Colors.white : Colors.black,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                'Generate an executive summary of today\'s logs, momentum score,\nmissed habits, and coach advice powered by Felix.',
                style: TextStyle(
                  color: isDark ? Colors.grey[400] : Colors.grey[600],
                  height: 1.4,
                ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 28),
              ElevatedButton.icon(
                onPressed: () {
                  if (widget.isDemoMode) {
                    _runDemoAnalysis();
                  } else {
                    _handleAnalysisRequest(context, () {
                      _fetchAndGenerateDailyReport();
                    }, isDailyReport: true);
                  }
                },
                icon: const Icon(Icons.auto_awesome, color: Colors.white),
                label: const Text(
                  'Generate Daily Report',
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
                ),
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
                  elevation: 3,
                ),
              ),
              const SizedBox(height: 36),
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
                        const Icon(Icons.psychology_rounded, color: Colors.amber, size: 20),
                        const SizedBox(width: 8),
                        Text(
                          'Consistent Memory & Brain',
                          style: TextStyle(
                            fontWeight: FontWeight.bold,
                            color: isDark ? Colors.white : Colors.black,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'The Daily Report connects directly with Felix\'s memory. It evaluates today\'s progress against your target weight, training horizons, and personal routine.',
                      style: TextStyle(
                        fontSize: 12,
                        height: 1.4,
                        color: isDark ? Colors.grey[400] : Colors.grey[600],
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      );
    }

    final score = (_dailyReport!['daily_score'] as num?)?.toInt() ?? 85;
    final scoreLabel = (_dailyReport!['score_label'] ?? 'Great Consistency').toString();
    final summary = (_dailyReport!['summary'] ?? '').toString();
    final completed = (_dailyReport!['completed_habits'] as List?)?.map((e) => e.toString()).toList() ?? [];
    final pending = (_dailyReport!['pending_or_missed'] as List?)?.map((e) => e.toString()).toList() ?? [];
    final coachInsight = (_dailyReport!['coach_insight'] ?? '').toString();
    final actionItems = (_dailyReport!['action_items'] as List?)?.map((e) => e.toString()).toList() ?? [];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Date & Action bar
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Row(
              children: [
                const Icon(Icons.wb_sunny_rounded, color: Colors.amber, size: 20),
                const SizedBox(width: 8),
                Text(
                  _dailyReportDate != null
                      ? DateFormat('EEEE, MMM d • h:mm a').format(_dailyReportDate!)
                      : (_dailyReport!['report_date']?.toString() ?? DateFormat('EEEE, MMM d').format(DateTime.now())),
                  style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                ),
              ],
            ),
            Row(
              children: [
                IconButton(
                  tooltip: 'Share / Export (.md)',
                  icon: const Icon(Icons.share_rounded, size: 18),
                  onPressed: () async {
                    final file = await AnalysisFileService.saveDailyReportToFile(
                      _dailyReport!,
                      _dailyReportDate ?? DateTime.now(),
                    );
                    AnalysisFileService.shareFile(file);
                  },
                ),
                TextButton.icon(
                  onPressed: () {
                    _handleAnalysisRequest(context, () {
                      _fetchAndGenerateDailyReport(force: true);
                    }, isDailyReport: true);
                  },
                  icon: const Icon(Icons.refresh_rounded, size: 16),
                  label: const Text('Update', style: TextStyle(fontSize: 12)),
                ),
              ],
            ),
          ],
        ),
        const SizedBox(height: 12),

        // Score Hero Card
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
                blurRadius: 12,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    width: 60,
                    height: 60,
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.2),
                      shape: BoxShape.circle,
                      border: Border.all(color: Colors.white.withValues(alpha: 0.4), width: 2),
                    ),
                    child: Center(
                      child: Text(
                        '$score',
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 22,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.2),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Text(
                            scoreLabel,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 11,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          summary,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 13,
                            height: 1.35,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 20),

        // Completed vs Pending Habits
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Completed
            Expanded(
              child: Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: isDark ? colors.surfaceContainerLowest : Colors.white,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: Colors.green.withValues(alpha: 0.3)),
                  boxShadow: isDark ? [] : colors.ambientShadow,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        const Icon(Icons.check_circle_rounded, color: Colors.green, size: 16),
                        const SizedBox(width: 6),
                        Text(
                          'Completed (${completed.length})',
                          style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Colors.green),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    if (completed.isEmpty)
                      const Text('No completions yet', style: TextStyle(fontSize: 11, color: Colors.grey))
                    else
                      ...completed.map((c) => Padding(
                        padding: const EdgeInsets.only(bottom: 4),
                        child: Text('• $c', style: const TextStyle(fontSize: 11, height: 1.3)),
                      )),
                  ],
                ),
              ),
            ),
            const SizedBox(width: 12),
            // Pending / Missed
            Expanded(
              child: Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: isDark ? colors.surfaceContainerLowest : Colors.white,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: Colors.amber.withValues(alpha: 0.3)),
                  boxShadow: isDark ? [] : colors.ambientShadow,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        const Icon(Icons.schedule_rounded, color: Colors.amber, size: 16),
                        const SizedBox(width: 6),
                        Text(
                          'Pending (${pending.length})',
                          style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Colors.amber),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    if (pending.isEmpty)
                      const Text('All habits logged! 🎉', style: TextStyle(fontSize: 11, color: Colors.green))
                    else
                      ...pending.map((p) => Padding(
                        padding: const EdgeInsets.only(bottom: 4),
                        child: Text('• $p', style: const TextStyle(fontSize: 11, height: 1.3)),
                      )),
                  ],
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 20),

        // FlexiAgent Coach Insight
        if (coachInsight.isNotEmpty) ...[
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: isDark ? colors.surfaceContainerLowest : Colors.white,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: colors.primary.withValues(alpha: 0.3)),
              boxShadow: isDark ? [] : colors.ambientShadow,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(Icons.psychology_rounded, color: colors.primary, size: 20),
                    const SizedBox(width: 8),
                    const Text(
                      'Felix Coaching Feedback',
                      style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Text(
                  coachInsight,
                  style: TextStyle(
                    fontSize: 13,
                    height: 1.45,
                    color: isDark ? Colors.grey[300] : Colors.grey[800],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),
        ],

        // Tomorrow's Action Items
        if (actionItems.isNotEmpty) ...[
          Container(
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
                  children: [
                    const Icon(Icons.task_alt_rounded, color: Colors.blueAccent, size: 20),
                    const SizedBox(width: 8),
                    Text(
                      'Recommendations & Next Steps',
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 14,
                        color: isDark ? Colors.white : Colors.black87,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                ...actionItems.map((item) => Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Icon(Icons.arrow_right_rounded, size: 20, color: Colors.blueAccent),
                      const SizedBox(width: 4),
                      Expanded(
                        child: Text(
                          item,
                          style: TextStyle(
                            fontSize: 13,
                            height: 1.35,
                            color: isDark ? Colors.grey[300] : Colors.grey[800],
                          ),
                        ),
                      ),
                    ],
                  ),
                )),
              ],
            ),
          ),
          const SizedBox(height: 32),
        ],
      ],
    );
  }

  Widget _buildPeriodTrendsContent(AppThemeColors colors, bool isDark) {
    if (_loading) {
      return Padding(
        padding: const EdgeInsets.only(top: 64),
        child: FelixEvaluatingOrb(
          colors: colors,
          isDark: isDark,
          title: 'Felix is discovering correlations',
          subtitle: 'Analyzing multi-variable patterns across your habits',
        ),
      );
    }

    if (_analysis == null) {
      return Padding(
        padding: const EdgeInsets.only(top: 32),
        child: Center(
          child: Column(
            children: [
              Container(
                padding: const EdgeInsets.all(24),
                decoration: BoxDecoration(
                  color: colors.primary.withValues(alpha: 0.1),
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  Icons.psychology,
                  size: 64,
                  color: colors.primary,
                ),
              ),
              const SizedBox(height: 24),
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
                key: _generateBtnKey,
                onPressed: () {
                  if (widget.isDemoMode) {
                    _runDemoAnalysis();
                  } else {
                    _handleAnalysisRequest(context, () {
                      _fetchAndAnalyze(_timeRange);
                    });
                  }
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
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // AI Insights
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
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
            IconButton(
              tooltip: 'Share / Export Analysis (.md)',
              icon: const Icon(Icons.share_rounded, size: 20),
              onPressed: () async {
                final file = await AnalysisFileService.savePeriodAnalysisToFile(
                  _analysis!,
                  _timeRange,
                  _analysisDate ?? DateTime.now(),
                );
                AnalysisFileService.shareFile(file);
              },
            ),
          ],
        ),
        const SizedBox(height: 16),
        Container(
          key: _trendsSectionKey,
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
                    'Targeted Insights: ${_timeRangeLabels[_timeRange] ?? _timeRange}',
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
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                  height: 1.35,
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
              data: _analysis!['deep_dive'].toString(),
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

        // Correlations Section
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
          ...(_analysis!['correlations'] as List).asMap().entries.map((entry) {
            final index = entry.key;
            final corr = entry.value;
            final var1 = (corr['variable1'] ?? corr['factors']?[0] ?? 'Metric A').toString();
            final var2 = (corr['variable2'] ?? corr['factors']?[1] ?? 'Metric B').toString();
            final strengthStr = (corr['strength'] ?? 'Moderate').toString();
            final desc = (corr['description'] ?? corr['explanation'] ?? '').toString();

            return Container(
              key: index == 0 ? _correlationsSectionKey : null,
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
                              color: isDark ? Colors.grey[800] : Colors.grey[100],
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Text(
                              analysisIcons[corr['var1_icon_key']] ?? '📊',
                              style: const TextStyle(fontSize: 16),
                            ),
                          ),
                          Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 8),
                            child: Icon(Icons.sync_alt, size: 16, color: Colors.grey[400]),
                          ),
                          Container(
                            padding: const EdgeInsets.all(8),
                            decoration: BoxDecoration(
                              color: isDark ? Colors.grey[800] : Colors.grey[100],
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
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                        decoration: BoxDecoration(
                          color: Colors.green.withValues(alpha: 0.1),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Text(
                          strengthStr,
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
                    '$var1 ↔ $var2',
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      color: isDark ? Colors.white : Colors.black,
                    ),
                  ),
                  if (desc.isNotEmpty) ...[
                    const SizedBox(height: 4),
                    Text(
                      desc,
                      style: TextStyle(
                        fontSize: 12,
                        color: isDark ? Colors.grey[400] : Colors.grey[600],
                      ),
                    ),
                  ],
                ],
              ),
            );
          }),
        ],

        const SizedBox(height: 24),

        // Trends Section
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
                            (trend['metric'] ?? '').toString().toUpperCase(),
                            style: TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.bold,
                              color: isDark ? Colors.grey[500] : Colors.grey[400],
                            ),
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        Icon(icon, color: iconColor, size: 20),
                      ],
                    ),
                    if (trend['percentage'] != null)
                      Text(
                        trend['percentage'].toString(),
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                          color: isDark ? Colors.white : Colors.black,
                        ),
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
      ],
    );
  }

  Widget _buildDemoAnalyticsOverlay(AppThemeColors colors, bool isDark) {
    if (_analysis == null) {
      if (_demoAnalyticsStep == 0) {
        return SpotlightChalkOverlay(
          targetKey: _timeRangeKey,
          spotlightRadius: 20.0,
          spotlightPadding: 6.0,
          stepBadge: 'Step 1/3',
          chalkColor: colors.primary,
          bannerColor: isDark ? const Color(0xFF1E1E2C) : Colors.white,
          bannerTextColor: colors.onSurface,
          bannerPosition: SpotlightBannerPosition.bottom,
          overlayColor: isDark ? const Color(0x99000000) : Colors.black.withValues(alpha: 0.32),
          title: 'Date Period Selector',
          description: 'Filter your habit entries across 7 Days, 30 Days, 90 Days, or All-Time. This allows AI to spot both short-term behavioral shifts and long-term habit patterns.',
          actionWidget: ElevatedButton.icon(
            onPressed: () => setState(() => _demoAnalyticsStep = 1),
            icon: const Icon(Icons.arrow_forward_rounded, size: 16),
            label: const Text('Next: Explore Generator ➔', style: TextStyle(fontWeight: FontWeight.bold)),
            style: ElevatedButton.styleFrom(
              backgroundColor: colors.primary,
              foregroundColor: Colors.white,
              minimumSize: const Size.fromHeight(38),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
            ),
          ),
          onClose: () => Navigator.pop(context, true),
        );
      } else {
        return SpotlightChalkOverlay(
          targetKey: _generateBtnKey,
          spotlightRadius: 16.0,
          spotlightPadding: 8.0,
          stepBadge: 'Step 2/3',
          chalkColor: Colors.amber,
          bannerColor: isDark ? const Color(0xFF1E1E2C) : Colors.white,
          bannerTextColor: colors.onSurface,
          bannerPosition: SpotlightBannerPosition.top,
          overlayColor: isDark ? const Color(0x99000000) : Colors.black.withValues(alpha: 0.32),
          title: 'Generate AI Correlation Analysis',
          description: 'Tap the "Generate Analysis" button below to run deep multi-metric correlation detection across your habit logs!',
          onClose: () => Navigator.pop(context, true),
        );
      }
    } else {
      if (_demoAnalyticsStep == 2) {
        return SpotlightChalkOverlay(
          targetKey: _trendsSectionKey,
          spotlightRadius: 20.0,
          spotlightPadding: 8.0,
          stepBadge: 'Step 3/4',
          chalkColor: colors.primary,
          bannerColor: isDark ? const Color(0xFF1E1E2C) : Colors.white,
          bannerTextColor: colors.onSurface,
          bannerPosition: SpotlightBannerPosition.bottom,
          overlayColor: isDark ? const Color(0x99000000) : Colors.black.withValues(alpha: 0.32),
          title: 'AI Insights & Deep Dive Summary',
          description: 'AI highlights your top behavioral patterns, peak performance hours, and actionable habit stacking recommendations. Tap "Read Deep Dive" anytime for full reports!',
          actionWidget: ElevatedButton.icon(
            onPressed: () {
              setState(() => _demoAnalyticsStep = 3);
              WidgetsBinding.instance.addPostFrameCallback((_) {
                if (_scrollController.hasClients) {
                  _scrollController.animateTo(
                    380.0,
                    duration: const Duration(milliseconds: 350),
                    curve: Curves.easeOutCubic,
                  );
                }
              });
            },
            icon: const Icon(Icons.arrow_forward_rounded, size: 16),
            label: const Text('Next: View Correlations ➔', style: TextStyle(fontWeight: FontWeight.bold)),
            style: ElevatedButton.styleFrom(
              backgroundColor: colors.primary,
              foregroundColor: Colors.white,
              minimumSize: const Size.fromHeight(38),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
            ),
          ),
          onClose: () => Navigator.pop(context, true),
        );
      } else {
        return SpotlightChalkOverlay(
          targetKey: _correlationsSectionKey,
          spotlightRadius: 16.0,
          spotlightPadding: 8.0,
          stepBadge: 'Final Step',
          chalkColor: Colors.purpleAccent,
          bannerColor: isDark ? const Color(0xFF1E1E2C) : Colors.white,
          bannerTextColor: colors.onSurface,
          bannerPosition: SpotlightBannerPosition.top,
          overlayColor: isDark ? const Color(0x99000000) : Colors.black.withValues(alpha: 0.32),
          title: 'Multi-Metric Correlation Matrix',
          description: 'Inspect exact statistical strengths between different habits (e.g., Sleep Quality vs Workout Intensity) to optimize your daily routine!',
          actionWidget: ElevatedButton.icon(
            onPressed: () => Navigator.pop(context, true),
            icon: const Icon(Icons.check_circle_rounded, size: 18),
            label: const Text('Complete AI Guide & Return to Tour ➔', style: TextStyle(fontWeight: FontWeight.bold)),
            style: ElevatedButton.styleFrom(
              backgroundColor: colors.primary,
              foregroundColor: Colors.white,
              minimumSize: const Size.fromHeight(38),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
            ),
          ),
          onClose: () => Navigator.pop(context, true),
        );
      }
    }
  }
}
