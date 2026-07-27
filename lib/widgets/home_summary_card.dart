import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../providers/app_state.dart';
import '../utils/theme.dart';
import 'galaxy_quest_view.dart';
import 'sakura_background.dart';

class HomeSummaryCard extends StatefulWidget {
  final GlobalKey? summaryCardKey;
  final int totalEntries;
  final List<int> entriesPerDay;
  final int maxEntries;
  final int trend;

  const HomeSummaryCard({
    Key? key,
    this.summaryCardKey,
    required this.totalEntries,
    required this.entriesPerDay,
    required this.maxEntries,
    required this.trend,
  }) : super(key: key);

  @override
  State<HomeSummaryCard> createState() => _HomeSummaryCardState();
}

class _HomeSummaryCardState extends State<HomeSummaryCard> {
  // 'chart' or 'galaxy'
  String _currentMode = 'galaxy';
  int _testStreakOffset = 0;
  bool _isFullCardMode = false;
  bool _showOverlayControls = true;
  Timer? _hideControlsTimer;

  @override
  void initState() {
    super.initState();
    _loadSavedMode();
  }

  @override
  void dispose() {
    _hideControlsTimer?.cancel();
    super.dispose();
  }

  Future<void> _loadSavedMode() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      setState(() {
        _currentMode = prefs.getString('home_summary_card_mode') ?? 'galaxy';
      });
    } catch (_) {}
  }

  Future<void> _setMode(String mode) async {
    setState(() => _currentMode = mode);
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('home_summary_card_mode', mode);
    } catch (_) {}
  }

  void _toggleFullCardMode() {
    setState(() {
      _isFullCardMode = !_isFullCardMode;
      _showOverlayControls = true;
    });
    if (_isFullCardMode) {
      _resetHideTimer();
    } else {
      _hideControlsTimer?.cancel();
    }
  }

  void _onCardTap() {
    if (_isFullCardMode) {
      setState(() {
        _showOverlayControls = !_showOverlayControls;
      });
      if (_showOverlayControls) {
        _resetHideTimer();
      } else {
        _hideControlsTimer?.cancel();
      }
    }
  }

  void _resetHideTimer() {
    _hideControlsTimer?.cancel();
    _hideControlsTimer = Timer(const Duration(seconds: 4), () {
      if (mounted && _isFullCardMode) {
        setState(() {
          _showOverlayControls = false;
        });
      }
    });
  }

  void _showGalaxyProgressDialog(BuildContext context, int streakDays, String activeTheme) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final isBlossom = activeTheme == 'blossom';
    final stage = streakDays == 0 ? 1 : ((streakDays - 1) ~/ 7) + 1;
    final daysInCurrentLevel = streakDays == 0 ? 0 : ((streakDays - 1) % 7) + 1;
    final remainingDays = 7 - daysInCurrentLevel;

    final dialogTitle = isBlossom
        ? 'Blossom Garden • Stage $stage'
        : 'Galaxy Explorer • Stage $stage';

    final milestoneTitle = isBlossom
        ? 'Golden Blossom Milestone'
        : 'Warp Portal Milestone';

    final messageText = isBlossom
        ? (remainingDays == 0
            ? '🎉 You bloomed all 7 flowers! Your next log will flutter your butterfly into Stage ${stage + 1}!'
            : 'Log your trackers for $remainingDays more active day${remainingDays > 1 ? "s" : ""} to bloom all 7 flowers and reach Stage ${stage + 1}!')
        : (remainingDays == 0
            ? '🎉 You unlocked all 7 planets! Your next log will warp you into Stage ${stage + 1}!'
            : 'Log your trackers for $remainingDays more active day${remainingDays > 1 ? "s" : ""} to unlock all 7 planets and reach Stage ${stage + 1}!');

    showDialog(
      context: context,
      builder: (ctx) => Dialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        child: Container(
          padding: const EdgeInsets.all(24),
          decoration: BoxDecoration(
            color: isDark ? const Color(0xFF1E1E2E) : Colors.white,
            borderRadius: BorderRadius.circular(24),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: isBlossom
                      ? const Color(0xFFFFB7C5).withValues(alpha: 0.3)
                      : Colors.amber.withValues(alpha: 0.2),
                  shape: BoxShape.circle,
                ),
                child: Text(
                  isBlossom
                      ? '🦋'
                      : ['🚀', '🛸', '🛰️', '✈️', '🌌'][(stage - 1) % 5],
                  style: const TextStyle(fontSize: 36),
                ),
              ),
              const SizedBox(height: 16),
              Text(
                dialogTitle,
                style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 8),
              Text(
                'Active Progress: $streakDays Days Logged 🔥',
                style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: Colors.grey),
              ),
              const SizedBox(height: 16),
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: isDark ? Colors.grey[900] : Colors.grey[100],
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Column(
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(milestoneTitle, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold)),
                        Text('$daysInCurrentLevel / 7 Days', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Colors.blueAccent)),
                      ],
                    ),
                    const SizedBox(height: 8),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(6),
                      child: LinearProgressIndicator(
                        value: (daysInCurrentLevel / 7.0).clamp(0.0, 1.0),
                        minHeight: 8,
                        backgroundColor: Colors.grey[300],
                        valueColor: AlwaysStoppedAnimation<Color>(
                          isBlossom ? const Color(0xFFFF69B4) : Colors.cyanAccent,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              Text(
                messageText,
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 12.5, height: 1.4, color: Colors.grey),
              ),
              const SizedBox(height: 20),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  onPressed: () => Navigator.pop(ctx),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: isBlossom ? const Color(0xFFFF69B4) : Theme.of(context).colorScheme.primary,
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                  ),
                  child: const Text('Keep Exploring!', style: TextStyle(fontWeight: FontWeight.bold)),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final appState = Provider.of<AppState>(context);
    final colors = Theme.of(context).extension<AppThemeColors>()!;
    final isBlossom = appState.activeTheme == 'blossom';

    // Cumulative Active Days Logged Progression (No Reset Punishment!)
    int activeLoggedDays = 0;
    for (var t in appState.trackers) {
      activeLoggedDays = math.max(activeLoggedDays, t.totalLogs);
      activeLoggedDays = math.max(activeLoggedDays, t.currentStreak);
    }
    final effectiveStreakDays = activeLoggedDays + _testStreakOffset;
    final stage = effectiveStreakDays == 0 ? 1 : ((effectiveStreakDays - 1) ~/ 7) + 1;
    final daysInCurrentLevel = effectiveStreakDays == 0 ? 0 : ((effectiveStreakDays - 1) % 7) + 1;

    final titleText = _currentMode == 'galaxy'
        ? (isBlossom ? 'Blossom Garden' : 'Galaxy Quest')
        : 'Weekly Summary';

    final stageBadgeText = isBlossom
        ? '🌸 Blossom Garden • Stage $stage'
        : '🚀 Galaxy Quest • Stage $stage';

    final progressBadgeText = isBlossom
        ? '$daysInCurrentLevel/7 Bloomed'
        : '$daysInCurrentLevel/7 Planets';

    return GestureDetector(
      onTap: _onCardTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 300),
        decoration: BoxDecoration(
          gradient: LinearGradient(
            colors: [colors.primary, colors.primary],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
          borderRadius: BorderRadius.circular(24),
          border: Border.all(
            color: Colors.white.withValues(alpha: 0.38),
            width: 2.2,
          ),
          boxShadow: [
            BoxShadow(
              color: colors.primary.withValues(alpha: 0.25),
              blurRadius: 14,
              spreadRadius: 1,
              offset: const Offset(0, 5),
            ),
          ],
        ),
        child: SakuraCardBackground(
          isEnabled: isBlossom,
          flowerColor: Colors.white,
          stamenColor: Colors.white,
          borderRadius: BorderRadius.circular(24),
          child: Padding(
            padding: (_isFullCardMode && _currentMode == 'galaxy')
                ? EdgeInsets.zero
                : (_isFullCardMode ? const EdgeInsets.symmetric(horizontal: 14, vertical: 10) : const EdgeInsets.all(16)),
            child: Stack(
              children: [
                // Main Content View Switcher
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    SizedBox(height: (_isFullCardMode && _currentMode == 'galaxy') ? 0 : (_isFullCardMode ? 46 : 40)), // Reserved header spacing
                    if (_currentMode == 'galaxy') ...[
                      GalaxyQuestView(
                        streakDays: effectiveStreakDays,
                        activeTheme: appState.activeTheme,
                        isExpanded: _isFullCardMode,
                        onTapSpaceship: () => _showGalaxyProgressDialog(
                          context,
                          effectiveStreakDays,
                          appState.activeTheme,
                        ),
                      ),
                    ] else ...[
                      // Weekly Bar Chart View
                      Padding(
                        padding: const EdgeInsets.only(top: 4.0),
                        child: Text(
                          '${widget.totalEntries} Entries',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: _isFullCardMode ? 22 : 24,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                      SizedBox(height: _isFullCardMode ? 10 : 16),
                      SizedBox(
                        height: _isFullCardMode ? 90 : 64,
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: widget.entriesPerDay.map((count) {
                            final heightPercent = widget.maxEntries > 0
                                ? (count / widget.maxEntries).clamp(0.1, 1.0)
                                : 0.1;
                            final maxH = _isFullCardMode ? 90.0 : 64.0;
                            return AnimatedContainer(
                              duration: const Duration(milliseconds: 500),
                              width: _isFullCardMode ? 12 : 8,
                              height: maxH * heightPercent,
                              decoration: BoxDecoration(
                                color: Colors.white.withValues(
                                  alpha: count == 0 ? 0.3 : 0.8 + (count / widget.maxEntries) * 0.2,
                                ),
                                borderRadius: BorderRadius.circular(4),
                              ),
                            );
                          }).toList(),
                        ),
                      ),
                      SizedBox(height: _isFullCardMode ? 10 : 12),
                      Row(
                        children: [
                          Icon(
                            widget.trend > 0
                                ? Icons.trending_up
                                : widget.trend < 0
                                    ? Icons.trending_down
                                    : Icons.trending_flat,
                            color: Colors.white70,
                            size: 16,
                          ),
                          const SizedBox(width: 4),
                          Text(
                            '${widget.trend > 0 ? "+" : ""}${widget.trend}% vs previous period',
                            style: const TextStyle(
                              color: Colors.white70,
                              fontSize: 12,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ],
                ),

                // Touch-Sensitive Frameless & Distinct Controls Overlay
                Positioned(
                  top: (_isFullCardMode && _currentMode == 'galaxy') ? 10 : 0,
                  left: (_isFullCardMode && _currentMode == 'galaxy') ? 10 : 0,
                  right: (_isFullCardMode && _currentMode == 'galaxy') ? 10 : 0,
                  child: AnimatedOpacity(
                    opacity: (_isFullCardMode && !_showOverlayControls) ? 0.0 : 1.0,
                    duration: const Duration(milliseconds: 250),
                    child: IgnorePointer(
                      ignoring: _isFullCardMode && !_showOverlayControls,
                      child: Container(
                        padding: _isFullCardMode ? const EdgeInsets.symmetric(horizontal: 10, vertical: 6) : EdgeInsets.zero,
                        decoration: _isFullCardMode
                            ? BoxDecoration(
                                color: Colors.black.withValues(alpha: 0.35),
                                borderRadius: BorderRadius.circular(20),
                                border: Border.all(
                                  color: Colors.white.withValues(alpha: 0.35),
                                  width: 1.2,
                                ),
                              )
                            : null,
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Flexible(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  _isFullCardMode 
                                      ? (_currentMode == 'chart' ? '📊 Weekly Log Summary' : stageBadgeText)
                                      : titleText,
                                  style: TextStyle(
                                    color: Colors.white,
                                    fontSize: _isFullCardMode ? 12 : 14.5,
                                    fontWeight: FontWeight.bold,
                                    letterSpacing: 0.2,
                                  ),
                                  overflow: TextOverflow.ellipsis,
                                ),
                                if (_isFullCardMode && _currentMode == 'galaxy') ...[
                                  const SizedBox(height: 2),
                                  Text(
                                    progressBadgeText,
                                    style: TextStyle(
                                      color: Colors.amberAccent.withValues(alpha: 0.95),
                                      fontSize: 10.5,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ),
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              if (_currentMode == 'galaxy') ...[
                                // Subtle Test Controls Button
                                InkWell(
                                  onTap: () {
                                    setState(() {
                                      _testStreakOffset++;
                                    });
                                  },
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                                    decoration: BoxDecoration(
                                      color: Colors.white.withValues(alpha: 0.18),
                                      borderRadius: BorderRadius.circular(16),
                                      border: Border.all(
                                        color: Colors.white.withValues(alpha: 0.35),
                                        width: 1.2,
                                      ),
                                    ),
                                    child: const Row(
                                      children: [
                                        Icon(Icons.science_rounded, size: 12, color: Colors.amberAccent),
                                        SizedBox(width: 3),
                                        Text(
                                          '+1 Day',
                                          style: TextStyle(
                                            fontSize: 10.5,
                                            fontWeight: FontWeight.bold,
                                            color: Colors.white,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                                if (_testStreakOffset > 0) ...[
                                  const SizedBox(width: 5),
                                  InkWell(
                                    onTap: () {
                                      setState(() {
                                        _testStreakOffset = 0;
                                      });
                                    },
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                                      decoration: BoxDecoration(
                                        color: Colors.red.withValues(alpha: 0.25),
                                        borderRadius: BorderRadius.circular(16),
                                        border: Border.all(
                                          color: Colors.white.withValues(alpha: 0.35),
                                          width: 1.2,
                                        ),
                                      ),
                                      child: const Icon(Icons.restart_alt_rounded, size: 12, color: Colors.white),
                                    ),
                                  ),
                                ],
                                const SizedBox(width: 6),

                                // Subtle Full Screen Exit / Expand Button
                                InkWell(
                                  onTap: _toggleFullCardMode,
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                                    decoration: BoxDecoration(
                                      color: Colors.white.withValues(alpha: 0.18),
                                      borderRadius: BorderRadius.circular(16),
                                      border: Border.all(
                                        color: Colors.white.withValues(alpha: 0.35),
                                        width: 1.2,
                                      ),
                                    ),
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Icon(
                                          _isFullCardMode ? Icons.fullscreen_exit_rounded : Icons.fullscreen_rounded,
                                          size: 14,
                                          color: Colors.white,
                                        ),
                                        if (_isFullCardMode) ...[
                                          const SizedBox(width: 3),
                                          const Text(
                                            'Exit',
                                            style: TextStyle(
                                              fontSize: 10.5,
                                              fontWeight: FontWeight.bold,
                                              color: Colors.white,
                                            ),
                                          ),
                                        ],
                                      ],
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 6),
                              ],

                              // Seamless Mode Switcher Pill
                              Container(
                                padding: const EdgeInsets.all(3),
                                decoration: BoxDecoration(
                                  color: Colors.black.withValues(alpha: 0.22),
                                  borderRadius: BorderRadius.circular(20),
                                  border: Border.all(
                                    color: Colors.white.withValues(alpha: 0.4),
                                    width: 1.3,
                                  ),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    GestureDetector(
                                      onTap: () => _setMode('galaxy'),
                                      child: Container(
                                        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                                        decoration: BoxDecoration(
                                          color: _currentMode == 'galaxy' ? Colors.white : Colors.transparent,
                                          borderRadius: BorderRadius.circular(16),
                                        ),
                                        child: Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            Icon(
                                              Icons.rocket_launch_rounded,
                                              size: 12,
                                              color: _currentMode == 'galaxy' ? colors.primary : Colors.white,
                                            ),
                                            const SizedBox(width: 3),
                                            Text(
                                              'Quest',
                                              style: TextStyle(
                                                fontSize: 10.5,
                                                fontWeight: FontWeight.bold,
                                                color: _currentMode == 'galaxy' ? colors.primary : Colors.white,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ),
                                    GestureDetector(
                                      onTap: () => _setMode('chart'),
                                      child: Container(
                                        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                                        decoration: BoxDecoration(
                                          color: _currentMode == 'chart' ? Colors.white : Colors.transparent,
                                          borderRadius: BorderRadius.circular(16),
                                        ),
                                        child: Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            Icon(
                                              Icons.bar_chart_rounded,
                                              size: 12,
                                              color: _currentMode == 'chart' ? colors.primary : Colors.white,
                                            ),
                                            const SizedBox(width: 3),
                                            Text(
                                              'Chart',
                                              style: TextStyle(
                                                fontSize: 10.5,
                                                fontWeight: FontWeight.bold,
                                                color: _currentMode == 'chart' ? colors.primary : Colors.white,
                                              ),
                                            ),
                                          ],
                                        ),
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
                  ),
                ),
              ),
            ],
            ),
          ),
        ),
      ),
    );
  }
}
