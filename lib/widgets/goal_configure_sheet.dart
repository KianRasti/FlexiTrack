import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../models/models.dart';
import '../providers/app_state.dart';
import '../utils/theme.dart';

class GoalConfigureSheet extends StatefulWidget {
  final Tracker tracker;
  final AppThemeColors colors;
  final bool isDark;
  final Future<void> Function(double goal, double? startGoal, String activityType, int days, String? fieldId, String mode) onConfirm;

  const GoalConfigureSheet({
    Key? key,
    required this.tracker,
    required this.colors,
    required this.isDark,
    required this.onConfirm,
  }) : super(key: key);

  @override
  State<GoalConfigureSheet> createState() => _GoalConfigureSheetState();
}

class _GoalConfigureSheetState extends State<GoalConfigureSheet> {
  late TextEditingController _goalController;
  late TextEditingController _startGoalController;
  late TextEditingController _daysController;
  String? _selectedFieldId;
  late String _goalMode;
  late String _activityType;
  final ScrollController _scrollController = ScrollController();
  late List<TrackerGoal> _activeGoals;
  bool _isSaving = false;

  @override
  void initState() {
    super.initState();
    _activeGoals = List<TrackerGoal>.from(widget.tracker.activeGoals);
    _selectedFieldId = null;
    _goalMode = 'log_count';
    _activityType = 'general';
    _goalController = TextEditingController(text: '');
    _startGoalController = TextEditingController(text: '0');
    _daysController = TextEditingController(text: '30');

    // Smart selection: Target unconfigured metric if one exists to avoid accidental overwrites
    final hasConsistencyGoal = _activeGoals.any((g) => g.targetFieldId == null);
    TrackerField? unconfiguredField;
    for (final f in widget.tracker.fields) {
      if ((f.type == TrackerFieldType.number || f.type == TrackerFieldType.slider || f.type == TrackerFieldType.duration) &&
          !_activeGoals.any((g) => g.targetFieldId == f.id)) {
        unconfiguredField = f;
        break;
      }
    }

    if (!hasConsistencyGoal) {
      _selectMetric(null);
    } else if (unconfiguredField != null) {
      _selectMetric(unconfiguredField.id);
    } else if (_activeGoals.isNotEmpty) {
      _loadGoalIntoForm(_activeGoals.first);
    }
  }

  void _loadGoalIntoForm(TrackerGoal goal) {
    _selectedFieldId = goal.targetFieldId;
    _goalMode = goal.goalMode;
    _activityType = goal.activityType;

    bool isDuration = false;
    if (goal.targetFieldId != null) {
      try {
        final field = widget.tracker.fields.firstWhere((f) => f.id == goal.targetFieldId);
        isDuration = field.type == TrackerFieldType.duration;
      } catch (_) {}
    }

    final displayEndGoal = isDuration ? (goal.endGoal / 60.0) : goal.endGoal;
    final displayStartGoal = isDuration ? (goal.startGoal / 60.0) : goal.startGoal;

    _goalController.text = displayEndGoal.toStringAsFixed(displayEndGoal % 1 == 0 ? 0 : 1);
    _startGoalController.text = displayStartGoal.toStringAsFixed(displayStartGoal % 1 == 0 ? 0 : 1);
    _daysController.text = goal.finalTimeDays.toString();
  }

  void _selectMetric(String? fieldId) {
    setState(() {
      _selectedFieldId = fieldId;
      TrackerGoal? existingGoal;
      for (final g in _activeGoals) {
        if (g.targetFieldId == fieldId) {
          existingGoal = g;
          break;
        }
      }

      if (existingGoal != null) {
        _loadGoalIntoForm(existingGoal);
      } else {
        final appState = Provider.of<AppState>(context, listen: false);
        double startVal = 0.0;
        if (fieldId != null) {
          final entries = appState.recentEntries.where((e) => e.trackerId == widget.tracker.id && e.values.containsKey(fieldId)).toList();
          if (entries.isNotEmpty) {
            final latest = double.tryParse(entries.first.values[fieldId]?.toString() ?? '');
            if (latest != null) startVal = latest;
          }
        }
        _goalMode = fieldId == null ? 'log_count' : (_activityType == 'finance' || _activityType == 'weight' ? 'target_value' : 'accumulated_sum');
        _goalController.text = fieldId == null ? '10' : '';
        _startGoalController.text = startVal % 1 == 0 ? startVal.toInt().toString() : startVal.toStringAsFixed(1);
        _daysController.text = '30';
      }
    });
  }

