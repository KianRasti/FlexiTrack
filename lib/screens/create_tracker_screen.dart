import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../providers/app_state.dart';
import '../services/ai_service.dart';
import '../utils/theme.dart';
import 'settings_screen.dart';
import 'schema_editor_screen.dart';
import '../widgets/limit_reached_modal.dart';

class CreateTrackerScreen extends StatefulWidget {
  const CreateTrackerScreen({Key? key}) : super(key: key);

  @override
  State<CreateTrackerScreen> createState() => _CreateTrackerScreenState();
}

class _CreateTrackerScreenState extends State<CreateTrackerScreen> {
  final _promptController = TextEditingController();
  List<ChatMessage> _messages = [];
  bool _loading = false;
  Map<String, dynamic>? _schema;
  String? _selectedCategory;

  @override
  void dispose() {
    _promptController.dispose();
    super.dispose();
  }

  Future<void> _handleGenerate() async {
    final appState = Provider.of<AppState>(context, listen: false);
    if (appState.trackers.length >=
        AppState.maxTrackers + appState.bonusTrackers) {
      showTrackerLimitModal(context);
      return;
    }

    final prompt = _promptController.text.trim();
    if (prompt.isEmpty) return;

    final apiKey = appState.getActiveApiKey();

    if (apiKey.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Please enter your ${appState.defaultProvider} API key in Settings first.',
          ),
          action: SnackBarAction(
            label: 'Settings',
            onPressed: () {
              Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const SettingsScreen()),
              );
            },
          ),
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }

    setState(() {
      _loading = true;
      _messages.add(ChatMessage(role: 'user', content: prompt));
      _promptController.clear();
      _schema = null;
    });

    try {
      final schemaData = await AIService.generateTrackerSchema(
        _messages,
        appState.defaultProvider,
        appState.defaultModel,
        apiKey,
      );

      setState(() {
        _schema = schemaData;
        _messages.add(
          ChatMessage(role: 'assistant', content: schemaData.toString()),
        );
        if (appState.categories.isNotEmpty && _selectedCategory == null) {
          _selectedCategory = appState.categories.first.id;
        }
      });
    } catch (error) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Failed to generate: $error')));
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
    if (appState.trackers.length >=
        AppState.maxTrackers + appState.bonusTrackers) {
      showTrackerLimitModal(context);
      return;
    }

    setState(() => _loading = true);

    try {
      await appState.addTracker(
        name: _schema!['tracker_name'],
        description: _schema!['description'] ?? '',
        schema: jsonEncode(_schema),
        categoryId: _selectedCategory,
      );
      await appState.fetchData();
      if (mounted) {
        Navigator.pop(context);
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('Tracker created!')));
      }
    } catch (e) {
      if (e.toString().contains('MAX_TRACKERS_REACHED')) {
        showTrackerLimitModal(context);
      } else {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Error saving tracker: $e')));
      }
    } finally {
      setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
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
            child: const Text(
              'Help',
              style: TextStyle(
                color: AppTheme.primary,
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
                  color: isDark ? Colors.grey[400] : Colors.grey[600],
                ),
              ),
              const SizedBox(height: 24),

              // Input Area
              Container(
                decoration: BoxDecoration(
                  color: isDark ? AppTheme.surfaceDark : Colors.white,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(
                    color: isDark ? Colors.grey[800]! : Colors.grey[300]!,
                  ),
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
                          color: isDark ? Colors.grey[600] : Colors.grey[400],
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
                            onPressed: () {},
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
                                : _handleGenerate,
                            child: CircleAvatar(
                              backgroundColor:
                                  (_promptController.text.trim().isEmpty ||
                                      _loading)
                                  ? (isDark
                                        ? Colors.grey[800]
                                        : Colors.grey[200])
                                  : AppTheme.primary,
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

              // AI Interpretation
              if (_schema != null) ...[
                Row(
                  children: [
                    const Icon(
                      Icons.psychology,
                      color: AppTheme.primary,
                      size: 20,
                    ),
                    const SizedBox(width: 8),
                    Text(
                      'AI INTERPRETATION',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.bold,
                        letterSpacing: 1.2,
                        color: isDark ? Colors.grey[400] : Colors.grey[600],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: isDark ? AppTheme.surfaceDark : Colors.white,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(
                      color: isDark ? Colors.grey[800]! : Colors.grey[200]!,
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  _schema!['tracker_name'] ?? 'Tracker',
                                  style: const TextStyle(
                                    fontSize: 18,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                                Text(
                                  'Based on your description',
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: isDark
                                        ? Colors.grey[400]
                                        : Colors.grey[600],
                                  ),
                                ),
                              ],
                            ),
                          ),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 4,
                            ),
                            decoration: BoxDecoration(
                              color: Colors.green.withOpacity(0.1),
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(
                                color: Colors.green.withOpacity(0.3),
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
                      const SizedBox(height: 16),
                      Text(
                        'CATEGORY',
                        style: TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.bold,
                          letterSpacing: 1.2,
                          color: isDark ? Colors.grey[400] : Colors.grey[600],
                        ),
                      ),
                      const SizedBox(height: 8),
                      DropdownButtonFormField<String>(
                        value: _selectedCategory,
                        decoration: InputDecoration(
                          filled: true,
                          fillColor: isDark
                              ? Colors.grey[800]
                              : Colors.grey[50],
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(8),
                            borderSide: BorderSide.none,
                          ),
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 10,
                          ),
                        ),
                        items: [
                          const DropdownMenuItem(
                            value: null,
                            child: Text('Uncategorized'),
                          ),
                          ...appState.categories.map(
                            (c) => DropdownMenuItem(
                              value: c.id,
                              child: Text('${c.emoji} ${c.name}'),
                            ),
                          ),
                        ],
                        onChanged: (val) =>
                            setState(() => _selectedCategory = val),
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
                              color: isDark
                                  ? Colors.grey[400]
                                  : Colors.grey[600],
                            ),
                          ),
                          TextButton.icon(
                            onPressed: () async {
                              if (_schema == null) return;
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
                      ...(_schema!['data_points'] as List).map((dp) {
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
                                  color: Colors.blue.withOpacity(0.1),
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
                                      dp['label'] ?? 'Field',
                                      style: const TextStyle(
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                    Text(
                                      '${dp["data_type"]} ${dp["unit"] != null ? "(${dp["unit"]})" : ""}',
                                      style: TextStyle(
                                        fontSize: 12,
                                        color: isDark
                                            ? Colors.grey[400]
                                            : Colors.grey[600],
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
                      ? AppTheme.backgroundDark
                      : AppTheme.backgroundLight,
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
                          backgroundColor: AppTheme.primary,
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
