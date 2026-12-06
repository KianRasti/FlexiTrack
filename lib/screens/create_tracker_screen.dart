import 'dart:async';
import 'dart:convert';
import 'dart:developer' as developer;
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../providers/app_state.dart';
import '../services/ai_service.dart';
import '../utils/theme.dart';
import 'schema_editor_screen.dart';
import 'agent_copilot_screen.dart';
import '../widgets/create_category_bottom_sheet.dart';
import '../services/ad_service.dart';
import '../services/ai_quota_service.dart';
import '../services/telemetry_service.dart';
import '../models/models.dart';
import 'login_screen.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../utils/error_mapper.dart';
import '../widgets/flexi_error_ui.dart';
import '../widgets/spotlight_chalk_overlay.dart';

class CreateTrackerScreen extends StatefulWidget {
  final bool isDemoMode;
  const CreateTrackerScreen({super.key, this.isDemoMode = false});

  @override
  State<CreateTrackerScreen> createState() => _CreateTrackerScreenState();
}

class _CreateTrackerScreenState extends State<CreateTrackerScreen> {
  final GlobalKey _sendButtonKey = GlobalKey();
  final GlobalKey _buildTrackerKey = GlobalKey();
  final GlobalKey _demoCategoryPickerKey = GlobalKey();
  final GlobalKey _promptInputKey = GlobalKey();
  final GlobalKey _schemaReviewKey = GlobalKey();
  final ScrollController _scrollController = ScrollController();
  final _promptController = TextEditingController();
  final _nameController = TextEditingController();
  final _descController = TextEditingController();
  final List<ChatMessage> _messages = [];
  bool _loading = false;
  Map<String, dynamic>? _schema;
  String? _selectedCategory;
  int _refinementCount = 0;
  int _demoStep = 0;
  Timer? _typewriterTimer;

  @override
  void initState() {
    super.initState();
    if (widget.isDemoMode) {
      _promptController.text = '';
      _demoStep = 0;
    }
  }

  void _animatePresetPrompt(String promptText) {
    _typewriterTimer?.cancel();
    _promptController.text = '';
    int charIndex = 0;
    _typewriterTimer = Timer.periodic(const Duration(milliseconds: 18), (timer) {
      if (!mounted) {
        timer.cancel();
        return;
      }
      if (charIndex < promptText.length) {
        charIndex++;
        setState(() {
          _promptController.text = promptText.substring(0, charIndex);
        });
      } else {
        timer.cancel();
        setState(() {
          _demoStep = 1;
        });
      }
    });
  }

