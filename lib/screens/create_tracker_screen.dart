import 'dart:convert';
import 'dart:developer' as developer;
import 'package:flutter/material.dart';
import '../services/purchases_service.dart';
import 'package:provider/provider.dart';
import '../providers/app_state.dart';
import '../services/ai_service.dart';
import '../utils/theme.dart';
import 'schema_editor_screen.dart';
import '../widgets/create_category_bottom_sheet.dart';
import '../widgets/limit_reached_modal.dart';
import '../services/ad_service.dart';
import '../services/monetization_service.dart';
import '../services/telemetry_service.dart';
import '../models/models.dart';
import 'login_screen.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../utils/error_mapper.dart';
import '../widgets/flexi_error_ui.dart';

class CreateTrackerScreen extends StatefulWidget {
  const CreateTrackerScreen({Key? key}) : super(key: key);

  @override
  State<CreateTrackerScreen> createState() => _CreateTrackerScreenState();
}

class _CreateTrackerScreenState extends State<CreateTrackerScreen> {
  final _promptController = TextEditingController();
  final _nameController = TextEditingController();
  final _descController = TextEditingController();
  List<ChatMessage> _messages = [];
  bool _loading = false;
  Map<String, dynamic>? _schema;
  String? _selectedCategory;
  int _refinementCount = 0;

  @override
  void dispose() {
    _promptController.dispose();
    _nameController.dispose();
    _descController.dispose();
    super.dispose();
  }

  void _showExamplesBottomSheet() {
    final colors = Theme.of(context).extension<AppThemeColors>()!;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    
    final examples = [
      {
        'title': '🏋️ Gym Workouts',
        'desc': 'Track exercises, weight, sets, reps, and wellness.',
        'prompt': 'Track my gym workouts. I need to record the muscle group, exercise name, weight lifted, sets, reps, and a notes field for any pain or energy levels.'
      },
      {
        'title': '😴 Sleep & Mood Log',
        'desc': 'Monitor sleep quality, duration, and bedtime routine.',
        'prompt': 'Create a sleep and mood log. Track bedtime, wakeup time, hours of sleep, mood rating from 1 to 10, dream summary, and caffeine intake before bed.'
      },
      {
        'title': '📈 Daily Productivity',
        'desc': 'Log focused hours, project names, and goals.',
        'prompt': 'Track my daily work hours and focus. Record the project name, total hours focused, tasks completed, distraction level (low, medium, high), and a checkbox for whether I hit my daily goal.'
      },
      {
        'title': '💧 Hydration & Nutrition',
        'desc': 'Track water intake, calories, and food logs.',
        'prompt': 'Log my daily food and hydration. I want to input total water in ml, primary meals eaten, calorie estimate, sugary snack count, and how my digestion felt.'
      },
      {
        'title': '📚 Book Reading Habits',
        'desc': 'Keep logs of pages, book title, and reading time.',
        'prompt': 'Track my reading progress. I want to record the book title, pages read today, time spent in minutes, key takeaways, and a rating of how interesting the chapter was.'
      },
    ];

    showModalBottomSheet(
      context: context,
      backgroundColor: isDark ? const Color(0xFF1E1E1E) : Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) {
        return Container(
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text(
                    'Example Tracker Prompts',
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close),
                    onPressed: () => Navigator.pop(ctx),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Flexible(
                child: ListView.separated(
                  shrinkWrap: true,
                  itemCount: examples.length,
                  separatorBuilder: (_, __) => const Divider(),
                  itemBuilder: (context, index) {
                    final item = examples[index];
                    return ListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text(
                        item['title']!,
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          color: colors.primary,
                        ),
                      ),
                      subtitle: Padding(
                        padding: const EdgeInsets.only(top: 4.0),
                        child: Text(item['desc']!),
                      ),
                      trailing: const Icon(Icons.chevron_right),
                      onTap: () {
                        setState(() {
                          _promptController.text = item['prompt']!;
                        });
                        Navigator.pop(ctx);
                      },
                    );
                  },
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  void _handleSendPrompt() {
    final appState = Provider.of<AppState>(context, listen: false);
    final prompt = _promptController.text.trim();
    if (prompt.isEmpty) return;

    if (appState.isPro) {
      _executePromptGeneration(prompt);
      return;
    }

    if (!appState.canCreateTracker) {
      showTrackerLimitModal(context);
      return;
    }

    // Check if this is a refinement (schema already generated once)
    if (_schema != null) {
      _refinementCount++;
      if (_refinementCount == 1) {
        // The first refinement is free/ad-free
        _executePromptGeneration(prompt);
        return;
      }
    }

    _showAdwallAndExecute(
      onAdComplete: () {
        _executePromptGeneration(prompt);
      },
    );
  }

  void _showAdwallAndExecute({required VoidCallback onAdComplete}) async {
    setState(() => _loading = true);
    
    final bool adSuccess = await AdService.instance.showRewardedAd(
      onRewardEarned: () {
        developer.log('User watched ad to generate tracker schema', name: 'Monetization');
      },
      onFailed: () {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('No ads available currently. Please try again later or upgrade.'),
            backgroundColor: Colors.orange,
          ),
        );
      },
    );

    if (adSuccess) {
      onAdComplete();
    } else {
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

    final appState = Provider.of<AppState>(context, listen: false);

    if (!appState.canCreateTracker) {
      if (!mounted) return;
      await showPremiumUpgradeDialog(
        context: context,
        title: 'Limit Reached',
        body: 'You\'ve reached the limit of 7 active trackers on the Free tier.',
        limitText: 'Trackers Limit: ${appState.trackers.length} / ${MonetizationService.maxFreeTrackers} used',
        onUpgradeSuccess: () {
          _executeSave();
        },
      );
    } else {
      _executeSave();
    }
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
              }).toList(),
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

              // Input Area
              Container(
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
                             onTap:
                                 (_promptController.text.trim().isEmpty ||
                                     _loading)
                                 ? null
                                 : _handleSendPrompt,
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
                      }).toList(),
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
                        label: const Text('Build Tracker'),
                        onPressed: _loading ? null : _handleSave,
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
        ],
      ),
    );
  }
}


