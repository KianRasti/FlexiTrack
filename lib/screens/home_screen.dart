import 'dart:io';
import 'dart:convert';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:showcaseview/showcaseview.dart';
import 'package:confetti/confetti.dart';
import '../providers/app_state.dart';
import '../models/models.dart';
import '../utils/theme.dart';
import '../widgets/goal_configure_sheet.dart';
import 'package:flutter_slidable/flutter_slidable.dart';
import '../widgets/sakura_background.dart';
import '../widgets/gamified_progress_card.dart';
import '../widgets/home_summary_card.dart';
import '../services/ai_service.dart';

import '../services/telemetry_service.dart';
import 'schema_editor_screen.dart';
import 'tracker_view_screen.dart';
import 'trophy_analytics_screen.dart';
import '../widgets/limit_reached_modal.dart';
import '../services/ad_service.dart';
import 'dart:developer' as developer;
import '../utils/error_mapper.dart';
import '../widgets/flexi_error_ui.dart';
import '../widgets/app_scrollable_container.dart';
import '../widgets/custom_avatar_renderer.dart';

class HomeScreen extends StatefulWidget {
  final GlobalKey? summaryCardKey;
  final VoidCallback? onStartShowcase;

  const HomeScreen({
    Key? key,
    this.summaryCardKey,
    this.onStartShowcase,
  }) : super(key: key);

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  String _activeCategory = 'all';
  String _searchQuery = '';
  bool _isSearching = false;
  late ConfettiController _confettiController;
  final List<OverlayEntry> _overlayEntries = [];
  final Set<String> _collapsedCategories = {};
  String _currentSortMode = 'default';

  String _getSortLabel(String mode) {
    switch (mode) {
      case 'most_used':
        return 'Most Used';
      case 'newest':
        return 'Newly Created';
      case 'alphabetical':
        return 'Name (A-Z)';
      case 'category':
        return 'Category';
      case 'default':
      default:
        return 'Smart Default';
    }
  }

  void _showCoinBurst(int earned) {
    HapticFeedback.heavyImpact();
  }

  @override
  void initState() {
    super.initState();
    _confettiController = ConfettiController(duration: const Duration(seconds: 3));
  }