  void _showDemoCompleteDialog() {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Row(
          children: [
            Icon(Icons.check_circle, color: Colors.green),
            SizedBox(width: 8),
            Text('Tour Complete!'),
          ],
        ),
        content: const Text(
          'You just experienced the full AI Tracker Builder flow! You can now start creating your own custom habit and activity trackers.',
        ),
        actions: [
          ElevatedButton(
            onPressed: () {
              Navigator.pop(ctx);
              Navigator.pop(context);
            },
            child: const Text('Back to Home'),
          ),
        ],
      ),
    );
  }

  void _executeDemoGeneration() {
    setState(() {
      _loading = false;
      _schema = {
        'tracker_name': 'Daily Energy & Habit Tracker (Demo)',
        'description': 'Track daily energy levels, workout routines, and notes',
        'data_points': [
          {
            'id': 'energy_level',
            'label': 'Energy Level',
            'type': 'slider',
            'min_value': 1.0,
            'max_value': 10.0,
            'step': 1.0,
          },
          {
            'id': 'workout_done',
            'label': 'Completed Workout',
            'type': 'boolean',
            'unit': 'Yes/No',
          },
          {
            'id': 'mood_score',
            'label': 'Mood Score',
            'type': 'slider',
            'min_value': 1.0,
            'max_value': 5.0,
            'step': 1.0,
          },
          {
            'id': 'notes',
            'label': 'Daily Notes',
            'type': 'text',
          },
        ]
      };
      _nameController.text = 'Daily Energy & Habit Tracker (Demo)';
      _descController.text = 'Track daily energy levels, workout routines, and notes';
      _messages.add(ChatMessage(role: 'user', content: _promptController.text.isNotEmpty ? _promptController.text : 'Track daily energy levels, workout habits, and notes'));
      _messages.add(ChatMessage(role: 'assistant', content: jsonEncode(_schema)));
      _demoStep = 2;
    });

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scrollController.hasClients) {
        _scrollController.animateTo(
          380.0,
          duration: const Duration(milliseconds: 400),
          curve: Curves.easeOutCubic,
        );
      }
    });
  }

  @override
  void dispose() {
    _typewriterTimer?.cancel();
    _scrollController.dispose();
    _promptController.dispose();
    _nameController.dispose();
    _descController.dispose();
    super.dispose();
  }

  void _handleSendPrompt() {
    final appState = Provider.of<AppState>(context, listen: false);
    final prompt = _promptController.text.trim();
    if (prompt.isEmpty) return;

    if (widget.isDemoMode) {
      _executeDemoGeneration();
      return;
    }

    if (appState.isPro) {
      _executePromptGeneration(prompt);
      return;
    }

    // NOTE: trackers are unlimited on every tier, so there is no tracker-count
    // gate here. The old showTrackerLimitModal() branch was removed.

    // Check if this is a refinement (schema already generated once)
    if (_schema != null) {
      _refinementCount++;
      if (_refinementCount == 1) {
        // The first refinement is free/ad-free
        _executePromptGeneration(prompt);
        return;
      }
    }

    _showAdwallAndExecute(prompt: prompt);
  }

  void _showAdwallAndExecute({required String prompt}) async {
    final appState = Provider.of<AppState>(context, listen: false);

    setState(() {
      _loading = true;
      _messages.add(ChatMessage(role: 'user', content: prompt));
      _promptController.clear();
      _schema = null;
      _nameController.clear();
      _descController.clear();
    });

    // Gate FIRST, then generate. Previously generation started concurrently with
    // ad playback, so the AI ran whether or not the ad was ever watched - the
    // rewarded video was decorative and tracker generation was effectively free.
    final bool adSuccess = await AdService.instance.showRewardedAd(
      onRewardEarned: () {
        developer.log('User watched ad to generate tracker schema', name: 'Monetization');
      },
      onFailed: () {},
    );

    if (!adSuccess) {
      if (!mounted) return;
      final bool passAvailable = await AiQuotaService.instance.tryConsumeAdFreePass();
      if (!mounted) return;
      if (!passAvailable) {
        setState(() => _loading = false);
        FlexiUI.showSnackBar(
          context,
          message: 'No ads available right now. Please try again in a few minutes.',
          backgroundColor: Colors.red,
        );
        return;
      }
      FlexiUI.showSnackBar(
        context,
        message: 'No ad available right now — continuing for free this time.',
        backgroundColor: Colors.orange,
      );
    }

    final Future<Map<String, dynamic>> genFuture = () async {
      await TelemetryService().logEvent('ai_generation_started', payload: {'is_pro': appState.isPro});
      final res = await AIService.generateTrackerSchema(_messages, appState.isPro);
      await TelemetryService().logEvent('ai_generation_completed');
      return res;
    }();

    try {
      final schemaData = await genFuture;
      if (!mounted) return;
      setState(() {
        _schema = schemaData;
        _nameController.text = (_schema!['tracker_name'] ?? _schema!['title'] ?? '').toString();
        _descController.text = (_schema!['description'] ?? '').toString();
        _messages.add(
          ChatMessage(role: 'assistant', content: jsonEncode(schemaData)),
        );
        if (appState.categories.isNotEmpty && _selectedCategory == null) {
          _selectedCategory = appState.categories.first.id;
        }
      });
    } catch (error) {
      if (!mounted) return;
      FlexiUI.showErrorSnackBar(context, message: ErrorMapper.map(error));
      setState(() {
        _promptController.text = prompt;
        if (_messages.isNotEmpty) _messages.removeLast();
      });
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _executePromptGeneration(String prompt) async {
    final appState = Provider.of<AppState>(context, listen: false);

    setState(() {
      _loading = true;
      _messages.add(ChatMessage(role: 'user', content: prompt));
      _promptController.clear();
      _schema = null;
      _nameController.clear();
      _descController.clear();
    });

    try {
      await TelemetryService().logEvent('ai_generation_started', payload: {'is_pro': appState.isPro});
      final schemaData = await AIService.generateTrackerSchema(
        _messages,
        appState.isPro,
      );
      await TelemetryService().logEvent('ai_generation_completed');

      setState(() {
        _schema = schemaData;
        _nameController.text = (_schema!['tracker_name'] ?? _schema!['title'] ?? '').toString();
        _descController.text = (_schema!['description'] ?? '').toString();
        _messages.add(
          ChatMessage(role: 'assistant', content: jsonEncode(schemaData)),
        );
        if (appState.categories.isNotEmpty && _selectedCategory == null) {
          _selectedCategory = appState.categories.first.id;
        }
      });
    } catch (error) {
      if (!mounted) return;
      FlexiUI.showErrorSnackBar(context, message: ErrorMapper.map(error));
      setState(() {
        // Revert the prompt so they don't lose their typing
        _promptController.text = prompt;
        _messages.removeLast();
      });
    } finally {
      setState(() {
        _loading = false;
      });
    }
  }

  Future<void> _handleSave() async {
    if (_schema == null) return;
    _executeSave();
  }

  Future<void> _executeSave() async {
    final appState = Provider.of<AppState>(context, listen: false);
    setState(() => _loading = true);

    try {
      // 1. Safely extract the data. If the AI forgot a field, use a safe default!
      final String safeTitle = _nameController.text.trim().isNotEmpty
          ? _nameController.text.trim()
          : (_schema!['tracker_name'] ?? _schema!['title'] ?? 'New Tracker').toString();

      // AI often forgets descriptions. Default it to an empty string to prevent the Null crash.
      final String safeDescription = _descController.text.trim();

      // Robustly handle schema list (look for 'data_points' or 'schema')
      final dynamic rawData = _schema!['data_points'] ?? _schema!['schema'] ?? [];
      final List<dynamic> dataPoints = rawData is List ? rawData : [];

      final List<TrackerField> fields = dataPoints.map((dp) {
        return TrackerField.fromMap(dp is Map ? Map<String, dynamic>.from(dp) : {});
      }).toList();

      if (fields.isEmpty) {
        throw Exception('AI failed to generate any tracking metrics.');
      }

      if (!widget.isDemoMode) {
        await appState.addTracker(
          name: safeTitle,
          description: safeDescription,
          fields: fields,
          categoryId: _selectedCategory,
        );
        await TelemetryService().logEvent('track_created', payload: {
          'category': _selectedCategory ?? 'none',
          'fields_count': fields.length,
        });
        await appState.fetchData();
      }

      if (mounted) {
        Navigator.pop(context, true);
      }
    } catch (e) {
      if (!mounted) return;
      FlexiUI.showErrorSnackBar(context, message: ErrorMapper.map(e));
    } finally {
      setState(() => _loading = false);
    }
  }

  void _showExamplesBottomSheet() {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final colors = Theme.of(context).extension<AppThemeColors>()!;

    final examples = [
      {
        'category': 'Physical Health & Fitness',
        'icon': Icons.fitness_center,
        'prompt': "Track my workouts. Log the exercise name, weight in kg, sets, reps, and a difficulty rating from 1 to 5.",
      },
      {
        'category': 'Mental Well-being',
        'icon': Icons.psychology,
        'prompt': "Track my daily mood and sleep. Log sleep duration in hours, mood rating (Great, Good, Okay, Bad), and whether I meditated.",
      },
      {
        'category': 'Daily Habits',
        'icon': Icons.water_drop,
        'prompt': "I want to track my daily water intake. Record the amount in milliliters, beverage type (Water, Coffee, Tea), and daily target met (Yes/No).",
      },
      {
        'category': 'Personal Finance',
        'icon': Icons.attach_money,
        'prompt': "Create an expense tracker. Record the amount, category (Food, Bills, Transport, Fun), and payment method.",
      },
      {
        'category': 'Learning & Development',
        'icon': Icons.menu_book,
        'prompt': "Track my study sessions. Log the subject name, study duration in minutes, key topics covered, and productivity rating (1-10).",
      },
    ];

    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (context) {
        return Container(
          decoration: BoxDecoration(
            color: isDark ? colors.surfaceContainerLowest : Colors.white,
            borderRadius: const BorderRadius.only(
              topLeft: Radius.circular(24),
              topRight: Radius.circular(24),
            ),
          ),
          padding: const EdgeInsets.only(top: 8, left: 16, right: 16, bottom: 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: Colors.grey.withValues(alpha: 0.3),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              const SizedBox(height: 16),
              const Text(
                'Prompt Examples',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 4),
              const Text(
                'Select any example below to pre-fill the input box.',
                style: TextStyle(fontSize: 12, color: Colors.grey),
              ),
              const SizedBox(height: 16),
              ...examples.map((item) {
                return Card(
                  elevation: 0,
                  color: isDark ? Colors.grey[900] : Colors.grey[50],
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                    side: BorderSide(
                      color: isDark ? Colors.grey[800]! : Colors.grey[200]!,
                    ),
                  ),
                  margin: const EdgeInsets.only(bottom: 12),
                  child: ListTile(
                    contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                    leading: CircleAvatar(
                      backgroundColor: colors.primary.withValues(alpha: 0.1),
                      child: Icon(item['icon'] as IconData, color: colors.primary),
                    ),
                    title: Text(
                      item['category'] as String,
                      style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
                    ),
                    subtitle: Padding(
                      padding: const EdgeInsets.only(top: 4.0),
                      child: Text(
                        item['prompt'] as String,
                        style: TextStyle(
                          fontSize: 12,
                          color: isDark ? Colors.grey[400] : Colors.grey[700],
                          height: 1.3,
                        ),
                      ),
                    ),
                    onTap: () {
                      _promptController.text = item['prompt'] as String;
                      setState(() {});
                      Navigator.pop(context);
                    },
                  ),
                );
              }),
            ],
          ),
        );
      },
    );
  }

  void _showCreateCategoryBottomSheet() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) => const CreateCategoryBottomSheet(),
    ).then((newCategory) {
      if (newCategory != null && newCategory is Category) {
        setState(() {
          _selectedCategory = newCategory.id;
        });
      }
    });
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

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).extension<AppThemeColors>()!;
    final appState = Provider.of<AppState>(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          onPressed: () => Navigator.pop(context),
        ),
        title: const Text('New Tracker', style: TextStyle(fontSize: 18)),
        actions: [
          TextButton(
            onPressed: () {
              showDialog(
                context: context,
                builder: (ctx) => AlertDialog(
                  title: const Text('How to create a tracker'),
                  content: const Text(
                    'Describe what you want to track in natural language. For example:\n\n'
                    '- "I want to track my daily water intake in liters."\n'
                    '- "Track my mood (Great, Good, Okay, Bad) and sleep hours."\n\n'
                    'Our AI agent will automatically generate the corresponding database schema and forms for you!',
                  ),
                  actions: [
                    TextButton(
                      onPressed: () => Navigator.pop(ctx),
                      child: const Text('Got it'),
                    ),
                  ],
                ),
              );
            },
            child: Text(
              'Help',
              style: TextStyle(
                color: colors.primary,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
        ],
      ),
      body: Stack(
        children: [
          ListView(
            controller: _scrollController,
            padding: const EdgeInsets.only(
              left: 16,
              right: 16,
              top: 16,
              bottom: 150,
            ),
            children: [
              if (Supabase.instance.client.auth.currentUser?.isAnonymous ?? true)
                Padding(
                  padding: const EdgeInsets.only(bottom: 16.0),
                  child: Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: Colors.blue.withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: Colors.blue.withValues(alpha: 0.3)),
                    ),
                    child: Row(
                      children: [
                        const Icon(Icons.cloud_off_outlined, color: Colors.blue),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text(
                                'Offline-Only Mode',
                                style: TextStyle(
                                  fontWeight: FontWeight.bold,
                                  fontSize: 13,
                                  color: Colors.blue,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                'To store and have your data and trackers stored securely on the cloud, you will need to sign in to an account.',
                                style: TextStyle(
                                  fontSize: 11,
                                  color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.7),
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 8),
                        TextButton(
                          onPressed: () {
                            Navigator.push(
                              context,
                              MaterialPageRoute(builder: (_) => const LoginScreen()),
                            );
                          },
                          child: const Text('Sign In', style: TextStyle(fontWeight: FontWeight.bold)),
                        ),
                      ],
                    ),
                  ),
                ),
              const Text(
                'What do you want to track?',
                style: TextStyle(
                  fontSize: 28,
                  fontWeight: FontWeight.bold,
                  height: 1.2,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                'Describe your ideal tracker and our AI will build the database for you.',
                style: TextStyle(
                  color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.6),
                ),
              ),
              const SizedBox(height: 24),

              GestureDetector(
                onTap: () {
                  Navigator.pushReplacement(
                    context,
                    MaterialPageRoute(
                      builder: (_) => const AgentCopilotScreen(),
                    ),
                  );
                },
                child: Container(
                  margin: const EdgeInsets.only(bottom: 20),
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      colors: [
                        colors.primary.withValues(alpha: 0.12),
                        colors.secondary.withValues(alpha: 0.08),
                      ],
                    ),
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(
                      color: colors.primary.withValues(alpha: 0.3),
                    ),
                  ),
                  child: Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(6),
                        decoration: BoxDecoration(
                          color: colors.primary,
                          shape: BoxShape.circle,
                        ),
                        child: const Icon(Icons.auto_awesome, color: Colors.white, size: 16),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              'Try Felix',
                              style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
                            ),
                            Text(
                              'Auto-builds fields, reminder alarms & milestone goals in 1-Tap',
                              style: TextStyle(
                                fontSize: 11,
                                color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.7),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const Icon(Icons.chevron_right, size: 20),
                    ],
                  ),
                ),
              ),

              // Demo category picker for interactive tour
              if (widget.isDemoMode && _schema == null)
                Container(
                  key: _demoCategoryPickerKey,
                  margin: const EdgeInsets.only(bottom: 16),
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: colors.primary.withValues(alpha: 0.08),
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: colors.primary.withValues(alpha: 0.3)),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Icon(Icons.lightbulb_outline_rounded, color: colors.primary, size: 18),
                          const SizedBox(width: 8),
                          Text(
                            'Demo Categories (Tour Helper)',
                            style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: colors.primary),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Text(
                        'Select a category below to see how prompts format database schemas:',
                        style: TextStyle(fontSize: 12, color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.7)),
                      ),
                      const SizedBox(height: 10),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          ActionChip(
                            label: const Text('Fitness & Gym', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
                            backgroundColor: colors.surfaceContainerLow,
                            onPressed: () {
                              _animatePresetPrompt('Track daily workouts with exercise name, sets, reps, weight in kg, and energy level');
                            },
                          ),
                          ActionChip(
                            label: const Text('Daily Habits', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
                            backgroundColor: colors.surfaceContainerLow,
                            onPressed: () {
                              _animatePresetPrompt('Track water intake in liters, meditation minutes, and mood score (1-10)');
                            },
                          ),
                          ActionChip(
                            label: const Text('Budget & Expenses', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
                            backgroundColor: colors.surfaceContainerLow,
                            onPressed: () {
                              _animatePresetPrompt('Track daily expenses with item description, category, amount spent in USD, and payment method');
                            },
                          ),
                        ],
                      ),
                    ],
                  ),
                ),

              // Input Area
              Container(
                key: _promptInputKey,
                decoration: BoxDecoration(
                  color: isDark ? colors.surfaceContainerLowest : Colors.white,
                  borderRadius: BorderRadius.circular(16),
                  border: isDark ? Border.all(color: Colors.grey[800]!) : null,
                  boxShadow: isDark ? [] : colors.ambientShadow,
                ),
                child: Column(
                  children: [
                    TextField(
                      controller: _promptController,
                      maxLines: 5,
                      onChanged: (text) => setState(() {}),
                      decoration: InputDecoration(
                        hintText:
                            "E.g., 'I want to track my heavy lifting sessions. I need to record the exercise name, weight in kg, sets, reps, and how tired I felt afterwards.'",
                        hintStyle: TextStyle(
                          color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.4),
                        ),
                        border: InputBorder.none,
                        contentPadding: const EdgeInsets.all(16),
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16.0,
                        vertical: 12.0,
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          TextButton.icon(
                            onPressed: _showExamplesBottomSheet,
                            icon: const Icon(
                              Icons.auto_awesome,
                              size: 18,
                              color: Colors.grey,
                            ),
                            label: const Text(
                              'Examples',
                              style: TextStyle(color: Colors.grey),
                            ),
                          ),
                          InkWell(
                            key: _sendButtonKey,
                            onTap: (_promptController.text.trim().isEmpty || _loading)
                                ? null
                                : () {
                                    if (widget.isDemoMode) {
                                      _executeDemoGeneration();
                                      setState(() => _demoStep = 2);
                                    } else {
                                      _handleSendPrompt();
                                    }
                                  },
                            child: CircleAvatar(
                              backgroundColor:
                                  (_promptController.text.trim().isEmpty ||
                                      _loading)
                                  ? (isDark
                                        ? Colors.grey[800]
                                        : Colors.grey[200])
                                  : colors.primary,
                              child: _loading
                                  ? const SizedBox(
                                      width: 20,
                                      height: 20,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2,
                                      ),
                                    )
                                  : Icon(
                                      Icons.send,
                                      color:
                                          (_promptController.text
                                                  .trim()
                                                  .isEmpty ||
                                              _loading)
                                          ? Colors.grey
                                          : Colors.white,
                                    ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),

              const SizedBox(height: 24),

              // Refine Rights Indicator
              if (!appState.isPro && _schema != null)
                Padding(
                  padding: const EdgeInsets.only(bottom: 12.0),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                    decoration: BoxDecoration(
                      color: _refinementCount == 0 
                          ? colors.primary.withValues(alpha: 0.1) 
                          : Colors.orange.withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(
                        color: _refinementCount == 0 
                            ? colors.primary.withValues(alpha: 0.3) 
                            : Colors.orange.withValues(alpha: 0.3),
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          _refinementCount == 0 ? Icons.auto_awesome_outlined : Icons.ads_click,
                          size: 14,
                          color: _refinementCount == 0 ? colors.primary : Colors.orange,
                        ),
                        const SizedBox(width: 6),
                        Text(
                          _refinementCount == 0 
                              ? '1 free refinement remaining' 
                              : 'Refinements require an ad watch',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.bold,
                            color: _refinementCount == 0 ? colors.primary : Colors.orange,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),

              // AI Interpretation
              if (_schema != null) ...[
                Row(
                  children: [
                    Icon(
                      Icons.psychology,
                      color: colors.primary,
                      size: 20,
                    ),
                    const SizedBox(width: 8),
                    Text(
                      'AI INTERPRETATION',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.bold,
                        letterSpacing: 1.2,
                        color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.6),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Container(
                  key: _schemaReviewKey,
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
                          Text(
                            'GENERAL INFO',
                            style: TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.bold,
                              letterSpacing: 1.2,
                              color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.6),
                            ),
                          ),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 4,
                            ),
                            decoration: BoxDecoration(
                              color: Colors.green.withValues(alpha: 0.1),
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(
                                color: Colors.green.withValues(alpha: 0.3),
                              ),
                            ),
                            child: const Text(
                              'Ready to build',
                              style: TextStyle(
                                color: Colors.green,
                                fontSize: 10,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      TextField(
                        controller: _nameController,
                        decoration: InputDecoration(
                          labelText: 'Tracker Name',
                          hintText: 'Enter tracker name',
                          filled: true,
                          fillColor: isDark
                              ? colors.surfaceContainerLowest
                              : Colors.grey[50],
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12),
                            borderSide: BorderSide.none,
                          ),
                          contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                        ),
                      ),
                      const SizedBox(height: 12),
                      TextField(
                        controller: _descController,
                        maxLines: 2,
                        decoration: InputDecoration(
                          labelText: 'Description',
                          hintText: 'Enter description (optional)',
                          filled: true,
                          fillColor: isDark
                              ? colors.surfaceContainerLowest
                              : Colors.grey[50],
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12),
                            borderSide: BorderSide.none,
                          ),
                          contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                        ),
                      ),
                      const SizedBox(height: 16),
                      Text(
                        'CATEGORY',
                        style: TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.bold,
                          letterSpacing: 1.2,
                          color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.6),
                        ),
                      ),
                      const SizedBox(height: 8),
                      SizedBox(
                        height: 48,
                        child: ListView(
                          scrollDirection: Axis.horizontal,
                          children: [
                            ChoiceChip(
                              label: const Text('Uncategorized'),
                              selected: _selectedCategory == null,
                              onSelected: (selected) {
                                if (selected) {
                                  setState(() => _selectedCategory = null);
                                }
                              },
                              avatar: const Icon(Icons.category, size: 16),
                              selectedColor: colors.primary,
                              labelStyle: TextStyle(
                                color: _selectedCategory == null ? Colors.white : null,
                              ),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(20),
                              ),
                            ),
                            const SizedBox(width: 8),
                            ...appState.categories.map((c) {
                              final catColor = _parseColor(c.color);
                              final catIcon = _getCategoryIcon(c.icon);
                              final isSelected = _selectedCategory == c.id;
                              return Padding(
                                padding: const EdgeInsets.only(right: 8.0),
                                child: ChoiceChip(
                                  label: Text(c.name),
                                  selected: isSelected,
                                  onSelected: (selected) {
                                    if (selected) {
                                      setState(() => _selectedCategory = c.id);
                                    }
                                  },
                                  avatar: Icon(
                                    catIcon, 
                                    size: 16, 
                                    color: isSelected ? Colors.white : catColor
                                  ),
                                  selectedColor: catColor,
                                  labelStyle: TextStyle(
                                    color: isSelected ? Colors.white : null,
                                  ),
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(20),
                                  ),
                                ),
                              );
                            }),
                            ActionChip(
                              avatar: const Icon(Icons.add, size: 16),
                              label: const Text('Custom'),
                              onPressed: _showCreateCategoryBottomSheet,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(20),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 16),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            'DATA FIELDS',
                            style: TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.bold,
                              letterSpacing: 1.2,
                              color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.6),
                            ),
                          ),
                          TextButton.icon(
                            onPressed: () async {
                              if (_schema == null) return;
                              // Sync text field edits back to _schema map before going to manual editor
                              _schema!['tracker_name'] = _nameController.text;
                              _schema!['description'] = _descController.text;

                              final updatedSchemaStr = await Navigator.push(
                                context,
                                MaterialPageRoute(
                                  builder: (context) => SchemaEditorScreen(
                                    initialSchema: jsonEncode(_schema),
                                  ),
                                ),
                              );
                              if (updatedSchemaStr != null &&
                                  updatedSchemaStr is String) {
                                setState(() {
                                  _schema = jsonDecode(updatedSchemaStr);
                                  _nameController.text = (_schema!['tracker_name'] ?? _schema!['title'] ?? '').toString();
                                  _descController.text = (_schema!['description'] ?? '').toString();
                                });
                              }
                            },
                            icon: const Icon(Icons.edit, size: 14),
                            label: const Text(
                              'Manual Edit',
                              style: TextStyle(fontSize: 12),
                            ),
                            // Removed artificial shrink constraints to prevent font-scaling overflows
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      ...((_schema!['data_points'] ?? _schema!['schema'] ?? []) as List).map((dp) {
                        final String fieldLabel = (dp['label'] ?? dp['task'] ?? dp['metric'] ?? dp['name'] ?? 'Unnamed Field').toString();
                        final String fieldType = (dp['type'] ?? dp['data_type'] ?? 'text').toString();
                        final String fieldUnit = dp['unit'] != null ? "(${dp['unit']})" : "";
                        return Container(
                          margin: const EdgeInsets.only(bottom: 8),
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: isDark ? Colors.grey[800] : Colors.grey[50],
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(
                              color: isDark
                                  ? Colors.grey[700]!
                                  : Colors.grey[200]!,
                            ),
                          ),
                          child: Row(
                            children: [
                              Container(
                                width: 40,
                                height: 40,
                                decoration: BoxDecoration(
                                  color: Colors.blue.withValues(alpha: 0.1),
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: const Icon(
                                  Icons.data_object,
                                  color: Colors.blue,
                                ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      fieldLabel,
                                      style: const TextStyle(
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                    Text(
                                      '$fieldType $fieldUnit',
                                      style: TextStyle(
                                        fontSize: 12,
                                        color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.6),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              Icon(
                                Icons.check_circle,
                                color: isDark
                                    ? Colors.grey[600]
                                    : Colors.grey[300],
                              ),
                            ],
                          ),
                        );
                      }),
                    ],
                  ),
                ),
              ],
            ],
          ),

          if (_schema != null)
            Positioned(
              bottom: 0,
              left: 0,
              right: 0,
              child: Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: isDark
                      ? colors.background
                      : colors.background,
                  border: Border(
                    top: BorderSide(
                      color: isDark ? Colors.grey[800]! : Colors.grey[200]!,
                    ),
                  ),
                ),
                child: Row(
                  children: [
                    Expanded(
                      flex: 1,
                      child: OutlinedButton.icon(
                        icon: const Icon(Icons.edit),
                        label: const Text('Edit Prompt'),
                        onPressed: () => setState(
                          () =>
                              _promptController.text = 'Refine this tracker: ',
                        ),
                        style: OutlinedButton.styleFrom(
                          padding: const EdgeInsets.symmetric(vertical: 16),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      flex: 2,
                      child: ElevatedButton.icon(
                        icon: _loading
                            ? const SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(
                                  color: Colors.white,
                                  strokeWidth: 2,
                                ),
                              )
                            : const Icon(Icons.build),
                        key: _buildTrackerKey,
                        label: const Text('Build Tracker'),
                        onPressed: _loading
                            ? null
                            : () {
                                if (widget.isDemoMode) {
                                  _showDemoCompleteDialog();
                                } else {
                                  _handleSave();
                                }
                              },
                        style: ElevatedButton.styleFrom(
                          backgroundColor: colors.primary,
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(vertical: 16),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          if (widget.isDemoMode)
            _buildDemoOverlay(colors, isDark),
        ],
      ),
    );
  }

  Widget _buildDemoOverlay(AppThemeColors colors, bool isDark) {
    if (_demoStep == 0) {
      return SpotlightChalkOverlay(
        targetKey: _demoCategoryPickerKey,
        spotlightRadius: 20.0,
        spotlightPadding: 6.0,
        stepBadge: 'Step 1/4',
        chalkColor: colors.primary,
        bannerColor: isDark ? const Color(0xFF1E1E2C) : Colors.white,
        bannerTextColor: colors.onSurface,
        bannerPosition: SpotlightBannerPosition.bottom,
        overlayColor: isDark ? const Color(0x99000000) : Colors.black.withValues(alpha: 0.32),
        title: 'Select a Demo Category',
        description: 'Pick any category from the helper box above to see how FlexiTrack formats natural prompts and auto-generates custom database schemas!',
        onClose: () => Navigator.pop(context),
      );
    } else if (_demoStep == 1) {
      return SpotlightChalkOverlay(
        targetKey: _sendButtonKey,
        spotlightRadius: 24.0,
        spotlightPadding: 6.0,
        stepBadge: 'Step 2/4',
        chalkColor: Colors.amber,
        bannerColor: isDark ? const Color(0xFF1E1E2C) : Colors.white,
        bannerTextColor: colors.onSurface,
        bannerPosition: SpotlightBannerPosition.top,
        overlayColor: isDark ? const Color(0x99000000) : Colors.black.withValues(alpha: 0.32),
        title: 'Generate Custom Database Schema',
        description: 'The natural prompt is auto-filled! Tap the send button (➤) to build your database schema.',
        onClose: () => Navigator.pop(context),
      );
    } else if (_demoStep == 2) {
      return SpotlightChalkOverlay(
        targetKey: _schemaReviewKey,
        spotlightRadius: 20.0,
        spotlightPadding: 8.0,
        stepBadge: 'Step 3/4',
        chalkColor: Colors.purpleAccent,
        bannerColor: isDark ? const Color(0xFF1E1E2C) : Colors.white,
        bannerTextColor: colors.onSurface,
        bannerPosition: SpotlightBannerPosition.bottom,
        overlayColor: isDark ? const Color(0x99000000) : Colors.black.withValues(alpha: 0.32),
        title: 'Review & Customize Before Saving',
        description: 'Explore the generated schema: tap "Manual Edit" to tweak data fields, select category groups, or tap "Edit Prompt" to refine with AI!',
        actionWidget: ElevatedButton.icon(
          onPressed: () => setState(() => _demoStep = 3),
          icon: const Icon(Icons.arrow_forward_rounded, size: 16),
          label: const Text('Proceed to Build Tracker ➔', style: TextStyle(fontWeight: FontWeight.bold)),
          style: ElevatedButton.styleFrom(
            backgroundColor: colors.primary,
            foregroundColor: Colors.white,
            minimumSize: const Size.fromHeight(38),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
          ),
        ),
        onClose: () => Navigator.pop(context),
      );
    } else {
      return SpotlightChalkOverlay(
        targetKey: _buildTrackerKey,
        spotlightRadius: 16.0,
        spotlightPadding: 8.0,
        stepBadge: 'Final Step',
        chalkColor: Colors.teal,
        bannerColor: isDark ? const Color(0xFF1E1E2C) : Colors.white,
        bannerTextColor: colors.onSurface,
        bannerPosition: SpotlightBannerPosition.top,
        overlayColor: isDark ? const Color(0x99000000) : Colors.black.withValues(alpha: 0.32),
        title: 'Build Tracker & Complete Tour',
        description: 'Tap the "Build Tracker" button at the bottom to finalize your custom tracker!',
        onClose: () => Navigator.pop(context),
      );
    }
  }
}


