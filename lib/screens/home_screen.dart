import 'dart:io';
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
import '../widgets/home_summary_card.dart';

import '../services/telemetry_service.dart';
import 'schema_editor_screen.dart';
import 'tracker_view_screen.dart';
import 'trophy_analytics_screen.dart';
import 'create_tracker_screen.dart';
import 'login_screen.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'profile_screen.dart';
import '../services/ad_service.dart';
import 'dart:developer' as developer;
import '../utils/error_mapper.dart';
import '../widgets/flexi_error_ui.dart';
import '../widgets/custom_avatar_renderer.dart';
import '../widgets/home_gestures_guide_overlay.dart';
import '../widgets/app_scrollable_container.dart';

class HomeScreen extends StatefulWidget {
  final GlobalKey? summaryCardKey;
  final VoidCallback? onStartShowcase;

  const HomeScreen({
    super.key,
    this.summaryCardKey,
    this.onStartShowcase,
  });

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  String _activeCategory = 'all';
  String _searchQuery = '';
  bool _isSearching = false;
  late ConfettiController _confettiController;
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

  bool _showGuideOverlay = false;

  @override
  void initState() {
    super.initState();
    _confettiController = ConfettiController(duration: const Duration(seconds: 3));
    WidgetsBinding.instance.addPostFrameCallback((_) => _checkGuidePrompt());
  }