  @override
  void dispose() {
    _confettiController.dispose();
    super.dispose();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final appState = Provider.of<AppState>(context);
    
    // Daily Jackpot Trigger
    if (appState.jackpotEarned > 0) {
      final earned = appState.jackpotEarned;
      appState.clearJackpot();
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _showCoinBurst(earned);
        _confettiController.play();
      });
    }

    // Weekly Jackpot Trigger
    if (appState.weeklyJackpotEarned > 0) {
      final earned = appState.weeklyJackpotEarned;
      appState.clearWeeklyJackpot();
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _showCoinBurst(earned);
        _confettiController.play();
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Row(
              children: [
                const Icon(Icons.stars_rounded, color: Colors.amber),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    '🏆 Weekly Focus Target Complete! Jackpot: +$earned Coins!',
                    style: const TextStyle(fontWeight: FontWeight.bold),
                  ),
                ),
              ],
            ),
            backgroundColor: Colors.indigo[800],
            behavior: SnackBarBehavior.floating,
          ),
        );
      });
    }

    // Individual Focus Log Completion
    if (appState.focusCompletedEarned > 0) {
      final earned = appState.focusCompletedEarned;
      appState.clearFocusCompletedEarned();
      WidgetsBinding.instance.addPostFrameCallback((_) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Row(
              children: [
                const Icon(Icons.check_circle_rounded, color: Colors.greenAccent),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Focus Log Completed! Reward: 🪙 $earned Coins',
                    style: const TextStyle(fontWeight: FontWeight.bold),
                  ),
                ),
              ],
            ),
            backgroundColor: Colors.teal[800],
            behavior: SnackBarBehavior.floating,
            duration: const Duration(seconds: 2),
          ),
        );
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).extension<AppThemeColors>()!;
    final appState = Provider.of<AppState>(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;

    if (appState.isLoading) {
      return const Center(child: CircularProgressIndicator());
    }

    final filteredTrackers = appState.trackers.where((t) {
      final matchesCategory =
          _activeCategory == 'all' || t.categoryId == _activeCategory;
      final matchesSearch =
          t.name.toLowerCase().contains(_searchQuery.toLowerCase()) ||
          t.description.toLowerCase().contains(_searchQuery.toLowerCase());
      return matchesCategory && matchesSearch;
    }).toList()..sort((a, b) {
      // Pinned trackers ALWAYS appear at the very top across all sort modes
      if (a.pinned != b.pinned) return a.pinned ? -1 : 1;

      if (_currentSortMode == 'most_used') {
        final aProgress = math.max(a.totalLogs, a.currentStreak);
        final bProgress = math.max(b.totalLogs, b.currentStreak);
        if (aProgress != bProgress) return bProgress.compareTo(aProgress);
        return b.createdAt.compareTo(a.createdAt);
      } else if (_currentSortMode == 'newest') {
        return b.createdAt.compareTo(a.createdAt);
      } else if (_currentSortMode == 'alphabetical') {
        return a.name.toLowerCase().compareTo(b.name.toLowerCase());
      } else {
        // 'default' (Recommended Smart Default):
        // 1. Highest Usage / Trophy Progress
        final aProgress = math.max(a.totalLogs, a.currentStreak);
        final bProgress = math.max(b.totalLogs, b.currentStreak);
        if (aProgress != bProgress) return bProgress.compareTo(aProgress);
        // 2. Newly created
        return b.createdAt.compareTo(a.createdAt);
      }
    });

    // Group filtered trackers by category

    final Map<String, List<Tracker>> groupedFiltered = {};
    for (var tracker in filteredTrackers) {
      final cat = appState.categories.firstWhere(
        (c) => c.id == tracker.categoryId,
        orElse: () => Category(id: '', name: 'Uncategorized', icon: 'other', color: '#9E9E9E', createdAt: DateTime.now())
      );
      final catName = cat.name.isEmpty ? 'Uncategorized' : cat.name;
      if (!groupedFiltered.containsKey(catName)) {
        groupedFiltered[catName] = [];
      }
      groupedFiltered[catName]!.add(tracker);
    }

    // Calculate weekly summary chart data
    final today = DateTime.now();
    final last7Days = List.generate(7, (i) {
      final d = today.subtract(Duration(days: 6 - i));
      return d.toIso8601String().split('T')[0];
    });

    final entriesPerDay = last7Days.map((date) {
      return appState.recentEntries
          .where((e) => e.createdAt.toIso8601String().startsWith(date))
          .length;
    }).toList();

    final maxEntries = entriesPerDay
        .reduce((a, b) => a > b ? a : b)
        .clamp(1, double.infinity)
        .toInt();
    final totalEntries = entriesPerDay.reduce((a, b) => a + b);

    final recentHalf = entriesPerDay.sublist(4).reduce((a, b) => a + b);
    final olderHalf = entriesPerDay.sublist(0, 4).reduce((a, b) => a + b);
    final trend = olderHalf == 0
        ? 100
        : (((recentHalf - olderHalf) / olderHalf) * 100).round();

    return SakuraBackground(
      isEnabled: appState.activeTheme == 'blossom',
      child: Stack(
        children: [
          SafeArea(
            child: Column(
              children: [
            // Header
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              decoration: BoxDecoration(
                color:
                    (isDark ? colors.background : colors.background)
                        .withValues(alpha: 0.9),
                border: Border(
                  bottom: BorderSide(
                    color: isDark ? Colors.grey[800]! : Colors.grey[200]!,
                  ),
                ),
              ),
              child: Column(
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Row(
                        children: [
                          ClipOval(
                            child: SizedBox(
                              width: 40,
                              height: 40,
                              child: appState.userAvatar.isNotEmpty && File(appState.userAvatar).existsSync()
                                  ? Image.file(File(appState.userAvatar), fit: BoxFit.cover)
                                  : CustomAvatarRenderer(
                                      avatarState: appState.profile?.avatarState != null
                                          ? Map<String, String>.from(appState.profile!.avatarState!.map((k, v) => MapEntry(k, v.toString())))
                                          : {'seed': 'default'},
                                      equippedCustomItems: appState.getEquippedCustomItems(),
                                      size: 40,
                                    ),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Hey, ${appState.getFirstName()} 👋',
                                style: const TextStyle(
                                  fontSize: 19,
                                  fontWeight: FontWeight.bold,
                                  letterSpacing: -0.4,
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          // ── Trophy Counter ──────────────────────
                          GestureDetector(
                            onTap: () {
                              HapticFeedback.lightImpact();
                              Navigator.push(
                                context,
                                MaterialPageRoute(builder: (_) => const TrophyAnalyticsScreen()),
                              );
                            },
                            child: _TrophyCounterWidget(trophies: appState.userTrophies),
                          ),
                          const SizedBox(width: 8),
                          if (widget.onStartShowcase != null)
                            IconButton(
                              icon: const Icon(Icons.help_outline),
                              tooltip: 'App Tour Guide',
                              onPressed: widget.onStartShowcase,
                            ),
                          IconButton(
                            icon: Icon(_isSearching ? Icons.close : Icons.search),
                            onPressed: () {
                              setState(() {
                                _isSearching = !_isSearching;
                                if (!_isSearching) _searchQuery = '';
                              });
                            },
                          ),
                        ],
                      ),
                    ],
                  ),
                  if (_isSearching)
                    Padding(
                      padding: const EdgeInsets.only(top: 12.0),
                      child: TextField(
                        autofocus: true,
                        decoration: InputDecoration(
                          hintText: 'Search trackers...',
                          prefixIcon: const Icon(Icons.search),
                          filled: true,
                          fillColor: isDark ? Colors.grey[800] : Colors.grey[100],
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12),
                            borderSide: BorderSide.none,
                          ),
                          contentPadding: const EdgeInsets.symmetric(vertical: 0),
                        ),
                        onChanged: (val) => setState(() => _searchQuery = val),
                      ),
                    ),
                ],
              ),
            ),
  
          Expanded(
            child: ListView(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
              children: [
                // Summary Card
                Showcase(
                  key: widget.summaryCardKey ?? GlobalKey(),
                  title: 'Weekly Logging Summary & Quest',
                  description:
                      'Visualize your weekly tracking activities and progress through the Galaxy Quest! Switch between chart stats and the spaceship streak journey.',
                  child: HomeSummaryCard(
                    summaryCardKey: widget.summaryCardKey,
                    totalEntries: totalEntries,
                    entriesPerDay: entriesPerDay,
                    maxEntries: maxEntries,
                    trend: trend,
                  ),
                ),
                const SizedBox(height: 20),

                 Row(
                   mainAxisAlignment: MainAxisAlignment.spaceBetween,
                   children: [
                     const Text(
                       'My Trackers',
                       style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
                     ),
                     PopupMenuButton<String>(
                       onSelected: (mode) {
                         setState(() {
                           _currentSortMode = mode;
                         });
                       },
                       shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                       child: Container(
                         padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                         decoration: BoxDecoration(
                           color: isDark ? Colors.white.withValues(alpha: 0.1) : Colors.black.withValues(alpha: 0.06),
                           borderRadius: BorderRadius.circular(16),
                         ),
                         child: Row(
                           mainAxisSize: MainAxisSize.min,
                           children: [
                             Icon(Icons.sort_rounded, size: 14, color: isDark ? Colors.white70 : Colors.black87),
                             const SizedBox(width: 4),
                             Text(
                               _getSortLabel(_currentSortMode),
                               style: TextStyle(
                                 fontSize: 12,
                                 fontWeight: FontWeight.w600,
                                 color: isDark ? Colors.white : Colors.black87,
                               ),
                             ),
                             const SizedBox(width: 2),
                             Icon(Icons.arrow_drop_down_rounded, size: 16, color: isDark ? Colors.white70 : Colors.black87),
                           ],
                         ),
                       ),
                       itemBuilder: (ctx) => [
                         const PopupMenuItem(
                           value: 'default',
                           child: Row(
                             children: [
                               Text('⚡ Smart Default', style: TextStyle(fontWeight: FontWeight.bold)),
                               SizedBox(width: 4),
                               Text('(Pinned → Most Used)', style: TextStyle(fontSize: 11, color: Colors.grey)),
                             ],
                           ),
                         ),
                         const PopupMenuItem(
                           value: 'most_used',
                           child: Text('🔥 Most Used & Trophy Progress'),
                         ),
                         const PopupMenuItem(
                           value: 'newest',
                           child: Text('✨ Newly Created'),
                         ),
                         const PopupMenuItem(
                           value: 'alphabetical',
                           child: Text('🔤 Name (A - Z)'),
                         ),
                         const PopupMenuItem(
                           value: 'category',
                           child: Text('📁 Category'),
                         ),
                       ],
                     ),
                   ],
                 ),
                 const SizedBox(height: 12),

                // Categories Filter
                AppHorizontalScrollView(
                  child: Row(
                    children: [
                      _buildCategoryChip(
                        'all',
                        'All',
                        _activeCategory == 'all',
                      ),
                      ...appState.categories.map(
                        (c) => _buildCategoryChip(
                          c.id,
                          c.name,
                          _activeCategory == c.id,
                          icon: _getCategoryIcon(c.icon),
                          color: _parseColor(c.color),
                        ),
                      ),
                    ],
                  ),
                ),

                const SizedBox(height: 16),

                // Tracker List
                if (filteredTrackers.isEmpty)
                  const Padding(
                    padding: EdgeInsets.only(top: 40),
                    child: Center(
                      child: Text(
                        'No trackers found.',
                        style: TextStyle(color: Colors.grey),
                      ),
                    ),
                  )
                else ...[
                  ...appState.categories.where((c) => groupedFiltered.containsKey(c.name)).expand((c) {
                    final trackersInCat = groupedFiltered[c.name]!;
                    final catColor = _parseColor(c.color);
                    final catIcon = _getCategoryIcon(c.icon);
                    final isCollapsed = _collapsedCategories.contains(c.id);
                    return [
                      InkWell(
                        onTap: () {
                          setState(() {
                            if (isCollapsed) {
                              _collapsedCategories.remove(c.id);
                            } else {
                              _collapsedCategories.add(c.id);
                            }
                          });
                        },
                        borderRadius: BorderRadius.circular(8),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(vertical: 12.0, horizontal: 4.0),
                          child: Row(
                            children: [
                              Icon(catIcon, color: catColor, size: 18),
                              const SizedBox(width: 8),
                              Text(
                                c.name.toUpperCase(),
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.bold,
                                  color: catColor,
                                  letterSpacing: 1.1,
                                ),
                              ),
                              const SizedBox(width: 4),
                              Icon(
                                isCollapsed 
                                    ? Icons.keyboard_arrow_right_rounded 
                                    : Icons.keyboard_arrow_down_rounded, 
                                size: 16, 
                                color: catColor.withValues(alpha: 0.7),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Divider(
                                  color: catColor.withValues(alpha: 0.2),
                                  thickness: 1,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      if (!isCollapsed)
                        ...trackersInCat.map((tracker) => SwipeableTrackerCard(
                          tracker: tracker,
                          category: c,
                        )),
                    ];
                  }),
                  if (groupedFiltered.containsKey('Uncategorized')) ...[
                    Builder(
                      builder: (context) {
                        final isCollapsed = _collapsedCategories.contains('Uncategorized');
                        final uncategorizedColor = isDark ? Colors.grey[400]! : Colors.grey[600]!;
                        return InkWell(
                          onTap: () {
                            setState(() {
                              if (isCollapsed) {
                                _collapsedCategories.remove('Uncategorized');
                              } else {
                                _collapsedCategories.add('Uncategorized');
                              }
                            });
                          },
                          borderRadius: BorderRadius.circular(8),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(vertical: 12.0, horizontal: 4.0),
                            child: Row(
                              children: [
                                const Icon(Icons.category, color: Colors.grey, size: 18),
                                const SizedBox(width: 8),
                                Text(
                                  'UNCATEGORIZED',
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.bold,
                                    color: uncategorizedColor,
                                    letterSpacing: 1.1,
                                  ),
                                ),
                                const SizedBox(width: 4),
                                Icon(
                                  isCollapsed 
                                      ? Icons.keyboard_arrow_right_rounded 
                                      : Icons.keyboard_arrow_down_rounded, 
                                  size: 16, 
                                  color: uncategorizedColor.withValues(alpha: 0.7),
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Divider(
                                    color: isDark ? Colors.grey[800] : Colors.grey[300],
                                    thickness: 1,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        );
                      }
                    ),
                    if (!_collapsedCategories.contains('Uncategorized'))
                      ...groupedFiltered['Uncategorized']!.map((tracker) => SwipeableTrackerCard(
                        tracker: tracker,
                        category: null,
                      )),
                  ],
                ],

                 const SizedBox(height: 80), // Padding for bottom nav
              ],
            ),
          ),
        ],
      ),
    ),
    Align(
            alignment: Alignment.topCenter,
            child: ConfettiWidget(
              confettiController: _confettiController,
              blastDirectionality: BlastDirectionality.explosive,
              shouldLoop: false,
              colors: const [
                Colors.green,
                Colors.blue,
                Colors.pink,
                Colors.orange,
                Colors.purple,
                Colors.amber,
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCategoryChip(String id, String label, bool isActive, {IconData? icon, Color? color}) {
    final colors = Theme.of(context).extension<AppThemeColors>()!;
    return Padding(
      padding: const EdgeInsets.only(right: 8.0),
      child: ChoiceChip(
        label: Text(label),
        selected: isActive,
        onSelected: (_) {
          setState(() {
            if (_activeCategory == id) {
              _activeCategory = 'all';
            } else {
              _activeCategory = id;
            }
          });
        },
        selectedColor: color ?? colors.primary,
        avatar: icon != null ? Icon(icon, size: 14, color: isActive ? Colors.white : color) : null,
        labelStyle: TextStyle(color: isActive ? Colors.white : null),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      ),
    );
  }
}

class SwipeableTrackerCard extends StatelessWidget {
  final Tracker tracker;
  final Category? category;

  const SwipeableTrackerCard({Key? key, required this.tracker, this.category})
    : super(key: key);

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).extension<AppThemeColors>()!;
    final appState = Provider.of<AppState>(context, listen: false);
    final isDark = Theme.of(context).brightness == Brightness.dark;

    final catColor = category != null ? _parseColor(category!.color) : Colors.grey;
    final catIcon = category != null ? _getCategoryIcon(category!.icon) : Icons.category;

    final today = DateTime.now();
    final last7Days = List.generate(
      7,
      (i) =>
          today.subtract(Duration(days: 6 - i)).toIso8601String().split('T')[0],
    );
    final recentEntries = appState.recentEntries
        .where((e) => e.trackerId == tracker.id)
        .toList();

    final isUnopened = appState.isTrackerUnopened(tracker.id);

    return Slidable(
      key: Key(tracker.id),
      startActionPane: ActionPane(
        motion: const ScrollMotion(),
        children: [
          SlidableAction(
            onPressed: (context) {
              appState.pinTracker(tracker);
              TelemetryService().logEvent('track_pin_toggled', payload: {'pinned': !tracker.pinned});
            },
            backgroundColor: Colors.blue,
            foregroundColor: Colors.white,
            icon: tracker.pinned ? Icons.push_pin_outlined : Icons.push_pin,
            label: tracker.pinned ? 'Unpin' : 'Pin',
          ),
          SlidableAction(
            onPressed: (context) async {
              if (appState.isPro) {
                try {
                  await appState.copyTracker(tracker);
                  FlexiUI.showSuccessSnackBar(context, message: 'Tracker copied successfully!');
                } catch (e) {
                  FlexiUI.showErrorSnackBar(context, message: ErrorMapper.map(e));
                }
                return;
              }

              // Free tier
              if (!appState.canCreateTracker) {
                showTrackerLimitModal(context);
                return;
              }

              final bool adSuccess = await AdService.instance.showRewardedAd(
                onRewardEarned: () {
                  developer.log('User watched ad to copy tracker', name: 'Monetization');
                },
                onFailed: () {
                  FlexiUI.showSnackBar(
                    context,
                    message: 'No ads available currently. Please try again later or upgrade.',
                    backgroundColor: Colors.orange,
                  );
                },
              );

              if (adSuccess) {
                try {
                  await appState.copyTracker(tracker);
                  FlexiUI.showSuccessSnackBar(context, message: 'Tracker copied successfully!');
                } catch (e) {
                  FlexiUI.showErrorSnackBar(context, message: ErrorMapper.map(e));
                }
              }
            },
            backgroundColor: Colors.amber,
            foregroundColor: Colors.white,
            icon: Icons.copy,
            label: 'Copy',
          ),
        ],
      ),
      endActionPane: ActionPane(
        motion: const ScrollMotion(),
        children: [
          SlidableAction(
            onPressed: (context) {
              TelemetryService().logEvent('track_edit_started', payload: {'tracker_id': tracker.id});
              Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (context) => SchemaEditorScreen(tracker: tracker),
                ),
              );
            },
            backgroundColor: Colors.purple,
            foregroundColor: Colors.white,
            icon: Icons.edit,
            label: 'Edit',
          ),
          SlidableAction(
            onPressed: (context) async {
              TelemetryService().logEvent('track_delete_requested', payload: {'tracker_id': tracker.id});
              final bool? confirm = await showDialog<bool>(
                context: context,
                builder: (ctx) => AlertDialog(
                  title: const Text('Delete Tracker?'),
                  content: const Text(
                    'All associated data entries will be permanently deleted. This action cannot be undone.',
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
                appState.deleteTracker(tracker.id);
                TelemetryService().logEvent('track_deleted', payload: {'tracker_id': tracker.id});
              }
            },
            backgroundColor: Colors.red,
            foregroundColor: Colors.white,
            icon: Icons.delete,
            label: 'Delete',
          ),
        ],
      ),
      child: GestureDetector(
        onTap: () {
          appState.markTrackerAsOpened(tracker.id);
          Navigator.push(
            context,
            MaterialPageRoute(
              builder: (_) => TrackerViewScreen(tracker: tracker),
            ),
          );
        },
        child: Container(
          margin: const EdgeInsets.only(bottom: 12),
          decoration: BoxDecoration(
            color: isDark ? colors.surfaceContainerLowest : colors.surfaceContainerLowest,
            borderRadius: BorderRadius.circular(16),
            border: isUnopened
                ? Border.all(
                    color: const Color(0xFFFFB703),
                    width: 2.2,
                  )
                : (tracker.hasGoal
                    ? Border.all(
                        color: Colors.amber.shade400.withValues(alpha: 0.7),
                        width: 1.8,
                      )
                    : Border.all(
                        color: isDark ? Colors.grey[800]! : Colors.grey[200]!,
                      )),
            boxShadow: [
              if (isUnopened) ...[
                BoxShadow(
                  color: const Color(0xFFFFB703).withValues(alpha: 0.35),
                  blurRadius: 14,
                  spreadRadius: 2,
                  offset: const Offset(0, 3),
                ),
                BoxShadow(
                  color: Colors.amberAccent.withValues(alpha: 0.2),
                  blurRadius: 22,
                  spreadRadius: 3,
                ),
              ] else if (tracker.hasGoal)
                BoxShadow(
                  color: Colors.amber.withValues(alpha: isDark ? 0.08 : 0.12),
                  blurRadius: 10,
                  spreadRadius: 1,
                  offset: const Offset(0, 3),
                ),
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.02),
                blurRadius: 4,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          child: SakuraCardBackground(
            isEnabled: appState.activeTheme == 'blossom',
            borderRadius: BorderRadius.circular(16),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
              children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Container(
                          width: 48,
                          height: 48,
                          decoration: BoxDecoration(
                            color: catColor.withValues(alpha: 0.1),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Center(
                            child: Icon(
                              catIcon,
                              color: catColor,
                              size: 24,
                            ),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Flexible(
                                    child: Text(
                                      tracker.name,
                                      style: const TextStyle(
                                        fontWeight: FontWeight.bold,
                                        fontSize: 16,
                                      ),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                  const SizedBox(width: 4),
                                  // 1-Tap Direct Pinning Action Button!
                                  InkWell(
                                    onTap: () {
                                      HapticFeedback.lightImpact();
                                      appState.pinTracker(tracker);
                                      TelemetryService().logEvent('track_pin_toggled', payload: {'pinned': !tracker.pinned});
                                    },
                                    borderRadius: BorderRadius.circular(16),
                                    child: Padding(
                                      padding: const EdgeInsets.symmetric(horizontal: 4.0, vertical: 2.0),
                                      child: Icon(
                                        tracker.pinned ? Icons.push_pin_rounded : Icons.push_pin_outlined,
                                        size: 16,
                                        color: tracker.pinned ? Colors.amber : (isDark ? Colors.white30 : Colors.grey[400]),
                                      ),
                                    ),
                                  ),
                                  if (isUnopened) ...[
                                    const SizedBox(width: 6),
                                    Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                                      decoration: BoxDecoration(
                                        gradient: const LinearGradient(
                                          colors: [Color(0xFFFFB703), Color(0xFFFF8C00)],
                                        ),
                                        borderRadius: BorderRadius.circular(10),
                                        boxShadow: [
                                          BoxShadow(
                                            color: const Color(0xFFFFB703).withValues(alpha: 0.4),
                                            blurRadius: 6,
                                            offset: const Offset(0, 2),
                                          ),
                                        ],
                                      ),
                                      child: const Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          Icon(Icons.auto_awesome, color: Colors.white, size: 10),
                                          SizedBox(width: 3),
                                          Text(
                                            'NEW • TAP TO OPEN',
                                            style: TextStyle(
                                              fontSize: 9,
                                              fontWeight: FontWeight.w900,
                                              color: Colors.white,
                                              letterSpacing: 0.4,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                              const SizedBox(height: 4),
                              Text(
                                tracker.description,
                                style: TextStyle(
                                  color: isDark
                                      ? Colors.grey[400]
                                      : Colors.grey[600],
                                  fontSize: 13,
                                ),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  GestureDetector(
                    onTap: () {
                      HapticFeedback.lightImpact();
                      if (tracker.hasGoal) {
                        Navigator.push(
                          context,
                          MaterialPageRoute(builder: (_) => const TrophyAnalyticsScreen()),
                        );
                      } else {
                        _showHomeConfigureGoalSheet(context, tracker, colors, isDark);
                      }
                    },
                    child: AnimatedSwitcher(
                      duration: const Duration(milliseconds: 250),
                      transitionBuilder: (child, anim) =>
                          ScaleTransition(scale: anim, child: child),
                      child: Icon(
                        tracker.hasGoal ? Icons.emoji_events_rounded : Icons.emoji_events_outlined,
                        key: ValueKey(tracker.hasGoal),
                        color: tracker.hasGoal
                            ? Colors.amber.shade400
                            : (isDark ? Colors.grey[600] : Colors.grey[400]),
                        size: 26,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'ENTRIES (7D)',
                        style: TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.bold,
                          color: isDark ? Colors.grey[500] : Colors.grey[400],
                          letterSpacing: 1.0,
                        ),
                      ),
                      Text(
                        '${recentEntries.length}',
                        style: const TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ],
                  ),
                  SizedBox(
                    height: 32,
                    width: 100,
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: last7Days.map((date) {
                        final count = recentEntries
                            .where(
                              (e) => e.createdAt.toIso8601String().startsWith(
                                date,
                              ),
                            )
                            .length;
                        final maxCount = appState.recentEntries.isEmpty
                            ? 1
                            : [
                                    ...last7Days.map(
                                      (d) => recentEntries
                                          .where(
                                            (e) => e.createdAt
                                                .toIso8601String()
                                                .startsWith(d),
                                          )
                                          .length,
                                    ),
                                  ]
                                  .reduce((a, b) => a > b ? a : b)
                                  .clamp(1, double.infinity)
                                  .toInt();
                        final isToday = date == last7Days.last;
                        return Container(
                          width: 10,
                          height: 32 * (count / maxCount).clamp(0.1, 1.0),
                          decoration: BoxDecoration(
                            color: isToday
                                ? colors.primary.withValues(alpha: 0.8)
                                : (isDark
                                      ? Colors.grey[800]
                                      : Colors.grey[300]),
                            borderRadius: BorderRadius.circular(2),
                          ),
                        );
                      }).toList(),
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
);
  }
}

IconData _getCategoryIcon(String iconName) {
  switch (iconName) {
    case 'health':
      return Icons.favorite;
    case 'finance':
      return Icons.attach_money;
    case 'productivity':
      return Icons.task_alt;
    case 'fitness':
      return Icons.fitness_center;
    case 'hobbies':
      return Icons.palette;
    case 'home':
      return Icons.home;
    case 'book':
      return Icons.book;
    case 'run':
      return Icons.directions_run;
    case 'food':
      return Icons.fastfood;
    case 'spa':
      return Icons.spa;
    case 'work':
      return Icons.work;
    case 'school':
      return Icons.school;
    case 'travel':
      return Icons.flight;
    case 'social':
      return Icons.people;
    case 'meditation':
      return Icons.self_improvement;
    case 'sleep':
      return Icons.bedtime;
    case 'water':
      return Icons.water_drop;
    case 'pet':
      return Icons.pets;
    case 'music':
      return Icons.music_note;
    case 'shopping':
      return Icons.shopping_cart;
    default:
      return Icons.category;
  }
}

Color _parseColor(String hexStr) {
  try {
    final buffer = StringBuffer();
    if (hexStr.length == 6 || hexStr.length == 7) buffer.write('ff');
    buffer.write(hexStr.replaceFirst('#', ''));
    return Color(int.parse(buffer.toString(), radix: 16));
  } catch (_) {
    return Colors.grey;
  }
}

// ── Coin Counter Widget ──────────────────────────────────────────────────────
class _CoinCounterWidget extends StatelessWidget {
  final int coins;
  const _CoinCounterWidget({Key? key, required this.coins}) : super(key: key);

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: Colors.amber.withValues(alpha: isDark ? 0.15 : 0.1),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: Colors.amber.shade400.withValues(alpha: 0.3),
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(
            Icons.monetization_on,
            color: Colors.amber,
            size: 16,
          ),
          const SizedBox(width: 4),
          AnimatedSwitcher(
            duration: const Duration(milliseconds: 300),
            transitionBuilder: (child, anim) =>
                ScaleTransition(scale: anim, child: child),
            child: Text(
              '$coins',
              key: ValueKey(coins),
              style: TextStyle(
                fontWeight: FontWeight.bold,
                fontSize: 13,
                color: isDark ? Colors.amber.shade300 : Colors.amber.shade800,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _TrophyCounterWidget extends StatelessWidget {
  final int trophies;
  const _TrophyCounterWidget({Key? key, required this.trophies}) : super(key: key);

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: Colors.amber.withValues(alpha: isDark ? 0.15 : 0.1),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: Colors.amber.shade400.withValues(alpha: 0.3),
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(
            Icons.emoji_events_rounded,
            color: Colors.amber,
            size: 16,
          ),
          const SizedBox(width: 4),
          AnimatedSwitcher(
            duration: const Duration(milliseconds: 300),
            transitionBuilder: (child, anim) =>
                ScaleTransition(scale: anim, child: child),
            child: Text(
              '$trophies',
              key: ValueKey(trophies),
              style: TextStyle(
                fontWeight: FontWeight.bold,
                fontSize: 13,
                color: isDark ? Colors.amber.shade300 : Colors.amber.shade800,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ── Focus Mandate & Scheduling Bottom Sheet ─────────────────────────────────
void _showFocusConfigSheet(BuildContext context, Tracker tracker, AppState appState) {
  final isDark = Theme.of(context).brightness == Brightness.dark;
  final colors = Theme.of(context).extension<AppThemeColors>()!;
  
  int selectedInterval = 1; // 1 = Daily, 2 = Every 2 Days, 3 = Every 3 Days, 5 = Every 5 Days, 7 = Weekly, 0 = Custom
  int customValue = 1;
  String customUnit = 'Days'; // 'Days', 'Weeks', 'Months'
  Map<String, dynamic>? aiRoutine;
  bool isLoadingAI = false;
  TimeOfDay selectedTime = const TimeOfDay(hour: 9, minute: 0);
  
  showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
    ),
    backgroundColor: isDark ? const Color(0xFF151922) : Colors.white,
    builder: (context) {
      return StatefulBuilder(
        builder: (ctx, setSheetState) {
          String frequencyDesc = '';
          int targetLogs = 7;
          String freqType = 'daily';
          
          if (selectedInterval == 1) {
            frequencyDesc = 'Mandate: Log every day. Target: 7 logs per week.';
            targetLogs = 7;
            freqType = 'daily';
          } else if (selectedInterval == 2) {
            frequencyDesc = 'Mandate: Log every 2 days. Target: 4 logs per week.';
            targetLogs = 4;
            freqType = 'weekly';
          } else if (selectedInterval == 3) {
            frequencyDesc = 'Mandate: Log every 3 days. Target: 3 logs per week.';
            targetLogs = 3;
            freqType = 'weekly';
          } else if (selectedInterval == 5) {
            frequencyDesc = 'Mandate: Log every 5 days. Target: 2 logs per week.';
            targetLogs = 2;
            freqType = 'weekly';
          } else if (selectedInterval == 7) {
            frequencyDesc = 'Mandate: Log once a week. Target: 1 log per week.';
            targetLogs = 1;
            freqType = 'weekly';
          } else {
            // Custom Option
            if (customUnit == 'Days') {
              targetLogs = (7.0 / customValue).ceil().clamp(1, 7);
              freqType = customValue == 1 ? 'daily' : 'weekly';
              frequencyDesc = 'Mandate: Log every $customValue days. Target: $targetLogs logs per week.';
            } else if (customUnit == 'Weeks') {
              targetLogs = 1;
              freqType = 'weekly';
              frequencyDesc = 'Mandate: Log every $customValue weeks. Target: 1 log per week.';
            } else {
              targetLogs = 1;
              freqType = 'monthly';
              frequencyDesc = 'Mandate: Log every $customValue months. Target: 1 log per month.';
            }
          }

          final String defaultMessage = 'Time to record your progress on "${tracker.name}". Keep it up! 🌟';
          final String notificationMessage = aiRoutine != null
              ? (aiRoutine!['message'] ?? defaultMessage)
              : defaultMessage;
          
          return SafeArea(
            child: Padding(
              padding: EdgeInsets.only(
                left: 24,
                right: 24,
                top: 20,
                bottom: MediaQuery.of(ctx).viewInsets.bottom + 20,
              ),
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Center(
                      child: Container(
                        width: 40,
                        height: 5,
                        decoration: BoxDecoration(
                          color: isDark ? Colors.grey[700] : Colors.grey[300],
                          borderRadius: BorderRadius.circular(10),
                        ),
                      ),
                    ),
                    const SizedBox(height: 20),
                    Row(
                      children: [
                        const Icon(Icons.stars_rounded, color: Colors.amber, size: 28),
                        const SizedBox(width: 8),
                        Text(
                          'Mandated Focus Setup',
                          style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.bold,
                            color: isDark ? Colors.white : Colors.black87,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'Toggling "${tracker.name}" to Focus requires a mandated logging schedule to earn jackpot bonuses!',
                      style: TextStyle(
                        fontSize: 13,
                        color: isDark ? Colors.grey[400] : Colors.grey[600],
                      ),
                    ),
                    const SizedBox(height: 20),
                    
                    Text(
                      'Choose Log Frequency',
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.bold,
                        color: isDark ? Colors.white : Colors.black87,
                      ),
                    ),
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        ChoiceChip(
                          label: const Text('Daily'),
                          selected: selectedInterval == 1,
                          onSelected: (val) {
                            if (val) setSheetState(() => selectedInterval = 1);
                          },
                        ),
                        ChoiceChip(
                          label: const Text('Every 2 Days'),
                          selected: selectedInterval == 2,
                          onSelected: (val) {
                            if (val) setSheetState(() => selectedInterval = 2);
                          },
                        ),
                        ChoiceChip(
                          label: const Text('Every 3 Days'),
                          selected: selectedInterval == 3,
                          onSelected: (val) {
                            if (val) setSheetState(() => selectedInterval = 3);
                          },
                        ),
                        ChoiceChip(
                          label: const Text('Every 5 Days'),
                          selected: selectedInterval == 5,
                          onSelected: (val) {
                            if (val) setSheetState(() => selectedInterval = 5);
                          },
                        ),
                        ChoiceChip(
                          label: const Text('Weekly'),
                          selected: selectedInterval == 7,
                          onSelected: (val) {
                            if (val) setSheetState(() => selectedInterval = 7);
                          },
                        ),
                        ChoiceChip(
                          label: const Text('Custom'),
                          selected: selectedInterval == 0,
                          onSelected: (val) {
                            if (val) setSheetState(() => selectedInterval = 0);
                          },
                        ),
                      ],
                    ),
                    if (selectedInterval == 0) ...[
                      const SizedBox(height: 16),
                      Row(
                        children: [
                          Expanded(
                            flex: 2,
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Text(
                                  'Value',
                                  style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
                                ),
                                const SizedBox(height: 6),
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 10),
                                  decoration: BoxDecoration(
                                    border: Border.all(
                                      color: isDark ? Colors.grey[700]! : Colors.grey[300]!,
                                    ),
                                    borderRadius: BorderRadius.circular(10),
                                  ),
                                  child: DropdownButtonHideUnderline(
                                    child: DropdownButton<int>(
                                      value: customValue,
                                      isExpanded: true,
                                      dropdownColor: isDark ? const Color(0xFF1F2633) : Colors.white,
                                      items: List.generate(30, (i) => i + 1).map((val) {
                                        return DropdownMenuItem<int>(
                                          value: val,
                                          child: Text('$val'),
                                        );
                                      }).toList(),
                                      onChanged: (val) {
                                        if (val != null) {
                                          setSheetState(() => customValue = val);
                                        }
                                      },
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            flex: 3,
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Text(
                                  'Unit',
                                  style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
                                ),
                                const SizedBox(height: 6),
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 10),
                                  decoration: BoxDecoration(
                                    border: Border.all(
                                      color: isDark ? Colors.grey[700]! : Colors.grey[300]!,
                                    ),
                                    borderRadius: BorderRadius.circular(10),
                                  ),
                                  child: DropdownButtonHideUnderline(
                                    child: DropdownButton<String>(
                                      value: customUnit,
                                      isExpanded: true,
                                      dropdownColor: isDark ? const Color(0xFF1F2633) : Colors.white,
                                      items: ['Days', 'Weeks', 'Months'].map((unit) {
                                        return DropdownMenuItem<String>(
                                          value: unit,
                                          child: Text(unit),
                                        );
                                      }).toList(),
                                      onChanged: (val) {
                                        if (val != null) {
                                          setSheetState(() => customUnit = val);
                                        }
                                      },
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ],
                    const SizedBox(height: 12),
                    Text(
                      frequencyDesc,
                      style: TextStyle(
                        fontSize: 12,
                        fontStyle: FontStyle.italic,
                        color: colors.primary,
                      ),
                    ),
                    const SizedBox(height: 16),
                    Text(
                      'Reminder Time',
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.bold,
                        color: isDark ? Colors.white : Colors.black87,
                      ),
                    ),
                    const SizedBox(height: 8),
                    InkWell(
                      onTap: () async {
                        final TimeOfDay? picked = await showTimePicker(
                          context: context,
                          initialTime: selectedTime,
                        );
                        if (picked != null) {
                          setSheetState(() => selectedTime = picked);
                        }
                      },
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                        decoration: BoxDecoration(
                          border: Border.all(
                            color: isDark ? Colors.grey[700]! : Colors.grey[300]!,
                          ),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Row(
                              children: [
                                Icon(Icons.access_time_filled_rounded, color: colors.primary),
                                const SizedBox(width: 12),
                                Text(
                                  selectedTime.format(context),
                                  style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
                                ),
                              ],
                            ),
                            Icon(Icons.arrow_drop_down, color: isDark ? Colors.grey[400] : Colors.grey[600]),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: isDark ? const Color(0xFF1E2430) : Colors.amber.withValues(alpha: 0.05),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: Colors.amber.withValues(alpha: 0.2),
                        ),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              const Icon(Icons.notifications_active_outlined, color: Colors.amber, size: 16),
                              const SizedBox(width: 6),
                              Text(
                                'Notification Preview',
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.bold,
                                  color: isDark ? Colors.amber[200] : Colors.amber[800],
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 6),
                          Text(
                            'Will remind you at ${selectedTime.format(context)}: "$notificationMessage"',
                            style: TextStyle(
                              fontSize: 11.5,
                              color: isDark ? Colors.grey[300] : Colors.grey[700],
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 24),
                    
                    // AI Section
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: colors.primary.withValues(alpha: 0.05),
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(
                          color: colors.primary.withValues(alpha: 0.15),
                        ),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Icon(Icons.auto_awesome, color: colors.primary, size: 20),
                              const SizedBox(width: 8),
                              const Text(
                                'AI Smart Routine',
                                style: TextStyle(
                                  fontWeight: FontWeight.bold,
                                  fontSize: 14,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          const Text(
                            'Let AI suggest the optimal logging routine and motivational push reminders.',
                            style: TextStyle(fontSize: 12, color: Colors.grey),
                          ),
                          const SizedBox(height: 16),
                          if (isLoadingAI)
                            const Center(
                              child: Padding(
                                padding: EdgeInsets.all(12.0),
                                child: CircularProgressIndicator(),
                              ),
                            )
                          else if (aiRoutine != null) ...[
                            Container(
                              width: double.infinity,
                              padding: const EdgeInsets.all(12),
                              decoration: BoxDecoration(
                                color: isDark ? Colors.grey[900] : Colors.grey[50],
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(
                                  color: Colors.amber.withValues(alpha: 0.3),
                                ),
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'AI Recommended Frequency: ${aiRoutine!['display'] ?? ''}',
                                    style: const TextStyle(
                                      fontWeight: FontWeight.bold,
                                      fontSize: 12.5,
                                    ),
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    'AI Reminder: "${aiRoutine!['message'] ?? ''}"',
                                    style: const TextStyle(
                                      fontSize: 12,
                                      fontStyle: FontStyle.italic,
                                      color: Colors.grey,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(height: 12),
                          ],
                          SizedBox(
                            width: double.infinity,
                            child: OutlinedButton.icon(
                              onPressed: isLoadingAI
                                  ? null
                                  : () async {
                                      setSheetState(() {
                                        isLoadingAI = true;
                                      });
                                      try {
                                        final String userPrompt = selectedInterval == 0
                                            ? 'Recommend a mandated log frequency and notification routine based on the tracker name and description. The user wants to log this tracker every $customValue $customUnit.'
                                            : 'Recommend a mandated log frequency and notification routine based on the tracker name and description.';
                                        final result = await AIService.generateNotificationRoutine(
                                          userPrompt,
                                          tracker.name,
                                          tracker.description,
                                          appState.isPro,
                                        );
                                        final String disp = (result['display'] ?? '').toString().toLowerCase();
                                        
                                        int interval = 1;
                                        if (disp.contains('every day') || disp.contains('daily')) {
                                          interval = 1;
                                        } else if (disp.contains('every 2 days') || disp.contains('2 days')) {
                                          interval = 2;
                                        } else if (disp.contains('every 3 days') || disp.contains('3 days')) {
                                          interval = 3;
                                        } else if (disp.contains('every 5 days') || disp.contains('5 days')) {
                                          interval = 5;
                                        } else if (disp.contains('weekly') || disp.contains('every week') || disp.contains('7 days')) {
                                          interval = 7;
                                        } else {
                                          // Parse custom recommendations
                                          interval = 0;
                                          final RegExp matchDays = RegExp(r'every (\d+) day');
                                          final RegExp matchWeeks = RegExp(r'every (\d+) week');
                                          final RegExp matchMonths = RegExp(r'every (\d+) month');
                                          if (matchDays.hasMatch(disp)) {
                                            customValue = int.tryParse(matchDays.firstMatch(disp)?.group(1) ?? '1') ?? 1;
                                            customUnit = 'Days';
                                          } else if (matchWeeks.hasMatch(disp)) {
                                            customValue = int.tryParse(matchWeeks.firstMatch(disp)?.group(1) ?? '1') ?? 1;
                                            customUnit = 'Weeks';
                                          } else if (matchMonths.hasMatch(disp)) {
                                            customValue = int.tryParse(matchMonths.firstMatch(disp)?.group(1) ?? '1') ?? 1;
                                            customUnit = 'Months';
                                          }
                                        }

                                        // Apply recommended time if AI suggested one
                                        final schedule = result['schedule'];
                                        TimeOfDay recommendedTime = selectedTime;
                                        if (schedule is List && schedule.isNotEmpty) {
                                          final first = schedule.first;
                                          if (first is Map && first.containsKey('hour') && first.containsKey('minute')) {
                                            final h = int.tryParse(first['hour'].toString());
                                            final m = int.tryParse(first['minute'].toString());
                                            if (h != null && m != null) {
                                              recommendedTime = TimeOfDay(hour: h, minute: m);
                                            }
                                          }
                                        }

                                        setSheetState(() {
                                          aiRoutine = result;
                                          selectedInterval = interval;
                                          selectedTime = recommendedTime;
                                          isLoadingAI = false;
                                        });
                                      } catch (e) {
                                        setSheetState(() {
                                          isLoadingAI = false;
                                        });
                                        ScaffoldMessenger.of(context).showSnackBar(
                                          SnackBar(content: Text('AI routine generation failed: $e')),
                                        );
                                      }
                                    },
                              icon: const Icon(Icons.smart_toy_outlined, size: 18),
                              label: Text(aiRoutine == null ? 'Generate with AI' : 'Regenerate Routine'),
                              style: OutlinedButton.styleFrom(
                                foregroundColor: colors.primary,
                                side: BorderSide(color: colors.primary),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(12),
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 24),
                    
                    Row(
                      children: [
                        Expanded(
                          child: TextButton(
                            onPressed: () => Navigator.pop(ctx),
                            child: const Text('Cancel'),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: ElevatedButton(
                            onPressed: () async {
                              String? routineJson;
                              if (aiRoutine != null) {
                                // Override the hour/minute in the schedule if user updated it
                                final schedule = aiRoutine!['schedule'];
                                if (schedule is List && schedule.isNotEmpty) {
                                  final first = schedule.first;
                                  if (first is Map) {
                                    final Map<String, dynamic> mutableFirst = Map<String, dynamic>.from(first);
                                    mutableFirst['hour'] = selectedTime.hour;
                                    mutableFirst['minute'] = selectedTime.minute;
                                    aiRoutine!['schedule'] = [mutableFirst];
                                  }
                                }
                                routineJson = jsonEncode(aiRoutine);
                              } else {
                                final int daysInterval = selectedInterval == 0
                                    ? (customUnit == 'Days'
                                        ? customValue
                                        : (customUnit == 'Weeks'
                                            ? customValue * 7
                                            : customValue * 30))
                                    : (selectedInterval == 1 ? 1 : selectedInterval);
                                final listDays = daysInterval == 1
                                    ? <int>[]
                                    : (daysInterval == 2
                                        ? [1, 3, 5, 7]
                                        : (daysInterval == 3
                                            ? [1, 4, 7]
                                            : (daysInterval == 5
                                                ? [1, 5]
                                                : [1])));
                                final String displayStr = selectedInterval == 0
                                    ? 'Every $customValue ${customUnit.toLowerCase()}'
                                    : (selectedInterval == 1
                                        ? 'Every day'
                                        : 'Every $selectedInterval days');
                                routineJson = jsonEncode({
                                  'display': displayStr,
                                  'message': notificationMessage,
                                  'schedule': [
                                    {'hour': selectedTime.hour, 'minute': selectedTime.minute, 'days': listDays}
                                  ]
                                });
                              }
                              
                              Navigator.pop(ctx);
                              
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(
                                  content: Text('Enabling Focus mode & scheduling alerts...'),
                                  duration: Duration(seconds: 1),
                                ),
                              );
                              
                              try {
                                await appState.enableFocusMode(
                                  tracker,
                                  freqType,
                                  targetLogs,
                                  routineJson,
                                );
                                
                                ScaffoldMessenger.of(context).showSnackBar(
                                  SnackBar(
                                    content: Text('"${tracker.name}" is now Focus tracker! Mandated target set.'),
                                    backgroundColor: Colors.green,
                                  ),
                                );
                              } catch (e) {
                                ScaffoldMessenger.of(context).showSnackBar(
                                  SnackBar(
                                    content: Text('Failed to set Focus tracker: $e'),
                                    backgroundColor: Colors.red,
                                  ),
                                );
                              }
                            },
                            style: ElevatedButton.styleFrom(
                              backgroundColor: Colors.amber.shade600,
                              foregroundColor: Colors.white,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12),
                              ),
                            ),
                            child: const Text('Confirm ★'),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      );
    },
  );
}

void _showHomeConfigureGoalSheet(BuildContext context, Tracker tracker, AppThemeColors colors, bool isDark) {
  showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (ctx) {
      return GoalConfigureSheet(
        tracker: tracker,
        colors: colors,
        isDark: isDark,
        onConfirm: (goalVal, startGoalVal, activityTypeVal, daysVal, selectedFieldId, goalMode) async {
          try {
            final appState = Provider.of<AppState>(context, listen: false);
            await appState.setTrackerGoal(
              tracker.id,
              selectedFieldId,
              goalMode,
              goalVal,
              startGoalVal,
              activityTypeVal,
              daysVal,
            );
            if (context.mounted) {
              Navigator.pop(ctx);
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(content: Text('Goal set successfully! 🏆')),
              );
            }
          } catch (e) {
            if (context.mounted) {
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(content: Text('Failed to set goal: $e')),
              );
            }
            rethrow;
          }
        },
      );
    },
  );
}

void _showHomeTrophiesBottomSheet(BuildContext context, Tracker tracker, AppThemeColors colors, bool isDark) async {
  final appState = Provider.of<AppState>(context, listen: false);
  await appState.fetchTrackerAchievements(tracker.id);

  final entries = await appState.getEntries(tracker.id);

  showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (ctx) {
      return Consumer<AppState>(
        builder: (context, state, child) {
          final achievements = state.trackerAchievements;
          final unlockedCount = achievements.where((a) => a.isUnlocked).length;
          final progressPercent = achievements.isEmpty
              ? 0.0
              : (unlockedCount / achievements.length);

          double sumVal = 0.0;
          if (tracker.targetFieldId != null) {
            for (var entry in entries) {
              sumVal += double.tryParse(entry.values[tracker.targetFieldId]?.toString() ?? '') ?? 0.0;
            }
          }
          final latestVal = entries.isNotEmpty
              ? (double.tryParse(entries.first.values[tracker.targetFieldId]?.toString() ?? '') ?? 0.0)
              : 0.0;

          final streaksList = achievements.where((a) => a.conditionType == 'streak').toList();
          final journeyList = achievements.where((a) => a.conditionType != 'streak').toList();

          return Container(
            height: MediaQuery.of(context).size.height * 0.75,
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: isDark ? const Color(0xFF1C1C1E) : Colors.white,
              borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Center(
                  child: Container(
                    width: 40,
                    height: 4,
                    decoration: BoxDecoration(
                      color: isDark ? Colors.grey[700] : Colors.grey[300],
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Expanded(
                      child: Text(
                        'Trophies & Milestones',
                        style: TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.w900,
                          color: isDark ? Colors.white : Colors.black87,
                        ),
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                      decoration: BoxDecoration(
                        color: Colors.amber.withValues(alpha: 0.15),
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Row(
                        children: [
                          Icon(Icons.emoji_events_rounded, color: Colors.amber, size: 16),
                          const SizedBox(width: 4),
                          Text(
                            '$unlockedCount / ${achievements.length} Unlocked',
                            style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 11, color: Colors.amber),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                
                ClipRRect(
                  borderRadius: BorderRadius.circular(10),
                  child: LinearProgressIndicator(
                    value: progressPercent,
                    minHeight: 8,
                    backgroundColor: isDark ? Colors.grey[800] : Colors.grey[200],
                    valueColor: const AlwaysStoppedAnimation<Color>(Colors.amber),
                  ),
                ),
                const SizedBox(height: 20),

                Expanded(
                  child: ListView(
                    children: [
                      if (streaksList.isNotEmpty) ...[
                        const Text('Consistency Badges', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
                        const SizedBox(height: 8),
                        ...streaksList.map((ach) => _buildHomeAchievementRow(ach, tracker.currentStreak.toDouble(), colors, isDark)),
                        const SizedBox(height: 20),
                      ],
                      if (journeyList.isNotEmpty) ...[
                        const Text('Milestone Journey', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
                        const SizedBox(height: 8),
                        ...journeyList.map((ach) {
                          double cur = tracker.totalLogs.toDouble();
                          if (ach.conditionType == 'accumulated_sum') cur = sumVal;
                          if (ach.conditionType == 'target_value') cur = latestVal;
                          return _buildHomeAchievementRow(ach, cur, colors, isDark);
                        }),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          );
        },
      );
    },
  );
}

Widget _buildHomeAchievementRow(TrackerAchievement ach, double currentValue, AppThemeColors colors, bool isDark) {
  final progressVal = (currentValue / ach.targetValue).clamp(0.0, 1.0);
  
  return Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: AnimatedOpacity(
      duration: const Duration(milliseconds: 300),
      opacity: ach.isUnlocked ? 1.0 : 0.5,
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: ach.isUnlocked
              ? Colors.amber.withValues(alpha: 0.05)
              : (isDark ? Colors.grey[900] : Colors.grey[100]),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: ach.isUnlocked
                ? Colors.amber.withValues(alpha: 0.3)
                : Colors.transparent,
          ),
        ),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: ach.isUnlocked
                    ? Colors.amber.withValues(alpha: 0.15)
                    : (isDark ? Colors.grey[800] : Colors.grey[300]),
                shape: BoxShape.circle,
              ),
              child: Icon(
                ach.isUnlocked
                    ? Icons.emoji_events_rounded
                    : Icons.lock_outline_rounded,
                color: ach.isUnlocked ? Colors.amber : Colors.grey,
                size: 24,
              ),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    ach.title,
                    style: TextStyle(
                      fontWeight: FontWeight.w800,
                      fontSize: 15,
                      color: isDark ? Colors.white : Colors.black87,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    ach.description,
                    style: TextStyle(
                      fontSize: 12,
                      color: isDark ? Colors.grey[400] : Colors.grey[600],
                    ),
                  ),
                  const SizedBox(height: 8),

                  if (!ach.isUnlocked) ...[
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          'Progress: ${(progressVal * 100).toStringAsFixed(0)}%',
                          style: const TextStyle(fontSize: 10, fontWeight: FontWeight.bold),
                        ),
                        Text(
                          '${currentValue.toStringAsFixed(currentValue % 1 == 0 ? 0 : 1)}/${ach.targetValue.toStringAsFixed(ach.targetValue % 1 == 0 ? 0 : 1)}',
                          style: const TextStyle(fontSize: 10, fontWeight: FontWeight.bold),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(4),
                      child: LinearProgressIndicator(
                        value: progressVal,
                        minHeight: 4,
                        backgroundColor: isDark ? Colors.grey[800] : Colors.grey[200],
                        valueColor: AlwaysStoppedAnimation<Color>(colors.primary),
                      ),
                    ),
                    const SizedBox(height: 8),
                  ],

                  Row(
                    children: [
                      Icon(Icons.monetization_on, color: Colors.amber, size: 14),
                      const SizedBox(width: 4),
                      Text(
                        '+${ach.coinReward}',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.bold,
                          color: isDark ? Colors.grey[300] : Colors.grey[700],
                        ),
                      ),
                      const SizedBox(width: 16),
                      Icon(Icons.military_tech_rounded, color: Colors.orange, size: 14),
                      const SizedBox(width: 4),
                      Text(
                        '+${ach.trophyReward} Trophies',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.bold,
                          color: isDark ? Colors.grey[300] : Colors.grey[700],
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    ),
  );
}