  @override
  void dispose() {
    _goalController.dispose();
    _startGoalController.dispose();
    _daysController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  void _showGuideDialog() {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Row(
          children: [
            Icon(Icons.auto_awesome_rounded, color: Colors.amber),
            SizedBox(width: 10),
            Text('How Trophy Road Works', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
          ],
        ),
        content: const SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              _GuideStep(
                icon: Icons.flag_rounded,
                color: Colors.blueGrey,
                title: 'Set a Starting Point',
                body: 'Enter where you currently are (e.g. your current weight is 90 kg). This anchors the roadmap to your real situation.',
              ),
              SizedBox(height: 12),
              _GuideStep(
                icon: Icons.adjust_rounded,
                color: Colors.orange,
                title: 'Set a Target',
                body: 'Enter your goal value (e.g. 70 kg to lose weight, or 120 kg to gain weight). The app detects if you are gaining or losing automatically.',
              ),
              SizedBox(height: 12),
              _GuideStep(
                icon: Icons.emoji_events_rounded,
                color: Color(0xFFCD7F32),
                title: 'Milestone Trophies',
                body: 'For goals with 7+ days and 10+ entries, you unlock Bronze, Silver, and Gold milestone trophies at 35%, 70%, and 100% of your journey. Finance goals have 4 milestones.',
              ),
              SizedBox(height: 12),
              _GuideStep(
                icon: Icons.calendar_month_rounded,
                color: Colors.teal,
                title: 'Weekly Streak Trophies',
                body: 'Log every day consistently and earn 1 bonus trophy per week of unbroken streak — based on real clock time, not manual entry dates.',
              ),
              SizedBox(height: 12),
              _GuideStep(
                icon: Icons.info_outline_rounded,
                color: Colors.blueGrey,
                title: 'Casual Goals (No Trophies)',
                body: 'Goals shorter than 7 days or requiring fewer than 10 entries are Casual Goals without milestone trophies.',
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Got it!'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    // Filter numeric fields
    final numericFields = widget.tracker.fields
        .where((f) =>
            f.type == TrackerFieldType.number ||
            f.type == TrackerFieldType.slider ||
            f.type == TrackerFieldType.duration)
        .toList();

    final bool consistencyGoalActive = _activeGoals.any((g) => g.targetFieldId == null);

    // Re-evaluate difficulty metrics on state updates
    final int days = int.tryParse(_daysController.text) ?? 0;
    final double endVal = double.tryParse(_goalController.text) ?? 0.0;
    final double startVal = double.tryParse(_startGoalController.text) ?? 0.0;
    // For log_count: expectedLogs = target number of logs
    // For metric goals: expectedLogs = timeline days (they log daily)
    final int expectedLogs = (_selectedFieldId == null) ? endVal.toInt() : days;

    String tierName = 'Casual Goal';
    String tierDesc = 'Requires at least 7 days & 10 entries to unlock Trophies.';
    int trophies = 0;
    Color badgeColor = Colors.blueGrey;

    // Determine if gaining or losing (only for metric goals)
    final bool hasStartEnd = _selectedFieldId != null && endVal > 0;
    final bool isLosing = hasStartEnd && endVal < startVal;
    final String directionLabel = hasStartEnd
        ? (isLosing ? ' (Losing goal detected)' : ' (Gaining goal detected)')
        : '';

    // Tier qualification: must meet BOTH timeline AND log count requirements
    final bool isHighDiff = _activityType.startsWith('finance') || _activityType == 'business';

    if (days < 7 || expectedLogs < 10) {
      tierName = 'Casual Goal';
      tierDesc = 'Requires at least 7 days & 10 entries to earn Trophies.';
      trophies = 0;
      badgeColor = Colors.blueGrey;
    } else if (isHighDiff) {
      // Financial & Business goals get the high-difficulty 4-milestone roadmap
      tierName = _activityType.contains('debt') ? 'Debt Reduction Roadmap' : 'Wealth & Business Roadmap';
      tierDesc = '4 milestones: 25% → 50% → 75% → 100%.$directionLabel Earns up to 5 Trophies + streak rewards.';
      trophies = 5;
      badgeColor = Colors.teal;
    } else {
      // Standard tier based on timeline length & specialized goal type
      if (days >= 7 && days <= 30) {
        tierName = 'Bronze Tier Roadmap';
        tierDesc = '3 milestones at 35%, 70% & 100%.$directionLabel Earns up to 3 Trophies + weekly streak bonuses.';
        trophies = 3;
        badgeColor = const Color(0xFFCD7F32);
      } else if (days > 30 && days <= 90) {
        tierName = 'Silver Tier Roadmap';
        tierDesc = '3 milestones at 35%, 70% & 100%.$directionLabel Earns up to 3 Trophies + weekly streak bonuses.';
        trophies = 3;
        badgeColor = const Color(0xFFC0C0C0);
      } else if (days > 90 && days <= 180) {
        tierName = 'Gold Tier Roadmap';
        tierDesc = '3 milestones at 35%, 70% & 100%.$directionLabel Earns up to 3 Trophies + weekly streak bonuses.';
        trophies = 3;
        badgeColor = const Color(0xFFFFD700);
      } else {
        tierName = 'Elite Tier Roadmap';
        tierDesc = '3 milestones at 35%, 70% & 100%.$directionLabel Earns up to 3 Trophies + weekly streak bonuses.';
        trophies = 3;
        badgeColor = Colors.purpleAccent;
      }
    }

    return Container(
      padding: EdgeInsets.only(
        bottom: MediaQuery.of(context).viewInsets.bottom + 24,
        top: 20,
        left: 20,
        right: 20,
      ),
      decoration: BoxDecoration(
        color: widget.isDark ? const Color(0xFF1C1C1E) : Colors.white,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Drag handle
            Center(
              child: Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: widget.isDark ? Colors.grey[700] : Colors.grey[300],
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            const SizedBox(height: 16),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'Set a Goal',
                  style: TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w900,
                    color: widget.isDark ? Colors.white : Colors.black87,
                  ),
                ),
                IconButton(
                  onPressed: _showGuideDialog,
                  tooltip: 'How does Trophy Road work?',
                  icon: Icon(
                    Icons.help_outline_rounded,
                    color: widget.colors.primary,
                    size: 22,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),

            // Active Goals List Section
            if (_activeGoals.isNotEmpty) ...[
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    'ACTIVE GOALS FOR THIS TRACKER',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.bold,
                      color: widget.colors.primary,
                      letterSpacing: 1.1,
                    ),
                  ),
                  Text(
                    'Tap to edit',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      color: widget.isDark ? Colors.grey[400] : Colors.grey[600],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              ..._activeGoals.map((goal) {
                String goalLabel = 'Logging Consistency';
                if (goal.targetFieldId != null) {
                  try {
                    goalLabel = widget.tracker.fields.firstWhere((f) => f.id == goal.targetFieldId).label;
                  } catch (_) {
                    goalLabel = 'Metric Goal';
                  }
                }
                final bool isSelected = _selectedFieldId == goal.targetFieldId;
                return Card(
                  margin: const EdgeInsets.only(bottom: 8),
                  color: isSelected
                      ? widget.colors.primary.withValues(alpha: 0.15)
                      : (widget.isDark ? Colors.grey[900] : Colors.grey[100]),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                    side: isSelected
                        ? BorderSide(color: widget.colors.primary, width: 1.5)
                        : BorderSide.none,
                  ),
                  child: ListTile(
                    contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                    onTap: () => _loadGoalIntoForm(goal),
                    title: Text(
                      goalLabel,
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 14,
                        color: isSelected ? widget.colors.primary : null,
                      ),
                    ),
                    subtitle: Text(
                      'Target: ${goal.endGoal.toStringAsFixed(1)}  ·  Timeline: ${goal.finalTimeDays} days',
                      style: const TextStyle(fontSize: 12),
                    ),
                    trailing: IconButton(
                      icon: const Icon(Icons.delete_outline_rounded, color: Colors.redAccent),
                      onPressed: () async {
                        final appState = Provider.of<AppState>(context, listen: false);
                        await appState.deleteTrackerGoal(widget.tracker.id, goal.targetFieldId);
                        setState(() {
                          _activeGoals.removeWhere((g) => g.targetFieldId == goal.targetFieldId);
                          if (_selectedFieldId == goal.targetFieldId) {
                            _selectMetric(null);
                          }
                        });
                      },
                    ),
                  ),
                );
              }),
              const SizedBox(height: 16),
            ],

            // Section 1: Target Metric Cards (Scrollable List to avoid clustering)
            Text(
              'CONFIGURE GOAL FOR:',
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.bold,
                color: widget.colors.primary,
                letterSpacing: 1.1,
              ),
            ),
            const SizedBox(height: 10),
            
            Container(
              height: 150,
              decoration: BoxDecoration(
                border: Border.all(
                  color: widget.isDark ? Colors.grey[900]! : Colors.grey[200]!,
                ),
                borderRadius: BorderRadius.circular(16),
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(16),
                child: Scrollbar(
                  controller: _scrollController,
                  thumbVisibility: true,
                  child: ListView(
                    controller: _scrollController,
                    padding: const EdgeInsets.all(8),
                    children: [
                      // Overall Consistency Card
                      _buildMetricCard(
                        title: 'Logging Consistency',
                        subtitle: consistencyGoalActive
                            ? 'Active Goal · Tap to edit or update'
                            : 'Track how consistently you log entries daily',
                        icon: Icons.calendar_today_rounded,
                        isSelected: _selectedFieldId == null,
                        onTap: () => _selectMetric(null),
                      ),
                      if (numericFields.isNotEmpty) const SizedBox(height: 8),

                      // Numeric Fields Cards
                      ...numericFields.map((f) {
                        IconData fieldIcon = Icons.tag_rounded;
                        if (f.type == TrackerFieldType.duration) {
                          fieldIcon = Icons.timer_outlined;
                        } else if (f.type == TrackerFieldType.slider) {
                          fieldIcon = Icons.linear_scale_rounded;
                        }
                        final bool hasGoal = _activeGoals.any((g) => g.targetFieldId == f.id);

                        return Padding(
                          padding: const EdgeInsets.only(bottom: 8.0),
                          child: _buildMetricCard(
                            title: f.label,
                            subtitle: hasGoal
                                ? 'Active Goal · Tap to edit or update'
                                : 'Track custom values logged for this metric',
                            icon: fieldIcon,
                            isSelected: _selectedFieldId == f.id,
                            onTap: () => _selectMetric(f.id),
                          ),
                        );
                      }),
                      if (consistencyGoalActive && numericFields.isEmpty)
                        const Center(
                          child: Padding(
                            padding: EdgeInsets.all(24.0),
                            child: Text('All metrics have active goals configured!', style: TextStyle(fontSize: 13, fontStyle: FontStyle.italic)),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ),

            const SizedBox(height: 16),

            // Section 2: Challenge Mode (only if field chosen)
            if (_selectedFieldId != null) ...[
              Text(
                'GOAL CHALLENGE TYPE',
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.bold,
                  color: widget.colors.primary,
                  letterSpacing: 1.1,
                ),
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: _buildChallengeCard(
                      title: 'Total of Values',
                      subtitle: 'Sum of all logs',
                      icon: Icons.add_chart_rounded,
                      isSelected: _goalMode == 'accumulated_sum',
                      onTap: () => setState(() => _goalMode = 'accumulated_sum'),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: _buildChallengeCard(
                      title: 'Peak Value',
                      subtitle: 'Single highest log',
                      icon: Icons.ads_click_rounded,
                      isSelected: _goalMode == 'target_value',
                      onTap: () => setState(() => _goalMode = 'target_value'),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
            ],

            if (_selectedFieldId != null) ...[
              Builder(
                builder: (context) {
                  bool isDuration = false;
                  try {
                    final field = widget.tracker.fields.firstWhere((f) => f.id == _selectedFieldId);
                    isDuration = field.type == TrackerFieldType.duration;
                  } catch (_) {}

                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        isDuration ? 'STARTING BASELINE VALUE (MINUTES)' : 'STARTING BASELINE VALUE',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.bold,
                          color: widget.isDark ? Colors.grey[400] : Colors.grey[600],
                        ),
                      ),
                      const SizedBox(height: 8),
                      TextField(
                        controller: _startGoalController,
                        keyboardType: const TextInputType.numberWithOptions(decimal: true),
                        decoration: InputDecoration(
                          filled: true,
                          fillColor: widget.isDark ? Colors.grey[900] : Colors.grey[100],
                          border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
                          hintText: isDuration ? 'e.g. 10 (10 minutes)' : 'e.g. 90 (your starting point)',
                          contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                        ),
                        onChanged: (v) => setState(() {}),
                      ),
                    ],
                  );
                }
              ),
              const SizedBox(height: 16),
            ],

            // Section 3: Inputs
            Builder(
              builder: (context) {
                bool isDuration = false;
                if (_selectedFieldId != null) {
                  try {
                    final field = widget.tracker.fields.firstWhere((f) => f.id == _selectedFieldId);
                    isDuration = field.type == TrackerFieldType.duration;
                  } catch (_) {}
                }

                return Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            isDuration ? 'GOAL TARGET (MINUTES)' : 'GOAL TARGET',
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.bold,
                              color: widget.isDark ? Colors.grey[400] : Colors.grey[600],
                            ),
                          ),
                          const SizedBox(height: 8),
                          TextField(
                            controller: _goalController,
                            keyboardType: const TextInputType.numberWithOptions(decimal: true),
                            decoration: InputDecoration(
                              filled: true,
                              fillColor: widget.isDark ? Colors.grey[900] : Colors.grey[100],
                              border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
                              hintText: isDuration ? 'e.g. 30 (30 minutes)' : 'e.g. 50',
                              contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                            ),
                            onChanged: (v) => setState(() {}),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 16),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'GOAL TIMELINE (DAYS)',
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.bold,
                              color: widget.isDark ? Colors.grey[400] : Colors.grey[600],
                            ),
                          ),
                          const SizedBox(height: 8),
                          TextField(
                            controller: _daysController,
                            keyboardType: TextInputType.number,
                            decoration: InputDecoration(
                              filled: true,
                              fillColor: widget.isDark ? Colors.grey[900] : Colors.grey[100],
                              border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
                              hintText: 'e.g. 30',
                              contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                              suffixIcon: IconButton(
                                icon: const Icon(Icons.calendar_today_rounded, size: 18),
                                onPressed: () async {
                                  final DateTime? picked = await showDatePicker(
                                    context: context,
                                    initialDate: DateTime.now().add(const Duration(days: 7)),
                                    firstDate: DateTime.now().add(const Duration(days: 1)),
                                    lastDate: DateTime.now().add(const Duration(days: 365 * 5)),
                                  );
                                  if (picked != null) {
                                    final now = DateTime.now();
                                    final todayDate = DateTime(now.year, now.month, now.day);
                                    final pickedDate = DateTime(picked.year, picked.month, picked.day);
                                    final diff = pickedDate.difference(todayDate).inDays;
                                    _daysController.text = diff.toString();
                                    setState(() {});
                                  }
                                },
                              ),
                            ),
                            onChanged: (v) => setState(() {}),
                          ),
                        ],
                      ),
                    ),
                  ],
                );
              }
            ),
            if (days > 0 && days < 7) ...[
              const SizedBox(height: 10),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                decoration: BoxDecoration(
                  color: Colors.amber.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: Colors.amber.withValues(alpha: 0.35)),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.info_outline_rounded, color: Colors.amber, size: 18),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        '7-Day Trophy Requirement: Goals must be set for at least 7 days to yield Trophy rewards. Shorter goals are Casual (0 Trophies).',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: widget.isDark ? Colors.amber[200] : Colors.amber[900],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ] else if (days >= 7) ...[
              const SizedBox(height: 10),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                decoration: BoxDecoration(
                  color: Colors.teal.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: Colors.teal.withValues(alpha: 0.3)),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.emoji_events_rounded, color: Colors.teal, size: 16),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'Qualifies for Milestone Trophies (Earn up to $trophies 🏆)',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: widget.isDark ? Colors.tealAccent : Colors.teal[800],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
            const SizedBox(height: 20),

            Text(
              'GOAL TYPE (DEFINES DYNAMIC TROPHY ROAD & MILESTONES)',
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.bold,
                color: widget.colors.primary,
                letterSpacing: 1.1,
              ),
            ),
            const SizedBox(height: 10),
            DropdownButtonFormField<String>(
              initialValue: _activityType.isEmpty ? 'general' : _activityType,
              dropdownColor: widget.isDark ? const Color(0xFF1C1C1E) : Colors.white,
              isExpanded: true,
              decoration: InputDecoration(
                filled: true,
                fillColor: widget.isDark ? Colors.grey[900] : Colors.grey[100],
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: BorderSide.none),
                contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
              ),
              items: const [
                DropdownMenuItem(value: 'general', child: Text('🎯 Habit & Routine Consistency')),
                DropdownMenuItem(value: 'finance_savings', child: Text('💰 Financial Savings & Wealth (High Difficulty)')),
                DropdownMenuItem(value: 'finance_debt', child: Text('📉 Debt & Expense Cutback (High Difficulty)')),
                DropdownMenuItem(value: 'weight', child: Text('⚖️ Weight Management (Loss / Gain)')),
                DropdownMenuItem(value: 'muscle', child: Text('🏋️ Strength & Muscle Building')),
                DropdownMenuItem(value: 'cardio', child: Text('🏃 Endurance, Distance & Running')),
                DropdownMenuItem(value: 'study', child: Text('📚 Study, Reading & Skill Learning')),
                DropdownMenuItem(value: 'mindfulness', child: Text('🧘 Mindfulness, Sleep & Meditation')),
                DropdownMenuItem(value: 'time_reduction', child: Text('⏱️ Screen Time & Vice Reduction')),
                DropdownMenuItem(value: 'health', child: Text('💧 Health, Water & Daily Nutrition')),
                DropdownMenuItem(value: 'business', child: Text('🚀 Business & Career Projects (High Difficulty)')),
                DropdownMenuItem(value: 'creative', child: Text('🎨 Creative Projects & Hobbies')),
                DropdownMenuItem(value: 'custom', child: Text('⭐ Custom Personal Challenge')),
              ],
              onChanged: (val) {
                if (val != null) {
                  setState(() {
                    _activityType = val;
                    if (_selectedFieldId != null) {
                      if (val == 'finance_debt' || val == 'time_reduction' || val == 'weight') {
                        _goalMode = 'target_value';
                      } else if (val == 'cardio' || val == 'study') {
                        _goalMode = 'accumulated_sum';
                      }
                    }
                  });
                }
              },
            ),
            const SizedBox(height: 20),

            // Section 4: Difficulty Preview Badge
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: badgeColor.withValues(alpha: 0.08),
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: badgeColor.withValues(alpha: 0.25), width: 1.5),
              ),
              child: Row(
                children: [
                  Icon(
                    Icons.emoji_events_rounded,
                    color: badgeColor,
                    size: 36,
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                tierName,
                                style: TextStyle(
                                  fontWeight: FontWeight.w900,
                                  fontSize: 15,
                                  color: badgeColor,
                                ),
                              ),
                            ),
                            if (trophies > 0)
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                decoration: BoxDecoration(
                                  color: badgeColor.withValues(alpha: 0.18),
                                  borderRadius: BorderRadius.circular(20),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(Icons.emoji_events_rounded, color: badgeColor, size: 13),
                                    const SizedBox(width: 4),
                                    Text(
                                      'Up to $trophies',
                                      style: TextStyle(
                                        fontSize: 11,
                                        fontWeight: FontWeight.bold,
                                        color: badgeColor,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                          ],
                        ),
                        const SizedBox(height: 4),
                        Text(
                          tierDesc,
                          style: TextStyle(
                            fontSize: 12,
                            color: widget.isDark ? Colors.grey[300] : Colors.grey[700],
                            height: 1.3,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 24),

            // Action Buttons
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: () => Navigator.pop(context),
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(vertical: 16),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                    ),
                    child: const Text('Cancel'),
                  ),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: ElevatedButton(
                    onPressed: _isSaving ? null : () async {
                      final double rawGoalVal = double.tryParse(_goalController.text) ?? 0.0;
                      final int daysVal = int.tryParse(_daysController.text) ?? 0;
                      if (rawGoalVal <= 0.0 || daysVal <= 0) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(content: Text('Please enter valid positive target values.')),
                        );
                        return;
                      }
                      final double rawStartVal = double.tryParse(_startGoalController.text) ?? 0.0;
                      
                      // Detect if selected field is a Duration type
                      bool isDuration = false;
                      if (_selectedFieldId != null) {
                        try {
                          final field = widget.tracker.fields.firstWhere((f) => f.id == _selectedFieldId);
                          isDuration = field.type == TrackerFieldType.duration;
                        } catch (_) {}
                      }

                      // Convert minutes input to seconds for Durations to match database logs
                      final double finalGoalVal = isDuration ? rawGoalVal * 60.0 : rawGoalVal;
                      final double? finalStartVal = _selectedFieldId == null 
                          ? null 
                          : (isDuration ? rawStartVal * 60.0 : rawStartVal);

                      setState(() => _isSaving = true);
                      try {
                        await widget.onConfirm(
                          finalGoalVal,
                          finalStartVal,
                          _activityType,
                          daysVal,
                          _selectedFieldId,
                          _goalMode,
                        );
                      } catch (_) {
                        if (mounted) {
                          setState(() => _isSaving = false);
                        }
                      }
                    },
                    style: ElevatedButton.styleFrom(
                      backgroundColor: widget.colors.primary,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 16),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                      elevation: 0,
                    ),
                    child: _isSaving
                        ? const SizedBox(
                            width: 20,
                            height: 20,
                            child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                          )
                        : Text(_activeGoals.any((g) => g.targetFieldId == _selectedFieldId) ? 'Update Goal' : 'Set Goal'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildMetricCard({
    required String title,
    required String subtitle,
    required IconData icon,
    required bool isSelected,
    required VoidCallback onTap,
  }) {
    final cardBorderColor = isSelected
        ? widget.colors.primary
        : (widget.isDark ? Colors.grey[800]! : Colors.grey[300]!);

    final cardBgColor = isSelected
        ? widget.colors.primary.withValues(alpha: widget.isDark ? 0.15 : 0.05)
        : (widget.isDark ? Colors.transparent : Colors.grey[50]!);

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        decoration: BoxDecoration(
          color: cardBgColor,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: cardBorderColor,
            width: isSelected ? 2.0 : 1.0,
          ),
        ),
        child: Row(
          children: [
            Icon(
              icon,
              color: isSelected ? widget.colors.primary : (widget.isDark ? Colors.grey[400] : Colors.grey[600]),
              size: 24,
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 14,
                      color: widget.isDark ? Colors.white : Colors.black87,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    subtitle,
                    style: TextStyle(
                      fontSize: 11,
                      color: widget.isDark ? Colors.grey[400] : Colors.grey[600],
                    ),
                  ),
                ],
              ),
            ),
            if (isSelected)
              Icon(
                Icons.check_circle_rounded,
                color: widget.colors.primary,
                size: 20,
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildChallengeCard({
    required String title,
    required String subtitle,
    required IconData icon,
    required bool isSelected,
    required VoidCallback onTap,
  }) {
    final cardBorderColor = isSelected
        ? widget.colors.primary
        : (widget.isDark ? Colors.grey[800]! : Colors.grey[300]!);

    final cardBgColor = isSelected
        ? widget.colors.primary.withValues(alpha: widget.isDark ? 0.15 : 0.05)
        : (widget.isDark ? Colors.transparent : Colors.grey[50]!);

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: cardBgColor,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: cardBorderColor,
            width: isSelected ? 2.0 : 1.0,
          ),
        ),
        child: Column(
          children: [
            Icon(
              icon,
              color: isSelected ? widget.colors.primary : (widget.isDark ? Colors.grey[400] : Colors.grey[600]),
              size: 24,
            ),
            const SizedBox(height: 6),
            Text(
              title,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontWeight: FontWeight.bold,
                fontSize: 13,
                color: widget.isDark ? Colors.white : Colors.black87,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              subtitle,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 10,
                color: widget.isDark ? Colors.grey[400] : Colors.grey[600],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Small guide step row used in the How Trophy Road Works dialog
class _GuideStep extends StatelessWidget {
  final IconData icon;
  final Color color;
  final String title;
  final String body;

  const _GuideStep({
    required this.icon,
    required this.color,
    required this.title,
    required this.body,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          padding: const EdgeInsets.all(6),
          decoration: BoxDecoration(
            color: color.withValues(alpha: 0.15),
            shape: BoxShape.circle,
          ),
          child: Icon(icon, color: color, size: 18),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
              const SizedBox(height: 3),
              Text(body, style: const TextStyle(fontSize: 12, height: 1.4)),
            ],
          ),
        ),
      ],
    );
  }
}