  Future<void> _checkGuidePrompt() async {
    final should = await HomeGesturesGuideOverlay.shouldShow();
    if (should && mounted) {
      setState(() => _showGuideOverlay = true);
    }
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
        FlexiUI.showSnackBar(
          context,
          message: '🏆 Weekly Focus Target Complete! Jackpot: +$earned Coins!',
          icon: Icons.stars_rounded,
          backgroundColor: Colors.indigo[800],
          duration: const Duration(seconds: 3),
        );
      });
    }

    // Individual Focus Log Completion
    if (appState.focusCompletedEarned > 0) {
      final earned = appState.focusCompletedEarned;
      appState.clearFocusCompletedEarned();
      WidgetsBinding.instance.addPostFrameCallback((_) {
        FlexiUI.showSnackBar(
          context,
          message: 'Focus Log Completed! Reward: 🪙 $earned Coins',
          icon: Icons.check_circle_rounded,
          backgroundColor: Colors.teal[800],
          duration: const Duration(seconds: 3),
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
                          GestureDetector(
                            onTap: () {
                              HapticFeedback.lightImpact();
                              Navigator.push(
                                context,
                                MaterialPageRoute(
                                  builder: (_) => const ProfileScreen(),
                                ),
                              );
                            },
                            child: Tooltip(
                              message: 'View Profile',
                              child: _buildHeaderAvatar(appState, colors, isDark),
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
                          const SizedBox(width: 4),
                          IconButton(
                            icon: Container(
                              padding: const EdgeInsets.all(5),
                              decoration: BoxDecoration(
                                color: colors.primary.withValues(alpha: 0.15),
                                shape: BoxShape.circle,
                              ),
                              child: Icon(Icons.add_rounded, size: 20, color: colors.primary),
                            ),
                            tooltip: 'Create Tracker',
                            onPressed: () async {
                              HapticFeedback.lightImpact();
                              final result = await Navigator.push(
                                context,
                                MaterialPageRoute(
                                  builder: (context) => const CreateTrackerScreen(),
                                ),
                              );
                              if (result == true && context.mounted) {
                                final user = Supabase.instance.client.auth.currentUser;
                                final isAnonymous = user == null || user.isAnonymous;
                                
                                ScaffoldMessenger.of(context).clearSnackBars();
                                ScaffoldMessenger.of(context).showSnackBar(
                                  SnackBar(
                                    content: Text(isAnonymous 
                                      ? 'Tracker created locally! Sign in to back up your data to the cloud.' 
                                      : 'Tracker created and synced to the cloud!'),
                                    backgroundColor: Colors.green,
                                    duration: const Duration(seconds: 4),
                                    action: isAnonymous ? SnackBarAction(
                                      textColor: Colors.white,
                                      label: 'Sign In',
                                      onPressed: () {
                                        Navigator.push(
                                          context,
                                          MaterialPageRoute(builder: (_) => const LoginScreen()),
                                        );
                                      },
                                    ) : null,
                                  ),
                                );
                              }
                            },
                          ),
                          IconButton(
                            icon: const Icon(Icons.help_outline),
                            tooltip: 'App Tour Guide',
                            onPressed: () {
                              setState(() => _showGuideOverlay = true);
                              if (widget.onStartShowcase != null) {
                                widget.onStartShowcase!();
                              }
                            },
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

                 const SizedBox(height: 120), // Padding for bottom nav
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
          if (_showGuideOverlay)
            HomeGesturesGuideOverlay(
              onDismiss: () => setState(() => _showGuideOverlay = false),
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

  Widget _buildHeaderAvatar(AppState appState, AppThemeColors colors, bool isDark) {
    final avatar = appState.userAvatar.trim();
    final equippedCustoms = appState.getEquippedCustomItems();

    Widget avatarWidget;

    // 1. If custom shop items are equipped, CustomAvatarRenderer is needed for layered SVG rendering
    if (equippedCustoms.isNotEmpty) {
      avatarWidget = CustomAvatarRenderer(
        avatarState: appState.profile?.avatarState != null
            ? Map<String, String>.from(appState.profile!.avatarState!.map((k, v) => MapEntry(k, v.toString())))
            : {'seed': 'default'},
        equippedCustomItems: equippedCustoms,
        size: 40,
      );
    } else if (avatar.startsWith('http://') || avatar.startsWith('https://')) {
      // 2. Remote URL avatar (DiceBear PNG, Google Sign-in photo, Supabase storage)
      avatarWidget = Image.network(
        avatar,
        fit: BoxFit.cover,
        loadingBuilder: (context, child, loadingProgress) {
          if (loadingProgress == null) return child;
          return Center(
            child: SizedBox(
              width: 16,
              height: 16,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                color: colors.primary,
                value: loadingProgress.expectedTotalBytes != null
                    ? loadingProgress.cumulativeBytesLoaded / loadingProgress.expectedTotalBytes!
                    : null,
              ),
            ),
          );
        },
        errorBuilder: (context, error, stackTrace) {
          return _buildAvatarFallback(appState, colors);
        },
      );
    } else if (avatar.isNotEmpty) {
      // 3. Local file path safely verified without throwing on malformed paths
      bool fileExists = false;
      try {
        fileExists = File(avatar).existsSync();
      } catch (_) {
        fileExists = false;
      }

      if (fileExists) {
        avatarWidget = Image.file(
          File(avatar),
          fit: BoxFit.cover,
          errorBuilder: (context, error, stackTrace) {
            return _buildAvatarFallback(appState, colors);
          },
        );
      } else {
        avatarWidget = _buildAvatarFallback(appState, colors);
      }
    } else {
      // 4. Default avatar fallback
      avatarWidget = _buildAvatarFallback(appState, colors);
    }

    return Container(
      width: 42,
      height: 42,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: colors.surfaceContainerLow,
        border: Border.all(
          color: colors.primary.withValues(alpha: 0.35),
          width: 2,
        ),
        boxShadow: [
          BoxShadow(
            color: colors.primary.withValues(alpha: 0.12),
            blurRadius: 6,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: ClipOval(
        child: SizedBox(
          width: 40,
          height: 40,
          child: avatarWidget,
        ),
      ),
    );
  }

  Widget _buildAvatarFallback(AppState appState, AppThemeColors colors) {
    if (appState.profile?.avatarState != null) {
      return CustomAvatarRenderer(
        avatarState: Map<String, String>.from(
          appState.profile!.avatarState!.map((k, v) => MapEntry(k, v.toString())),
        ),
        equippedCustomItems: appState.getEquippedCustomItems(),
        size: 40,
      );
    }
    return Container(
      color: colors.primary.withValues(alpha: 0.1),
      child: Icon(Icons.person, color: colors.primary, size: 24),
    );
  }
}

class SwipeableTrackerCard extends StatelessWidget {
  final Tracker tracker;
  final Category? category;

  const SwipeableTrackerCard({super.key, required this.tracker, this.category});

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
            icon: tracker.pinned ? Icons.push_pin_outlined : Icons.push_pin_rounded,
            label: tracker.pinned ? 'Unpin' : 'Pin',
          ),
          SlidableAction(
            onPressed: (context) async {
              if (appState.isPro) {
                try {
                  await appState.copyTracker(tracker);
                  if (context.mounted) {
                    FlexiUI.showSuccessSnackBar(context, message: 'Tracker copied successfully!');
                  }
                } catch (e) {
                  if (context.mounted) {
                    FlexiUI.showErrorSnackBar(context, message: ErrorMapper.map(e));
                  }
                }
                return;
              }

              // Free tier
              final bool adSuccess = await AdService.instance.showRewardedAd(
                onRewardEarned: () {
                  developer.log('User watched ad to copy tracker', name: 'Monetization');
                },
                onFailed: () {
                  if (context.mounted) {
                    FlexiUI.showSnackBar(
                      context,
                      message: 'No ads available currently. Please try again later or upgrade.',
                      backgroundColor: Colors.orange,
                    );
                  }
                },
              );

              if (adSuccess) {
                try {
                  await appState.copyTracker(tracker);
                  if (context.mounted) {
                    FlexiUI.showSuccessSnackBar(context, message: 'Tracker copied successfully!');
                  }
                } catch (e) {
                  if (context.mounted) {
                    FlexiUI.showErrorSnackBar(context, message: ErrorMapper.map(e));
                  }
                }
              }
            },
            backgroundColor: Colors.amber,
            foregroundColor: Colors.white,
            icon: Icons.copy_rounded,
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
            icon: Icons.edit_rounded,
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
            icon: Icons.delete_outline_rounded,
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
                        'TOTAL ENTRIES',
                        style: TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.bold,
                          color: isDark ? Colors.grey[500] : Colors.grey[400],
                          letterSpacing: 1.0,
                        ),
                      ),
                      Text(
                        '${math.max(tracker.totalLogs, recentEntries.length)}',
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
                              (e) => e.effectiveInputDate.toIso8601String().startsWith(
                                date,
                              ),
                            )
                            .length;
                        final maxCount = [
                          ...last7Days.map(
                            (d) => recentEntries
                                .where(
                                  (e) => e.effectiveInputDate
                                      .toIso8601String()
                                      .startsWith(d),
                                )
                                .length,
                          ),
                        ].reduce((a, b) => a > b ? a : b).clamp(1, double.infinity).toInt();
                        final isToday = date == last7Days.last;
                        return Container(
                          width: 10,
                          height: 32 * (count / maxCount).clamp(0.12, 1.0),
                          decoration: BoxDecoration(
                            color: isToday
                                ? colors.primary.withValues(alpha: 0.85)
                                : (count > 0 
                                    ? colors.primary.withValues(alpha: 0.45)
                                    : (isDark ? Colors.grey[800] : Colors.grey[300])),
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


class _TrophyCounterWidget extends StatelessWidget {
  final int trophies;
  const _TrophyCounterWidget({required this.trophies});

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
              FlexiUI.showSuccessSnackBar(context, message: 'Goal set successfully! 🏆');
            }
          } catch (e) {
            if (context.mounted) {
              FlexiUI.showErrorSnackBar(context, message: 'Failed to set goal: $e');
            }
            rethrow;
          }
        },
      );
    },
  );
}
