import 'dart:io';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:showcaseview/showcaseview.dart';
import '../providers/app_state.dart';
import '../models/models.dart';
import '../utils/theme.dart';
import 'package:flutter_slidable/flutter_slidable.dart';
import '../widgets/sakura_background.dart';

import '../services/telemetry_service.dart';
import 'schema_editor_screen.dart';
import 'tracker_view_screen.dart';
import '../widgets/limit_reached_modal.dart';
import '../services/ad_service.dart';
import 'dart:developer' as developer;
import '../utils/error_mapper.dart';
import '../widgets/flexi_error_ui.dart';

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
    }).toList()..sort((a, b) => (b.pinned ? 1 : 0).compareTo(a.pinned ? 1 : 0));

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
      child: SafeArea(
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
                          CircleAvatar(
                            radius: 20,
                            backgroundColor: isDark ? Colors.grey[800] : Colors.grey[200],
                            backgroundImage: appState.userAvatar.startsWith('http')
                                ? NetworkImage(appState.userAvatar) as ImageProvider
                                : File(appState.userAvatar).existsSync()
                                    ? FileImage(File(appState.userAvatar)) as ImageProvider
                                    // THE FALLBACK: Default DiceBear
                                    : const NetworkImage('https://api.dicebear.com/9.x/avataaars/png?seed=guest&size=340') as ImageProvider,
                          ),
                          const SizedBox(width: 12),
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              if (appState.isAuthenticated && appState.profile?.username != null && appState.profile!.username!.isNotEmpty)
                                Text(
                                  '@${appState.profile!.username}',
                                  style: TextStyle(
                                    fontSize: 13,
                                    color: isDark
                                        ? colors.onSurfaceVariant
                                        : colors.onSurfaceVariant,
                                  ),
                                ),
                              Text(
                                appState.getDisplayName(),
                                style: const TextStyle(
                                  fontSize: 18,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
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
                  title: 'Weekly Logging Summary',
                  description:
                      'Visualize your weekly tracking activities. Monitor your entries count, review completion patterns, and check your habit trend percentage vs the previous period.',
                  child: Container(
                    padding: const EdgeInsets.all(20),
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        colors: [colors.primary, colors.primary],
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
                    child: SakuraCardBackground(
                      isEnabled: appState.activeTheme == 'blossom',
                      flowerColor: Colors.white,
                      stamenColor: Colors.white,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  const Text(
                                    'Weekly Summary',
                                    style: TextStyle(
                                      color: Colors.white70,
                                      fontSize: 13,
                                      fontWeight: FontWeight.w500,
                                    ),
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    '$totalEntries Entries',
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontSize: 24,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                ],
                              ),
                              Container(
                                padding: const EdgeInsets.all(8),
                                decoration: BoxDecoration(
                                  color: Colors.white24,
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: const Icon(
                                  Icons.insights,
                                  color: Colors.white,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 16),
                          SizedBox(
                            height: 64,
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.end,
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: entriesPerDay.map((count) {
                                final heightPercent = maxEntries > 0
                                    ? (count / maxEntries).clamp(0.1, 1.0)
                                    : 0.1;
                                return AnimatedContainer(
                                  duration: const Duration(milliseconds: 500),
                                  width: 8,
                                  height: 64 * heightPercent,
                                  decoration: BoxDecoration(
                                    color: Colors.white.withValues(alpha: 
                                      count == 0
                                          ? 0.3
                                          : 0.8 + (count / maxEntries) * 0.2,
                                    ),
                                    borderRadius: BorderRadius.circular(4),
                                  ),
                                );
                              }).toList(),
                            ),
                          ),
                          const SizedBox(height: 12),
                          Row(
                            children: [
                              Icon(
                                trend > 0
                                    ? Icons.trending_up
                                    : trend < 0
                                    ? Icons.trending_down
                                    : Icons.trending_flat,
                                color: Colors.white70,
                                size: 16,
                              ),
                              const SizedBox(width: 4),
                              Text(
                                '${trend > 0 ? "+" : ""}$trend% vs previous period',
                                style: const TextStyle(
                                  color: Colors.white70,
                                  fontSize: 12,
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                ),

                const SizedBox(height: 24),
                const Text(
                  'My Trackers',
                  style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 12),

                // Categories Filter
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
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
                    return [
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 12.0),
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
                      ...trackersInCat.map((tracker) => SwipeableTrackerCard(
                        tracker: tracker,
                        category: c,
                      )),
                    ];
                  }),
                  if (groupedFiltered.containsKey('Uncategorized')) ...[
                    Padding(
                       padding: const EdgeInsets.symmetric(vertical: 12.0),
                       child: Row(
                         children: [
                           const Icon(Icons.category, color: Colors.grey, size: 18),
                           const SizedBox(width: 8),
                           Text(
                             'UNCATEGORIZED',
                             style: TextStyle(
                               fontSize: 12,
                               fontWeight: FontWeight.bold,
                               color: isDark ? Colors.grey[400] : Colors.grey[600],
                               letterSpacing: 1.1,
                             ),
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
              final scaffoldMessenger = ScaffoldMessenger.of(context);
              if (appState.isPro) {
                try {
                  await appState.copyTracker(tracker);
                  scaffoldMessenger.showSnackBar(
                    const SnackBar(
                      content: Text('Tracker copied successfully!'),
                      backgroundColor: Colors.green,
                    ),
                  );
                } catch (e) {
                  FlexiUI.showErrorSnackBar(context, message: ErrorMapper.map(e));
                }
                return;
              }

              // Free tier
              if (appState.trackers.length >= 7) {
                showTrackerLimitModal(context);
                return;
              }

              final bool adSuccess = await AdService.instance.showRewardedAd(
                onRewardEarned: () {
                  developer.log('User watched ad to copy tracker', name: 'Monetization');
                },
                onFailed: () {
                  scaffoldMessenger.showSnackBar(
                    const SnackBar(
                      content: Text('No ads available currently. Please try again later or upgrade.'),
                      backgroundColor: Colors.orange,
                    ),
                  );
                },
              );

              if (adSuccess) {
                try {
                  await appState.copyTracker(tracker);
                  scaffoldMessenger.showSnackBar(
                    const SnackBar(
                      content: Text('Tracker copied successfully!'),
                      backgroundColor: Colors.green,
                    ),
                  );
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
              bool confirm = await showDialog(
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
          Navigator.push(
            context,
            MaterialPageRoute(
              builder: (_) => TrackerViewScreen(tracker: tracker),
            ),
          );
        },
        child: Container(
          margin: const EdgeInsets.only(bottom: 12),
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: isDark ? colors.surfaceContainerLowest : colors.surfaceContainerLowest,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: isDark ? Colors.grey[800]! : Colors.grey[200]!,
            ),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.02),
                blurRadius: 4,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          child: SakuraCardBackground(
            isEnabled: appState.activeTheme == 'blossom',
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
                                  if (tracker.pinned) ...[
                                    const SizedBox(width: 4),
                                    Icon(
                                      Icons.push_pin,
                                      size: 14,
                                      color: colors.primary,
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
                  Icon(
                    Icons.chevron_right,
                    color: isDark ? Colors.grey[600] : Colors.grey[300],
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
            ])),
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
