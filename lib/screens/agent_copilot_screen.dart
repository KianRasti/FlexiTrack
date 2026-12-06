import 'dart:convert';
import 'dart:developer' as developer;
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_markdown/flutter_markdown.dart';
import 'package:image_picker/image_picker.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';
import '../models/agent_models.dart';
import '../models/models.dart';
import '../providers/app_state.dart';
import '../services/ad_service.dart';
import '../services/agent_service.dart';
import '../services/agent_executor.dart';
import '../services/agent_memory_service.dart';
import '../services/ai_service.dart';
import '../services/analysis_file_service.dart';
import '../utils/error_mapper.dart';
import '../utils/theme.dart';
import '../widgets/create_category_bottom_sheet.dart';
import '../widgets/felix_animations.dart';
import '../widgets/flexi_error_ui.dart';
import 'analysis_screen.dart';
import 'agent_settings_screen.dart';
import '../services/purchases_service.dart';
import '../services/ai_quota_service.dart';
import '../widgets/ai_limit_reached_sheet.dart';
import '../widgets/felix_usage_quota_sheet.dart';
import 'tracker_view_screen.dart';

class AgentCopilotScreen extends StatefulWidget {
  final String? initialPrompt;

  const AgentCopilotScreen({super.key, this.initialPrompt});

  @override
  State<AgentCopilotScreen> createState() => _AgentCopilotScreenState();
}

class _AgentCopilotScreenState extends State<AgentCopilotScreen> {
  static const String _chatStorageKey = 'felix_chat_history_v1';

  final TextEditingController _textController = TextEditingController();
  final ScrollController _scrollController = ScrollController();
  final List<AgentChatMessage> _messages = [];
  bool _isLoading = false;
  String? _lastFailedPrompt;

  // Multimodal Vision Attachments (Pro users)
  XFile? _selectedAttachmentFile;
  String? _selectedAttachmentMimeType;
  OverlayEntry? _proPopupOverlay;

  final List<String> _quickPrompts = [
    '🏋️ Build a 2-Month Diet & Workout Program',
    '📊 Analyze my recent logs, streaks & progress',
    '🏃 10K Run & Fatigue Habit (Track distance, pace, soreness with morning alerts)',
    '🧘 Evening Meditation & Sleep (Timer + mood rating + bedtime reminders)',
    '💧 Daily Hydration & Energy (Water cups + energy slider + midday check-in)',
    '📚 Read 25 Books this Year (Page count + reading minutes + daily streak)',
  ];

  @override
  void initState() {
    super.initState();
    AgentMemoryService.instance.init().then((_) {
      if (mounted) setState(() {});
    });

    _loadPersistedChat().then((restored) {
      if (!mounted) return;
      if (!restored && _messages.isEmpty) {
        final firstName = Provider.of<AppState>(context, listen: false).getFirstName();
        setState(() {
          _messages.add(
            AgentChatMessage(
              id: 'welcome',
              role: 'agent',
              content:
                  "Hey $firstName! 👋 Great to see you. What would you like to track, log, or check in on today?",
              timestamp: DateTime.now(),
            ),
          );
        });
      } else if (restored) {
        _scrollToBottom();
      }
      if (widget.initialPrompt != null && widget.initialPrompt!.isNotEmpty) {
        _handleSendMessage(widget.initialPrompt!);
      }
    });
  }

  Future<bool> _loadPersistedChat() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_chatStorageKey);
      if (raw == null || raw.isEmpty) return false;

      final List<dynamic> decoded = jsonDecode(raw);
      if (decoded.isEmpty) return false;

      final restored = <AgentChatMessage>[];
      for (final item in decoded) {
        if (item is! Map<String, dynamic>) continue;
        AgentActionPlan? plan;
        if (item['rawPlan'] is Map<String, dynamic>) {
          plan = AgentActionPlan.fromMap(Map<String, dynamic>.from(item['rawPlan']));
          plan.isApplied = item['isApplied'] == true;
        }
        restored.add(
          AgentChatMessage(
            id: item['id']?.toString() ?? DateTime.now().millisecondsSinceEpoch.toString(),
            role: item['role']?.toString() ?? 'agent',
            content: item['content']?.toString() ?? '',
            timestamp: DateTime.tryParse(item['timestamp']?.toString() ?? '') ?? DateTime.now(),
            actionPlan: plan,
            analysisData: item['analysisData'] is Map<String, dynamic>
                ? Map<String, dynamic>.from(item['analysisData'])
                : null,
            analysisType: item['analysisType']?.toString(),
            analysisRange: item['analysisRange']?.toString(),
            savedReportFileName: item['savedReportFileName']?.toString(),
          ),
        );
      }
      if (restored.isEmpty || !mounted) return false;
      setState(() {
        _messages
          ..clear()
          ..addAll(restored);
      });
      return true;
    } catch (e) {
      developer.log('Error restoring Felix chat history: $e', name: 'FelixChat');
      return false;
    }
  }

  Future<void> _savePersistedChat() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final nonErrorMsgs = _messages.where((m) => !m.isError).toList();
      final toSave = nonErrorMsgs.length > 20
          ? nonErrorMsgs.sublist(nonErrorMsgs.length - 20)
          : nonErrorMsgs;
      final serialized = toSave.map((m) => {
        'id': m.id,
        'role': m.role,
        'content': m.content,
        'timestamp': m.timestamp.toIso8601String(),
        if (m.actionPlan != null) 'rawPlan': m.actionPlan!.rawJson,
        if (m.actionPlan != null) 'isApplied': m.actionPlan!.isApplied,
        if (m.analysisData != null) 'analysisData': m.analysisData,
        if (m.analysisType != null) 'analysisType': m.analysisType,
        if (m.analysisRange != null) 'analysisRange': m.analysisRange,
        if (m.savedReportFileName != null) 'savedReportFileName': m.savedReportFileName,
      }).toList();
      await prefs.setString(_chatStorageKey, jsonEncode(serialized));
    } catch (e) {
      developer.log('Error persisting Felix chat history: $e', name: 'FelixChat');
    }
  }

  @override
  void dispose() {
    _proPopupOverlay?.remove();
    _proPopupOverlay = null;
    _textController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scrollController.hasClients) {
        _scrollController.animateTo(
          _scrollController.position.maxScrollExtent,
          duration: const Duration(milliseconds: 300),
          curve: Curves.easeOutQuad,
        );
      }
    });
  }

  Future<void> _handleSendMessage([String? overrideText]) async {
    final rawText = (overrideText ?? _textController.text).trim();
    final attachedFile = _selectedAttachmentFile;
    final attachedMime = _selectedAttachmentMimeType ?? 'image/jpeg';

    if (rawText.isEmpty && attachedFile == null) return;
    if (_isLoading) return;

    final appState = Provider.of<AppState>(context, listen: false);

    // 8-Layer AI Quota & Rate Limit Check
    final quotaCheck = await AiQuotaService.instance.checkCanSendMessage(isPro: appState.isPro);
    if (!quotaCheck.isAllowed) {
      if (quotaCheck.status == AiQuotaStatus.rateLimitedBurst) {
        if (mounted) {
          FlexiUI.showSnackBar(
            context,
            message: quotaCheck.message ?? 'Please wait a few seconds before sending another message.',
            icon: Icons.speed_rounded,
            backgroundColor: Colors.orange[800],
          );
        }
        return;
      }

      if (quotaCheck.status == AiQuotaStatus.dailyLimitReached ||
          quotaCheck.status == AiQuotaStatus.monthlyLimitReached) {
        if (!mounted) return;
        AiLimitReachedSheet.show(
          context: context,
          isMonthly: quotaCheck.status == AiQuotaStatus.monthlyLimitReached,
          onAdUnlocked: () {
            _handleSendMessage(rawText);
          },
          onUpgradeSuccess: () {
            _handleSendMessage(rawText);
          },
        );
        return;
      }

      if (quotaCheck.status == AiQuotaStatus.proDailyLimitReached) {
        if (mounted) {
          FlexiUI.showSnackBar(
            context,
            message: quotaCheck.message ?? 'Pro daily limit reached.',
            icon: Icons.info_outline,
            backgroundColor: Colors.blueGrey[800],
          );
        }
        return;
      }
    }

    _textController.clear();
    setState(() {
      _selectedAttachmentFile = null;
      _selectedAttachmentMimeType = null;
    });

    final promptText = rawText.isNotEmpty
        ? rawText
        : 'Please analyze this attached photo and suggest tracking or logs.';

    final userMsg = AgentChatMessage(
      id: DateTime.now().millisecondsSinceEpoch.toString(),
      role: 'user',
      content: promptText,
      timestamp: DateTime.now(),
      attachmentPath: attachedFile?.path,
      attachmentMimeType: attachedMime,
    );

    setState(() {
      _messages.add(userMsg);
      _isLoading = true;
    });
    _scrollToBottom();

    // Prepare conversation history with multimodal attachments only on the latest turn
    final history = <Map<String, dynamic>>[];
    for (final m in _messages.where((m) => !m.isError && m.id != 'welcome')) {
      String msgContent = m.content;

      // Include compact blueprint summary on prior agent messages so follow-up tweaks know what was proposed
      if (!m.isUser && m.actionPlan != null && m.actionPlan!.hasTracker) {
        final blueprintSummary = m.actionPlan!.trackersList.map((t) {
          final fNames = ((t['fields'] as List?) ?? [])
              .whereType<Map>()
              .map((f) => f['label'] ?? f['id'] ?? '')
              .where((s) => s.toString().isNotEmpty)
              .join(', ');
          return '${t['name']} [$fNames]';
        }).join('; ');
        if (blueprintSummary.isNotEmpty) {
          msgContent = '$msgContent\n[Proposed Blueprint: $blueprintSummary]';
        }
      }

      final item = <String, dynamic>{
        'role': m.role == 'user' ? 'user' : 'model',
        'content': msgContent,
      };

      if (m.hasAttachment && m.attachmentPath != null) {
        if (m.id == userMsg.id) {
          try {
            final f = File(m.attachmentPath!);
            if (f.existsSync()) {
              final b = f.readAsBytesSync();
              final ext = m.attachmentPath!.split('.').last.toLowerCase();
              final mime = m.attachmentMimeType ??
                  (ext == 'png'
                      ? 'image/png'
                      : (ext == 'webp' ? 'image/webp' : 'image/jpeg'));
              item['attachments'] = [
                {
                  'mime_type': mime,
                  'data': base64Encode(b),
                }
              ];
              developer.log('Attached ${b.length} bytes ($mime) to message turn', name: 'FelixChat');
            } else {
              developer.log('Attachment file not found at: ${m.attachmentPath}', name: 'FelixChat');
            }
          } catch (err) {
            developer.log('Error reading attachment: $err', name: 'FelixChat');
          }
        } else {
          item['content'] = '$msgContent\n[Attached image already analyzed]';
        }
      }
      history.add(item);
    }

    // Layer 4: Tier-aware history truncation
    final truncatedHistory = AiQuotaService.instance.truncateHistory(
      history,
      maxTurns: appState.isPro ? 10 : 6,
    );

    try {
      final plan = await AgentService.converse(
        conversationHistory: truncatedHistory,
        appState: appState,
      );

      final bool isPlanError = plan.rawJson.containsKey('error');

      // Only record quota usage for successful responses
      if (!isPlanError) {
        await AiQuotaService.instance.recordMessageSent(isPro: appState.isPro);
      } else {
        _lastFailedPrompt = promptText;
      }

      final agentMsg = AgentChatMessage(
        id: (DateTime.now().millisecondsSinceEpoch + 1).toString(),
        role: 'agent',
        content: plan.userMessage,
        timestamp: DateTime.now(),
        actionPlan: plan,
        isError: isPlanError,
      );

      if (mounted) {
        setState(() {
          _messages.add(agentMsg);
          _isLoading = false;
        });
        _scrollToBottom();
        await _savePersistedChat();
      }
    } catch (err) {
      developer.log('Error in Felix chat: $err', name: 'FelixChat');
      _lastFailedPrompt = promptText;
      if (mounted) {
        setState(() {
          _messages.add(AgentChatMessage(
            id: (DateTime.now().millisecondsSinceEpoch + 1).toString(),
            role: 'agent',
            content: 'Sorry, I ran into an issue connecting to the AI brain. Tap Retry below to try again.',
            timestamp: DateTime.now(),
            isError: true,
          ));
          _isLoading = false;
        });
        _scrollToBottom();
      }
    }
  }

  void _retryFailedMessage(AgentChatMessage errorMsg) {
    if (_isLoading) return;
    final idx = _messages.indexWhere((m) => m.id == errorMsg.id);
    String? retryText;
    if (idx > 0 && _messages[idx - 1].isUser) {
      retryText = _messages[idx - 1].content;
      setState(() {
        _messages.removeAt(idx);
        _messages.removeAt(idx - 1);
      });
    } else {
      retryText = _lastFailedPrompt;
      if (idx != -1) {
        setState(() => _messages.removeAt(idx));
      }
    }
    if (retryText != null && retryText.trim().isNotEmpty) {
      _handleSendMessage(retryText);
    }
  }

  void _openAgentSettings({int initialTab = 0}) async {
    HapticFeedback.lightImpact();
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => AgentSettingsScreen(initialTabIndex: initialTab),
      ),
    );
    if (mounted) setState(() {});
  }

  void _confirmAndLaunchPlan(AgentActionPlan plan) {
    final appState = Provider.of<AppState>(context, listen: false);

    if (plan.isApplied) return;

    if (plan.hasAnalysisAction && !plan.hasTracker) {
      _executeAnalysisAction(plan);
      return;
    }

    if ((plan.hasEntryLog || plan.hasDeleteTracker || plan.hasDuplicateTracker || plan.hasEditTracker) && !plan.hasTracker) {
      _executePlan(plan);
      return;
    }

    if (appState.isPro) {
      _executePlan(plan);
      return;
    }

    final colors = Theme.of(context).extension<AppThemeColors>()!;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final trackerCount = plan.trackersList.length;
    final catName = plan.categoryName ?? 'Custom Habits';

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
              'Unlock AI Trackers',
              style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18),
            ),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Watch a short video ad to generate and save $trackerCount AI-architected tracker(s) grouped under "$catName".',
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w600,
                color: isDark ? Colors.grey[300] : Colors.grey[700],
                height: 1.4,
              ),
            ),
            const SizedBox(height: 14),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Colors.amber.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: Colors.amber.withValues(alpha: 0.3)),
              ),
              child: Row(
                children: [
                  const Icon(Icons.stars_rounded, color: Colors.amber, size: 22),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      '1 single ad unlocks ALL $trackerCount trackers in this topic session!',
                      style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Colors.amber),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () {
              Navigator.pop(ctx);
              attemptProAction(context, () => _executePlan(plan));
            },
            child: const Text(
              'Go Pro (No Ads)',
              style: TextStyle(color: Colors.amber, fontWeight: FontWeight.bold),
            ),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text('Cancel', style: TextStyle(color: colors.onSurfaceVariant)),
          ),
          ElevatedButton(
            onPressed: () async {
              Navigator.pop(ctx);
              bool rewarded = false;
              final bool adSuccess = await AdService.instance.showRewardedAd(
                onRewardEarned: () {
                  rewarded = true;
                },
                onFailed: () {},
              );
              if (!mounted) return;

              if (adSuccess || rewarded) {
                _executePlan(plan);
                return;
              }

              final passOk = await AiQuotaService.instance.tryConsumeAdFreePass();
              if (!mounted) return;
              if (passOk) {
                FlexiUI.showSnackBar(
                  context,
                  message: 'No ad available right now — building your system for free this time.',
                  backgroundColor: Colors.orange,
                );
                _executePlan(plan);
              } else {
                FlexiUI.showSnackBar(
                  context,
                  message: 'No video ads available right now. Please try again shortly or upgrade to Pro!',
                  backgroundColor: Colors.redAccent,
                );
              }
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: colors.primary,
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            ),
            child: const Text('Watch Ad to Build', style: TextStyle(fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    );
  }

  void _showCustomizePlanSheet(AgentActionPlan plan) {
    final colors = Theme.of(context).extension<AppThemeColors>()!;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final appState = Provider.of<AppState>(context, listen: false);

    Category? matchedCat;
    if (plan.categoryPayload?['id'] != null) {
      matchedCat = appState.categories.cast<Category?>().firstWhere(
        (c) => c?.id == plan.categoryPayload!['id'],
        orElse: () => null,
      );
    }
    if (matchedCat == null && plan.categoryName != null) {
      matchedCat = appState.categories.cast<Category?>().firstWhere(
        (c) => c?.name.trim().toLowerCase() == plan.categoryName!.trim().toLowerCase(),
        orElse: () => null,
      );
    }

    String? selectedCategoryId = matchedCat?.id;
    bool isCustomCategory = matchedCat == null && (plan.categoryName != null && plan.categoryName!.trim().isNotEmpty);
    String customCategoryName = (plan.categoryName ?? '').trim();
    final catController = TextEditingController(text: customCategoryName.isNotEmpty ? customCategoryName : 'My Habits');

    final List<Map<String, dynamic>> workingTrackers = plan.trackersList.map((t) {
      final tCopy = Map<String, dynamic>.from(t);
      final rawFields = t['fields'] ?? t['data_points'] ?? [];
      if (rawFields is List) {
        tCopy['fields'] = rawFields.map((f) => Map<String, dynamic>.from(f as Map)).toList();
      }
      return tCopy;
    }).toList();

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: isDark ? colors.surfaceContainerLowest : Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (bCtx) {
        return StatefulBuilder(
          builder: (ctx, setSheetState) {
            return Container(
              height: MediaQuery.of(context).size.height * 0.88,
              padding: EdgeInsets.only(
                top: 16,
                left: 20,
                right: 20,
                bottom: MediaQuery.of(context).viewInsets.bottom + 20,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Center(
                    child: Container(
                      width: 40,
                      height: 4,
                      decoration: BoxDecoration(
                        color: Colors.grey.withValues(alpha: 0.3),
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Row(
                        children: [
                          Icon(Icons.tune_rounded, color: colors.primary, size: 22),
                          const SizedBox(width: 8),
                          const Text(
                            'Customize Habit System',
                            style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                          ),
                        ],
                      ),
                      IconButton(
                        icon: const Icon(Icons.close_rounded),
                        onPressed: () => Navigator.pop(bCtx),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Tweak your category, tracker names, and tracked metrics before building.',
                    style: TextStyle(fontSize: 12, color: Colors.grey[600]),
                  ),
                  const Divider(height: 20),

                  Expanded(
                    child: ListView(
                      children: [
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
                                selected: selectedCategoryId == null && !isCustomCategory,
                                onSelected: (selected) {
                                  if (selected) {
                                    setSheetState(() {
                                      selectedCategoryId = null;
                                      isCustomCategory = false;
                                    });
                                  }
                                },
                                avatar: const Icon(Icons.category, size: 16),
                                selectedColor: colors.primary,
                                labelStyle: TextStyle(
                                  color: (selectedCategoryId == null && !isCustomCategory) ? Colors.white : null,
                                ),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(20),
                                ),
                              ),
                              const SizedBox(width: 8),
                              ...appState.categories.map((c) {
                                final catColor = _parseColor(c.color);
                                final catIcon = _getCategoryIcon(c.icon);
                                final isSelected = !isCustomCategory && selectedCategoryId == c.id;
                                return Padding(
                                  padding: const EdgeInsets.only(right: 8.0),
                                  child: ChoiceChip(
                                    label: Text(c.name),
                                    selected: isSelected,
                                    onSelected: (selected) {
                                      if (selected) {
                                        setSheetState(() {
                                          selectedCategoryId = c.id;
                                          isCustomCategory = false;
                                          catController.text = c.name;
                                        });
                                      }
                                    },
                                    avatar: Icon(
                                      catIcon,
                                      size: 16,
                                      color: isSelected ? Colors.white : catColor,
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
                              if (customCategoryName.isNotEmpty) ...[
                                Padding(
                                  padding: const EdgeInsets.only(right: 8.0),
                                  child: ChoiceChip(
                                    label: Text(customCategoryName),
                                    selected: isCustomCategory,
                                    onSelected: (selected) {
                                      if (selected) {
                                        setSheetState(() {
                                          isCustomCategory = true;
                                          selectedCategoryId = null;
                                          catController.text = customCategoryName;
                                        });
                                      }
                                    },
                                    avatar: Icon(
                                      Icons.auto_awesome,
                                      size: 16,
                                      color: isCustomCategory ? Colors.white : colors.primary,
                                    ),
                                    selectedColor: colors.primary,
                                    labelStyle: TextStyle(
                                      color: isCustomCategory ? Colors.white : null,
                                    ),
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(20),
                                    ),
                                  ),
                                ),
                              ],
                              ActionChip(
                                avatar: const Icon(Icons.add, size: 16),
                                label: const Text('Custom'),
                                onPressed: () async {
                                  final newCat = await showModalBottomSheet(
                                    context: context,
                                    isScrollControlled: true,
                                    backgroundColor: Colors.transparent,
                                    builder: (ctx) => const CreateCategoryBottomSheet(),
                                  );
                                  if (newCat != null && newCat is Category) {
                                    setSheetState(() {
                                      selectedCategoryId = newCat.id;
                                      isCustomCategory = false;
                                      catController.text = newCat.name;
                                    });
                                  }
                                },
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(20),
                                ),
                              ),
                            ],
                          ),
                        ),
                        if (isCustomCategory) ...[
                          const SizedBox(height: 12),
                          TextField(
                            controller: catController,
                            decoration: InputDecoration(
                              labelText: 'Custom Category Name',
                              prefixIcon: const Icon(Icons.folder_special_rounded, size: 18),
                              border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                              contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                            ),
                            onChanged: (val) {
                              setSheetState(() {
                                customCategoryName = val.trim();
                              });
                            },
                          ),
                        ],
                        const SizedBox(height: 20),

                        Text(
                          'TRACKERS TO BUILD (${workingTrackers.length})',
                          style: TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.bold,
                            letterSpacing: 1.2,
                            color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.6),
                          ),
                        ),
                        const SizedBox(height: 10),

                        ...List.generate(workingTrackers.length, (tIdx) {
                          final t = workingTrackers[tIdx];
                          final fields = (t['fields'] as List? ?? []);

                          return Container(
                            margin: const EdgeInsets.only(bottom: 16),
                            padding: const EdgeInsets.all(14),
                            decoration: BoxDecoration(
                              color: isDark ? colors.surfaceContainerLow : Colors.grey[100],
                              borderRadius: BorderRadius.circular(16),
                              border: Border.all(
                                color: isDark ? Colors.grey[800]! : Colors.grey[300]!,
                              ),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    CircleAvatar(
                                      radius: 12,
                                      backgroundColor: colors.primary.withValues(alpha: 0.15),
                                      child: Text(
                                        '${tIdx + 1}',
                                        style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: colors.primary),
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    Expanded(
                                      child: TextFormField(
                                        initialValue: t['name']?.toString() ?? '',
                                        decoration: const InputDecoration(
                                          isDense: true,
                                          labelText: 'Tracker Name',
                                          border: UnderlineInputBorder(),
                                        ),
                                        onChanged: (val) {
                                          t['name'] = val;
                                        },
                                      ),
                                    ),
                                    if (workingTrackers.length > 1)
                                      IconButton(
                                        icon: const Icon(Icons.delete_outline, size: 18, color: Colors.redAccent),
                                        tooltip: 'Remove tracker',
                                        onPressed: () {
                                          setSheetState(() {
                                            workingTrackers.removeAt(tIdx);
                                          });
                                        },
                                      ),
                                  ],
                                ),
                                const SizedBox(height: 14),
                                Row(
                                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                  children: [
                                    const Text(
                                      'Metrics & Fields',
                                      style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Colors.grey),
                                    ),
                                    TextButton.icon(
                                      onPressed: () {
                                        setSheetState(() {
                                          fields.add({
                                            'id': 'custom_metric_${DateTime.now().millisecondsSinceEpoch}',
                                            'label': 'New Metric',
                                            'type': 'number',
                                            'unit': '',
                                          });
                                        });
                                      },
                                      icon: const Icon(Icons.add, size: 13),
                                      label: const Text('Add Metric', style: TextStyle(fontSize: 11)),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 6),

                                ...List.generate(fields.length, (fIdx) {
                                  final f = fields[fIdx];
                                  return Container(
                                    margin: const EdgeInsets.only(bottom: 10),
                                    padding: const EdgeInsets.all(10),
                                    decoration: BoxDecoration(
                                      color: isDark ? colors.surfaceContainerLowest : Colors.white,
                                      borderRadius: BorderRadius.circular(12),
                                      border: Border.all(
                                        color: isDark ? Colors.white10 : Colors.black12,
                                      ),
                                    ),
                                    child: Column(
                                      children: [
                                        // Row 1: Field label and remove button
                                        Row(
                                          children: [
                                            Expanded(
                                              child: TextFormField(
                                                initialValue: f['label']?.toString() ?? '',
                                                style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                                                decoration: const InputDecoration(
                                                  isDense: true,
                                                  labelText: 'Field Label',
                                                  hintText: 'e.g. Distance, Duration',
                                                  border: OutlineInputBorder(),
                                                  contentPadding: EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                                                ),
                                                onChanged: (val) {
                                                  f['label'] = val;
                                                },
                                              ),
                                            ),
                                            const SizedBox(width: 4),
                                            IconButton(
                                              icon: const Icon(Icons.close_rounded, size: 18, color: Colors.grey),
                                              tooltip: 'Remove field',
                                              padding: const EdgeInsets.all(4),
                                              constraints: const BoxConstraints(),
                                              onPressed: () {
                                                setSheetState(() {
                                                  fields.removeAt(fIdx);
                                                });
                                              },
                                            ),
                                          ],
                                        ),
                                        const SizedBox(height: 8),
                                        // Row 2: Type dropdown and Unit field
                                        Row(
                                          children: [
                                            Expanded(
                                              flex: 3,
                                              child: DropdownButtonFormField<String>(
                                                initialValue: f['type']?.toString() ?? 'number',
                                                isExpanded: true,
                                                decoration: const InputDecoration(
                                                  isDense: true,
                                                  labelText: 'Type',
                                                  contentPadding: EdgeInsets.symmetric(horizontal: 8, vertical: 8),
                                                  border: OutlineInputBorder(),
                                                ),
                                                items: const [
                                                  DropdownMenuItem(value: 'number', child: Text('Number', style: TextStyle(fontSize: 12))),
                                                  DropdownMenuItem(value: 'slider', child: Text('Slider (1-10)', style: TextStyle(fontSize: 12))),
                                                  DropdownMenuItem(value: 'duration', child: Text('Timer', style: TextStyle(fontSize: 12))),
                                                  DropdownMenuItem(value: 'boolean', child: Text('Yes/No', style: TextStyle(fontSize: 12))),
                                                  DropdownMenuItem(value: 'text', child: Text('Text', style: TextStyle(fontSize: 12))),
                                                ],
                                                onChanged: (newType) {
                                                  if (newType != null) {
                                                    setSheetState(() {
                                                      f['type'] = newType;
                                                      if (newType == 'slider') {
                                                        f['min_value'] = 1;
                                                        f['max_value'] = 10;
                                                        f['step'] = 1;
                                                      }
                                                    });
                                                  }
                                                },
                                              ),
                                            ),
                                            const SizedBox(width: 8),
                                            Expanded(
                                              flex: 2,
                                              child: TextFormField(
                                                initialValue: f['unit']?.toString() ?? '',
                                                style: const TextStyle(fontSize: 12),
                                                decoration: const InputDecoration(
                                                  isDense: true,
                                                  labelText: 'Unit',
                                                  hintText: 'km, min',
                                                  border: OutlineInputBorder(),
                                                  contentPadding: EdgeInsets.symmetric(horizontal: 8, vertical: 8),
                                                ),
                                                onChanged: (val) {
                                                  f['unit'] = val;
                                                },
                                              ),
                                            ),
                                          ],
                                        ),
                                      ],
                                    ),
                                  );
                                }),
                              ],
                            ),
                          );
                        }),

                        const SizedBox(height: 4),
                        OutlinedButton.icon(
                          onPressed: () {
                            setSheetState(() {
                              workingTrackers.add({
                                'id': 'tracker_${DateTime.now().millisecondsSinceEpoch}',
                                'name': 'New Habit Tracker',
                                'category_name': isCustomCategory
                                    ? catController.text.trim()
                                    : (appState.categories.cast<Category?>().firstWhere((c) => c?.id == selectedCategoryId, orElse: () => null)?.name ?? ''),
                                'fields': [
                                  {'id': 'f1', 'label': 'Count', 'type': 'number', 'unit': ''},
                                ],
                              });
                            });
                          },
                          icon: const Icon(Icons.add_rounded, size: 16),
                          label: const Text('Add Tracker to Group', style: TextStyle(fontSize: 12)),
                          style: OutlinedButton.styleFrom(
                            padding: const EdgeInsets.symmetric(vertical: 12),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                          ),
                        ),
                        const SizedBox(height: 16),
                      ],
                    ),
                  ),

                  SizedBox(
                    width: double.infinity,
                    height: 50,
                    child: ElevatedButton.icon(
                      onPressed: () {
                        if (!isCustomCategory && selectedCategoryId == null) {
                          plan.setCategory(name: null, id: null);
                        } else if (!isCustomCategory && selectedCategoryId != null) {
                          final chosen = appState.categories.firstWhere((c) => c.id == selectedCategoryId);
                          plan.setCategory(name: chosen.name, id: chosen.id, icon: chosen.icon, color: chosen.color);
                        } else {
                          final cName = catController.text.trim();
                          plan.setCategory(
                            name: cName.isNotEmpty ? cName : 'My Habits',
                            icon: plan.categoryPayload?['icon']?.toString() ?? 'category',
                            color: plan.categoryPayload?['color']?.toString() ?? '#7C4DFF',
                          );
                        }

                        // Re-sync trackers
                        plan.trackersList.clear();
                        for (int i = 0; i < workingTrackers.length; i++) {
                          workingTrackers[i]['category_name'] = plan.categoryName;
                          plan.trackersList.add(workingTrackers[i]);
                        }

                        Navigator.pop(bCtx);
                        setState(() {});
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                            content: Text('✓ Customizations saved! Tap Launch to build your trackers.'),
                            backgroundColor: Colors.green,
                          ),
                        );
                      },
                      icon: const Icon(Icons.check_rounded, color: Colors.white),
                      label: const Text('Save Customizations', style: TextStyle(fontWeight: FontWeight.bold)),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: colors.primary,
                        foregroundColor: Colors.white,
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                      ),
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

  Future<void> _executePlan(AgentActionPlan plan) async {
    final appState = Provider.of<AppState>(context, listen: false);
    HapticFeedback.mediumImpact();
    final colors = Theme.of(context).extension<AppThemeColors>()!;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => FelixBuildingDialog(
        colors: colors,
        isDark: isDark,
        title: 'Launching Habit System...',
        message: 'Felix is setting up trackers, categories & alarms',
      ),
    );

    final result = await AgentExecutor.executePlan(
      plan: plan,
      appState: appState,
    );

    if (!mounted) return;
    Navigator.pop(context); // Dismiss loading dialog

    if (result.success) {
      setState(() {
        plan.isApplied = true;
      });
      await _savePersistedChat();
      if (!mounted) return;
      HapticFeedback.heavyImpact();

      if (plan.hasDeleteTracker && !plan.hasTracker && !plan.hasEntryLog) {
        final target = (plan.deleteTrackerPayload!['tracker_name'] ?? plan.deleteTrackerPayload!['name'] ?? 'Tracker').toString();
        FlexiUI.showSnackBar(
          context,
          message: '✓ Successfully deleted tracker "$target"',
          backgroundColor: Colors.redAccent,
        );
        return;
      }

      if (plan.hasDuplicateTracker && !plan.hasTracker && !plan.hasEntryLog) {
        final target = (plan.duplicateTrackerPayload!['tracker_name'] ?? plan.duplicateTrackerPayload!['name'] ?? 'Tracker').toString();
        FlexiUI.showSnackBar(
          context,
          message: '✓ Successfully duplicated tracker "$target"!',
          backgroundColor: Colors.purpleAccent,
        );
        return;
      }

      if (plan.hasEditTracker && !plan.hasTracker && !plan.hasEntryLog) {
        final target = (plan.editTrackerPayload!['tracker_name'] ?? plan.editTrackerPayload!['name'] ?? 'Tracker').toString();
        FlexiUI.showSnackBar(
          context,
          message: '✓ Successfully updated tracker "$target"!',
          backgroundColor: Colors.blueAccent,
        );
        return;
      }

      final isEntryOnly = plan.hasEntryLog && !plan.hasTracker;
      if (isEntryOnly) {
        final loggedNames = result.loggedTrackers.map((t) => t.name).join(', ');
        final msg = result.loggedTrackers.length > 1
            ? '✓ Recorded entries for ${result.loggedTrackers.length} trackers ($loggedNames)!'
            : '✓ Recorded entry for "${result.loggedTracker?.name ?? 'Habit'}"!';

        final primaryTracker = result.loggedTracker;
        FlexiUI.showSnackBar(
          context,
          message: msg,
          backgroundColor: Colors.green,
          duration: const Duration(seconds: 4),
          action: primaryTracker != null
              ? SnackBarAction(
                  label: 'View',
                  textColor: Colors.white,
                  onPressed: () {
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => TrackerViewScreen(tracker: primaryTracker),
                      ),
                    );
                  },
                )
              : null,
        );

        // Synchronize and celebrate Gamified Quest Advancement
        if (result.questMessage != null) {
          final isBlossom = appState.activeTheme == 'blossom';
          FlexiUI.showSnackBar(
            context,
            message: result.questMessage!,
            icon: isBlossom ? Icons.local_florist_rounded : Icons.rocket_launch_rounded,
            backgroundColor: colors.primary,
            duration: const Duration(milliseconds: 3500),
          );
        }

        // Celebrate any newly unlocked achievements
        if (result.unlockedAchievements.isNotEmpty && mounted) {
          _showAchievementUnlockedDialog(context, result.unlockedAchievements, colors, isDark);
        }
      } else {
        final count = result.createdTrackers.length;
        final categoryText = result.category != null ? ' in "${result.category!.name}"' : '';
        final msg = '✓ Successfully launched $count tracker(s)$categoryText!';

        FlexiUI.showSnackBar(
          context,
          message: msg,
          backgroundColor: Colors.green,
          duration: const Duration(seconds: 4),
          action: SnackBarAction(
            label: 'View',
            textColor: Colors.white,
            onPressed: () {
              Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => TrackerViewScreen(tracker: result.createdTracker!),
                ),
              );
            },
          ),
        );
      }
    } else {
      FlexiUI.showErrorSnackBar(
        context,
        message: 'Failed to launch: ${result.errorMessage ?? 'Unknown error'}',
      );
    }
  }

  Duration _getDurationForRange(String range) {
    switch (range.toLowerCase()) {
      case "7d":
        return const Duration(days: 7);
      case "14d":
        return const Duration(days: 14);
      case "30d":
        return const Duration(days: 30);
      case "3m":
        return const Duration(days: 90);
      default:
        return const Duration(days: 30);
    }
  }

  Future<void> _executeAnalysisAction(AgentActionPlan plan) async {
    if (plan.isApplied) return;
    final appState = Provider.of<AppState>(context, listen: false);
    final colors = Theme.of(context).extension<AppThemeColors>()!;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    final isDaily = plan.analysisActionPayload?['type']?.toString().toLowerCase() == 'daily';
    final range = plan.analysisActionPayload?['time_range']?.toString().toLowerCase() ?? '30d';

    // 1. Minimum data adequacy check
    final minRequired = isDaily ? 1 : 4;
    if (appState.recentEntries.length < minRequired) {
      showDialog(
        context: context,
        builder: (ctx) => AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          backgroundColor: colors.surfaceContainerLowest,
          title: const Row(
            children: [
              Icon(Icons.info_outline, color: Colors.orange),
              SizedBox(width: 8),
              Text('More Data Needed', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
            ],
          ),
          content: Text(
            isDaily
                ? 'Please log at least 1 habit entry today across your trackers before generating your daily report!\n\nAsk me to log an entry, then tap Generate again.'
                : 'To generate a comprehensive period analysis, you need to log at least 4 entries across all trackers first.\n\nTell me what you did today to log a few entries, then try again!',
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

    // 2. Ad gating for non-pro users
    if (!appState.isPro) {
      final proceed = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
          backgroundColor: colors.surfaceContainerLowest,
          title: Row(
            children: [
              const Icon(Icons.video_library_rounded, color: Colors.amber),
              const SizedBox(width: 10),
              Text(
                isDaily ? 'Unlock Daily Report' : 'Watch Ad to Analyze',
                style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 18),
              ),
            ],
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                isDaily
                    ? 'Watch a short video ad to unlock today\'s verified AI Daily Performance Report.'
                    : 'Watch a short video ad to unlock your $range verified AI Correlation & Habit Analysis.',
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
                        'AI Analyses & Daily Reports are 100% Unlimited with video ads!',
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
              onPressed: () {
                Navigator.pop(ctx, false);
                attemptProAction(context, () => _executeAnalysisAction(plan));
              },
              child: const Text(
                'Go Pro (No Ads)',
                style: TextStyle(color: Colors.amber, fontWeight: FontWeight.bold),
              ),
            ),
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: Text('Cancel', style: TextStyle(color: colors.onSurfaceVariant)),
            ),
            ElevatedButton(
              onPressed: () => Navigator.pop(ctx, true),
              style: ElevatedButton.styleFrom(
                backgroundColor: colors.primary,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              ),
              child: const Text('Watch Ad to Run', style: TextStyle(fontWeight: FontWeight.bold)),
            ),
          ],
        ),
      );

      if (proceed != true || !mounted) return;

      bool rewarded = false;
      final bool adSuccess = await AdService.instance.showRewardedAd(
        onRewardEarned: () {
          rewarded = true;
        },
        onFailed: () {},
      );
      if (!mounted) return;
      if (!adSuccess && !rewarded) {
        final passOk = await AiQuotaService.instance.tryConsumeAdFreePass();
        if (!mounted) return;
        if (!passOk) {
          FlexiUI.showSnackBar(
            context,
            message: 'No video ads available right now. Please try again shortly or upgrade to Pro!',
            backgroundColor: Colors.redAccent,
          );
          return;
        }
        FlexiUI.showSnackBar(
          context,
          message: 'No ad available right now — running analysis for free this time.',
          backgroundColor: Colors.orange,
        );
      }
    }

    if (!mounted) return;

    // 3. Show Loading Dialog
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => FelixBuildingDialog(
        colors: colors,
        isDark: isDark,
        title: isDaily ? 'Evaluating Daily Performance...' : 'Analyzing $range Correlations...',
        message: 'Felix is synthesizing logs, momentum & trends',
      ),
    );

    try {
      final now = DateTime.now();

      if (isDaily) {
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

        await appState.saveAnalysisResult(res, type: 'daily');
        final savedFile = await AnalysisFileService.saveDailyReportToFile(res, now);
        await AgentMemoryService.instance.recordDailyReportMemory(res, now);

        if (!mounted) return;
        Navigator.pop(context); // Dismiss loading

        final savedDailyName = savedFile.path.split('/').last.split('\\').last;
        setState(() {
          plan.isApplied = true;
          _messages.add(
            AgentChatMessage(
              id: DateTime.now().millisecondsSinceEpoch.toString(),
              role: 'agent',
              content: "📊 **Daily Performance Report Generated!**\n\n"
                  "• **Daily Score:** ${res['daily_score'] ?? 0}/100 (${res['score_label'] ?? 'Evaluated'})\n"
                  "• **Summary:** ${res['summary'] ?? ''}\n\n"
                  "• **Coach Insight:** ${res['coach_insight'] ?? ''}\n\n"
                  "💾 Saved to device files (`$savedDailyName`) and indexed in my memory. You can review full history in the Analytics tab!",
              timestamp: DateTime.now(),
              analysisData: res,
              analysisType: 'daily',
              savedReportFileName: savedDailyName,
            ),
          );
        });
        await _savePersistedChat();
        if (!mounted) return;

        _scrollToBottom();
        HapticFeedback.heavyImpact();

        FlexiUI.showSnackBar(
          context,
          message: '✓ Daily Report compiled, saved on device & synced with Felix!',
          backgroundColor: Colors.green,
          action: SnackBarAction(
            label: 'View Analysis',
            textColor: Colors.white,
            onPressed: () {
              Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const AnalysisScreen()),
              );
            },
          ),
        );
      } else {
        // Period analysis
        final cutoffDate = now.subtract(_getDurationForRange(range));
        final Map<String, List<Entry>> trackerEntries = {};

        for (var t in appState.trackers) {
          final entries = await appState.getEntries(t.id);
          final filtered = entries.where((e) => e.createdAt.isAfter(cutoffDate)).toList();
          if (filtered.isNotEmpty) {
            trackerEntries[t.id] = filtered;
          }
        }

        final activeTrackerData = [];
        final maxPerTracker = appState.isPro ? 60 : 30;
        for (var t in appState.trackers) {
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

        final res = await AIService.generateAnalysis(
          activeTrackerData,
          range,
          appState.isPro,
        );

        await appState.saveAnalysisResult(res, type: 'period', timeRange: range);
        final savedFile = await AnalysisFileService.savePeriodAnalysisToFile(res, range, now);
        await AgentMemoryService.instance.recordPeriodAnalysisMemory(res, range, now);

        if (!mounted) return;
        Navigator.pop(context); // Dismiss loading

        final trends = (res['trends'] as List?) ?? [];
        final correlations = (res['correlations'] as List?) ?? [];
        final topTrend = trends.isNotEmpty ? "• **Top Trend:** ${trends.first['metric']} (${trends.first['percentage']}): ${trends.first['description']}\n" : "";
        final topCorr = correlations.isNotEmpty ? "• **Key Correlation:** ${correlations.first['variable1']} ↔ ${correlations.first['variable2']} (${correlations.first['strength']}): ${correlations.first['description']}\n" : "";
        final savedPeriodName = savedFile.path.split('/').last.split('\\').last;

        setState(() {
          plan.isApplied = true;
          _messages.add(
            AgentChatMessage(
              id: DateTime.now().millisecondsSinceEpoch.toString(),
              role: 'agent',
              content: "📈 **${range.toUpperCase()} Behavioral Analysis Generated!**\n\n"
                  "• **Key Finding:** ${res['summary'] ?? ''}\n\n"
                  "$topTrend$topCorr\n"
                  "💾 Report saved to device (`$savedPeriodName`) and indexed in my memory. Check the Analytics tab for deeper breakdowns!",
              timestamp: DateTime.now(),
              analysisData: res,
              analysisType: 'period',
              analysisRange: range,
              savedReportFileName: savedPeriodName,
            ),
          );
        });
        await _savePersistedChat();
        if (!mounted) return;

        _scrollToBottom();
        HapticFeedback.heavyImpact();

        FlexiUI.showSnackBar(
          context,
          message: '✓ ${range.toUpperCase()} Analysis saved to device & synced with Felix!',
          backgroundColor: Colors.green,
          action: SnackBarAction(
            label: 'View Analysis',
            textColor: Colors.white,
            onPressed: () {
              Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const AnalysisScreen()),
              );
            },
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        Navigator.pop(context); // Dismiss loading
        FlexiUI.showErrorSnackBar(context, message: ErrorMapper.map(e));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).extension<AppThemeColors>()!;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Scaffold(
      appBar: AppBar(
        title: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(6),
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: [colors.primary, colors.secondary],
                ),
                shape: BoxShape.circle,
              ),
              child: const Icon(Icons.auto_awesome, color: Colors.white, size: 18),
            ),
            const SizedBox(width: 10),
            const Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    'Felix',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                  ),
                  Text(
                    'Autonomous Habit Architect',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 11, color: Colors.grey),
                  ),
                ],
              ),
            ),
          ],
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.pie_chart_outline_rounded),
            tooltip: 'Felix Usage & Quotas',
            onPressed: () => FelixUsageQuotaSheet.show(context),
          ),
          IconButton(
            icon: const Icon(Icons.info_outline_rounded),
            tooltip: 'Meet Felix & Capabilities',
            onPressed: () => _showFelixCapabilitiesModal(context),
          ),
          IconButton(
            icon: const Icon(Icons.tune_rounded),
            tooltip: 'Felix Settings & Permissions',
            onPressed: () => _openAgentSettings(initialTab: 0),
          ),
          IconButton(
            icon: const Icon(Icons.refresh_rounded),
            tooltip: 'Clear Chat',
            onPressed: () {
              final firstName = Provider.of<AppState>(context, listen: false).getFirstName();
              SharedPreferences.getInstance().then((p) => p.remove(_chatStorageKey));
              setState(() {
                _messages.clear();
                _messages.add(
                  AgentChatMessage(
                    id: 'welcome',
                    role: 'agent',
                    content: "Hey $firstName! 👋 What would you like to track, log, or check in on today?",
                    timestamp: DateTime.now(),
                  ),
                );
              });
            },
          ),
        ],
      ),
      body: Column(
        children: [
          // Message List
          Expanded(
            child: ListView.builder(
              controller: _scrollController,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              itemCount: _messages.length,
              itemBuilder: (context, index) {
                final msg = _messages[index];
                return _buildMessageItem(msg, colors, isDark);
              },
            ),
          ),

          // Typing Indicator
          if (_isLoading) _buildTypingIndicator(colors, isDark),

          // Quick Inspiration Chips (Only show if few messages)
          if (_messages.length <= 2 && !_isLoading)
            Container(
              height: 44,
              margin: const EdgeInsets.only(bottom: 6),
              child: ListView.builder(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 16),
                itemCount: _quickPrompts.length,
                itemBuilder: (context, idx) {
                  final prompt = _quickPrompts[idx];
                  return Container(
                    margin: const EdgeInsets.only(right: 8),
                    child: ActionChip(
                      label: Text(
                        prompt,
                        style: const TextStyle(fontSize: 12),
                      ),
                      backgroundColor: isDark ? colors.surfaceContainerLow : Colors.grey[200],
                      onPressed: () => _handleSendMessage(prompt),
                    ),
                  );
                },
              ),
            ),

          // Input Bar
          _buildInputBar(colors, isDark),
        ],
      ),
    );
  }

  Widget _buildTypingIndicator(AppThemeColors colors, bool isDark) {
    return FelixThinkingIndicator(
      colors: colors,
      isDark: isDark,
      statusText: 'Felix is formulating response...',
    );
  }

  Widget _buildMessageItem(AgentChatMessage msg, AppThemeColors colors, bool isDark) {
    final isUser = msg.isUser;
    final plan = msg.actionPlan;
    final reportData = FelixReportData.fromMessage(msg);

    return FelixMessageEntrance(
      child: Padding(
        padding: const EdgeInsets.only(bottom: 16),
        child: Column(
          crossAxisAlignment: isUser ? CrossAxisAlignment.end : CrossAxisAlignment.start,
          children: [
            // Remembered Facts notification if newly extracted
            if (!isUser && plan != null && plan.hasNewMemory) ...[
              _buildRememberedFacts(plan),
            ],

            // Attachment preview for user messages
            if (isUser && msg.hasAttachment && msg.attachmentPath != null) ...[
              _buildUserAttachment(msg, colors),
            ],

            // Agent Persona Header (Only for Agent messages)
            if (!isUser) ...[
              _buildAgentHeader(msg, colors, isDark),
              const SizedBox(height: 6),
            ],

            // Chat Bubble or Rich Report Card
            if (!isUser && reportData != null)
              _buildAnalysisReportCard(reportData, colors, isDark)
            else if (!isUser)
              _buildAgentBubble(msg, colors, isDark)
            else
              _buildUserBubble(msg, colors, isDark),

            // Suggested Replies (Interactive Tap-to-Send Chips)
            if (!isUser && plan != null && plan.hasSuggestedReplies && !_isLoading) ...[
              const SizedBox(height: 8),
              _buildSuggestedReplies(plan, colors, isDark),
            ],

            // Action Plan Card if attached and has actual actions
            if (msg.hasActionPlan && msg.actionPlan!.hasAnyAction) ...[
              const SizedBox(height: 10),
              _buildActionPlanCard(msg.actionPlan!, colors, isDark),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildRememberedFacts(AgentActionPlan plan) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6, left: 4),
      child: Wrap(
        spacing: 6,
        runSpacing: 4,
        children: plan.extractedMemory!.entries.map((entry) {
          return Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            decoration: BoxDecoration(
              color: Colors.deepPurple.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: Colors.deepPurple.withValues(alpha: 0.3)),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.psychology_rounded, size: 13, color: Colors.deepPurpleAccent),
                const SizedBox(width: 4),
                Text(
                  'Remembered: ${entry.key.replaceAll('_', ' ')} = ${entry.value}',
                  style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: Colors.deepPurpleAccent),
                ),
              ],
            ),
          );
        }).toList(),
      ),
    );
  }

  Widget _buildUserAttachment(AgentChatMessage msg, AppThemeColors colors) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(14),
        child: Container(
          constraints: const BoxConstraints(maxWidth: 220, maxHeight: 180),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: colors.primary.withValues(alpha: 0.35),
              width: 1.5,
            ),
          ),
          child: Image.file(
            File(msg.attachmentPath!),
            fit: BoxFit.cover,
            errorBuilder: (context, error, stackTrace) => Container(
              padding: const EdgeInsets.all(12),
              color: Colors.grey[800],
              child: const Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.broken_image_rounded, color: Colors.white70),
                  SizedBox(width: 6),
                  Text('Image', style: TextStyle(color: Colors.white70, fontSize: 12)),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildAgentHeader(AgentChatMessage msg, AppThemeColors colors, bool isDark) {
    return Padding(
      padding: const EdgeInsets.only(left: 4, right: 4),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          // Felix gradient avatar with ambient pulse
          FelixAmbientPulse(
            glowColor: colors.primary,
            maxScale: 1.08,
            child: Container(
              width: 24,
              height: 24,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: LinearGradient(
                  colors: [colors.primary, colors.secondary],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
                boxShadow: [
                  BoxShadow(
                    color: colors.primary.withValues(alpha: 0.35),
                    blurRadius: 6,
                    offset: const Offset(0, 2),
                  ),
                ],
              ),
              child: const Icon(Icons.auto_awesome, color: Colors.white, size: 13),
            ),
          ),
          const SizedBox(width: 8),
          // Felix Name
          Text(
            'Felix',
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w700,
              color: isDark ? Colors.white : Colors.black87,
            ),
          ),
          const SizedBox(width: 6),
          // AI Co-Pilot Tag
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1.5),
            decoration: BoxDecoration(
              color: colors.primary.withValues(alpha: isDark ? 0.2 : 0.1),
              borderRadius: BorderRadius.circular(6),
              border: Border.all(
                color: colors.primary.withValues(alpha: 0.3),
                width: 0.8,
              ),
            ),
            child: Text(
              'CO-PILOT',
              style: TextStyle(
                fontSize: 9,
                fontWeight: FontWeight.w800,
                color: colors.primary,
                letterSpacing: 0.6,
              ),
            ),
          ),
          const SizedBox(width: 8),
          // Timestamp
          Text(
            DateFormat('h:mm a').format(msg.timestamp),
            style: TextStyle(
              fontSize: 10.5,
              color: isDark ? Colors.grey[500] : Colors.grey[500],
            ),
          ),
          const SizedBox(width: 4),
          // Copy message button
          Material(
            color: Colors.transparent,
            child: InkWell(
              borderRadius: BorderRadius.circular(12),
              onTap: () {
                Clipboard.setData(ClipboardData(text: msg.content));
                HapticFeedback.lightImpact();
                FlexiUI.showSnackBar(
                  context,
                  message: 'Copied Felix\'s response to clipboard',
                  duration: const Duration(seconds: 1),
                );
              },
              child: Padding(
                padding: const EdgeInsets.all(4),
                child: Icon(
                  Icons.copy_rounded,
                  size: 13,
                  color: isDark ? Colors.grey[400] : Colors.grey[500],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildAgentBubble(AgentChatMessage msg, AppThemeColors colors, bool isDark) {
    return Container(
      constraints: BoxConstraints(maxWidth: MediaQuery.of(context).size.width * 0.85),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        color: isDark ? colors.surfaceContainerLowest : Colors.white,
        borderRadius: const BorderRadius.only(
          topLeft: Radius.circular(4),
          topRight: Radius.circular(18),
          bottomLeft: Radius.circular(18),
          bottomRight: Radius.circular(18),
        ),
        border: Border.all(
          color: msg.isError
              ? Colors.redAccent.withValues(alpha: 0.45)
              : (isDark
                  ? colors.primary.withValues(alpha: 0.22)
                  : colors.primary.withValues(alpha: 0.15)),
          width: 1.2,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: isDark ? 0.25 : 0.04),
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          _buildMarkdownBody(msg.content, colors, isDark),
          if (msg.isError && !_isLoading) ...[
            const SizedBox(height: 8),
            TextButton.icon(
              onPressed: () => _retryFailedMessage(msg),
              icon: const Icon(Icons.refresh_rounded, size: 16),
              label: const Text(
                'Tap to Retry',
                style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
              ),
              style: TextButton.styleFrom(
                foregroundColor: colors.primary,
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                minimumSize: Size.zero,
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                backgroundColor: colors.primary.withValues(alpha: 0.12),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildUserBubble(AgentChatMessage msg, AppThemeColors colors, bool isDark) {
    return Container(
      constraints: BoxConstraints(maxWidth: MediaQuery.of(context).size.width * 0.85),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        color: colors.primary,
        borderRadius: const BorderRadius.only(
          topLeft: Radius.circular(18),
          topRight: Radius.circular(18),
          bottomLeft: Radius.circular(18),
          bottomRight: Radius.circular(4),
        ),
        boxShadow: [
          BoxShadow(
            color: colors.primary.withValues(alpha: 0.25),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Text(
            msg.content,
            style: const TextStyle(
              fontSize: 14,
              height: 1.45,
              color: Colors.white,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            DateFormat('h:mm a').format(msg.timestamp),
            style: TextStyle(
              fontSize: 10,
              color: Colors.white.withValues(alpha: 0.7),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildMarkdownBody(String content, AppThemeColors colors, bool isDark) {
    return MarkdownBody(
      data: content,
      shrinkWrap: true,
      selectable: false,
      onTapLink: (text, href, title) {
        if (href != null && href.isNotEmpty) {
          launchUrl(Uri.parse(href), mode: LaunchMode.externalApplication);
        }
      },
      styleSheet: MarkdownStyleSheet.fromTheme(Theme.of(context)).copyWith(
        p: TextStyle(
          fontSize: 14,
          height: 1.45,
          color: isDark ? Colors.grey[200] : Colors.black87,
        ),
        strong: TextStyle(
          fontWeight: FontWeight.w700,
          color: isDark ? Colors.white : Colors.black,
        ),
        em: TextStyle(
          fontStyle: FontStyle.italic,
          color: isDark ? Colors.grey[300] : Colors.grey[800],
        ),
        h1: TextStyle(
          fontSize: 17,
          fontWeight: FontWeight.bold,
          color: isDark ? Colors.white : Colors.black,
        ),
        h2: TextStyle(
          fontSize: 15.5,
          fontWeight: FontWeight.bold,
          color: isDark ? Colors.white : Colors.black,
        ),
        h3: TextStyle(
          fontSize: 14.5,
          fontWeight: FontWeight.bold,
          color: isDark ? Colors.white : Colors.black,
        ),
        code: TextStyle(
          fontFamily: 'monospace',
          fontSize: 12.5,
          fontWeight: FontWeight.w600,
          color: colors.primary,
          backgroundColor: isDark
              ? colors.primary.withValues(alpha: 0.15)
              : colors.primary.withValues(alpha: 0.08),
        ),
        codeblockDecoration: BoxDecoration(
          color: isDark ? colors.surfaceContainerLow : Colors.grey[100],
          borderRadius: BorderRadius.circular(8),
          border: Border.all(
            color: colors.primary.withValues(alpha: 0.2),
          ),
        ),
        codeblockPadding: const EdgeInsets.all(10),
        listBullet: TextStyle(
          fontSize: 14,
          fontWeight: FontWeight.bold,
          color: colors.primary,
        ),
        listIndent: 16.0,
        blockquoteDecoration: BoxDecoration(
          border: Border(
            left: BorderSide(color: colors.primary, width: 3),
          ),
        ),
        blockquotePadding: const EdgeInsets.only(left: 10, top: 2, bottom: 2),
      ),
    );
  }

  Widget _buildAnalysisReportCard(FelixReportData report, AppThemeColors colors, bool isDark) {
    final title = report.title;
    final isDaily = report.isDaily;
    final bannerColors = isDaily
        ? [const Color(0xFF6A1B9A), const Color(0xFF8E24AA)]
        : [const Color(0xFF00695C), const Color(0xFF00897B)];

    return Container(
      constraints: BoxConstraints(maxWidth: MediaQuery.of(context).size.width * 0.90),
      decoration: BoxDecoration(
        color: isDark ? colors.surfaceContainerLowest : Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: isDaily
              ? Colors.deepPurpleAccent.withValues(alpha: isDark ? 0.4 : 0.5)
              : Colors.tealAccent.withValues(alpha: isDark ? 0.4 : 0.6),
          width: 1.5,
        ),
        boxShadow: [
          BoxShadow(
            color: (isDaily ? Colors.deepPurple : Colors.teal).withValues(alpha: isDark ? 0.25 : 0.1),
            blurRadius: 18,
            offset: const Offset(0, 5),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // 1. Top Gradient Banner
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: bannerColors,
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              borderRadius: const BorderRadius.only(
                topLeft: Radius.circular(18),
                topRight: Radius.circular(18),
              ),
            ),
            child: Row(
              children: [
                Icon(
                  isDaily ? Icons.auto_awesome : Icons.insights_rounded,
                  color: Colors.white,
                  size: 18,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 12.5,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 0.8,
                    ),
                  ),
                ),
                // Badge
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3.5),
                  decoration: BoxDecoration(
                    color: Colors.black.withValues(alpha: 0.25),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: Colors.white.withValues(alpha: 0.3), width: 0.8),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        isDaily ? Icons.speed_rounded : Icons.verified_rounded,
                        size: 12,
                        color: Colors.white,
                      ),
                      const SizedBox(width: 4),
                      Text(
                        isDaily && report.dailyScore != null
                            ? '${report.dailyScore}/100'
                            : 'VERIFIED',
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 10.5,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),

          Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // 2. Key Synthesis Callout (if available)
                if (report.keyFinding != null && report.keyFinding!.isNotEmpty) ...[
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: Colors.amber.withValues(alpha: isDark ? 0.12 : 0.08),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: Colors.amber.withValues(alpha: isDark ? 0.35 : 0.4),
                      ),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Row(
                          children: [
                            Icon(Icons.lightbulb_rounded, size: 15, color: Colors.amber),
                            SizedBox(width: 6),
                            Text(
                              'KEY SYNTHESIS',
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w800,
                                color: Colors.amber,
                                letterSpacing: 0.8,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        Text(
                          report.keyFinding!,
                          style: TextStyle(
                            fontSize: 13,
                            height: 1.45,
                            fontWeight: FontWeight.w500,
                            color: isDark ? Colors.white : Colors.black87,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 10),
                ],

                // 3. Top Trend Card (if period analysis)
                if (report.topTrendMetric != null && report.topTrendMetric!.isNotEmpty) ...[
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: Colors.green.withValues(alpha: isDark ? 0.1 : 0.06),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: Colors.green.withValues(alpha: isDark ? 0.3 : 0.35),
                      ),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Row(
                          children: [
                            Icon(Icons.trending_up_rounded, size: 15, color: Colors.green),
                            SizedBox(width: 6),
                            Text(
                              'TOP BEHAVIORAL TREND',
                              style: TextStyle(
                                fontSize: 10.5,
                                fontWeight: FontWeight.w800,
                                color: Colors.green,
                                letterSpacing: 0.6,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 4),
                        Text(
                          '${report.topTrendMetric}${report.topTrendPercentage != null && report.topTrendPercentage!.isNotEmpty ? " (${report.topTrendPercentage})" : ""}',
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                            color: isDark ? Colors.white : Colors.black87,
                          ),
                        ),
                        if (report.topTrendDescription != null && report.topTrendDescription!.isNotEmpty) ...[
                          const SizedBox(height: 3),
                          Text(
                            report.topTrendDescription!,
                            style: TextStyle(
                              fontSize: 12,
                              height: 1.35,
                              color: isDark ? Colors.grey[300] : Colors.grey[700],
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(height: 10),
                ],

                // 4. Key Correlation Card (if period analysis)
                if (report.correlationVar1 != null && report.correlationVar1!.isNotEmpty) ...[
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: Colors.cyan.withValues(alpha: isDark ? 0.1 : 0.06),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: Colors.cyan.withValues(alpha: isDark ? 0.3 : 0.35),
                      ),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            const Icon(Icons.hub_rounded, size: 15, color: Colors.cyan),
                            const SizedBox(width: 6),
                            const Expanded(
                              child: Text(
                                'KEY STATISTICAL CORRELATION',
                                style: TextStyle(
                                  fontSize: 10.5,
                                  fontWeight: FontWeight.w800,
                                  color: Colors.cyan,
                                  letterSpacing: 0.6,
                                ),
                              ),
                            ),
                            if (report.correlationStrength != null && report.correlationStrength!.isNotEmpty)
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                decoration: BoxDecoration(
                                  color: Colors.cyan.withValues(alpha: 0.18),
                                  borderRadius: BorderRadius.circular(6),
                                ),
                                child: Text(
                                  report.correlationStrength!,
                                  style: const TextStyle(
                                    fontSize: 10,
                                    fontWeight: FontWeight.w700,
                                    color: Colors.cyan,
                                  ),
                                ),
                              ),
                          ],
                        ),
                        const SizedBox(height: 4),
                        Text(
                          '${report.correlationVar1} ↔ ${report.correlationVar2 ?? ''}',
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                            color: isDark ? Colors.white : Colors.black87,
                          ),
                        ),
                        if (report.correlationDescription != null && report.correlationDescription!.isNotEmpty) ...[
                          const SizedBox(height: 3),
                          Text(
                            report.correlationDescription!,
                            style: TextStyle(
                              fontSize: 12,
                              height: 1.35,
                              color: isDark ? Colors.grey[300] : Colors.grey[700],
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(height: 10),
                ],

                // 5. Coach Insight Card (if daily briefing)
                if (report.coachInsight != null && report.coachInsight!.isNotEmpty) ...[
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: Colors.purple.withValues(alpha: isDark ? 0.1 : 0.06),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: Colors.purple.withValues(alpha: isDark ? 0.3 : 0.35),
                      ),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Row(
                          children: [
                            Icon(Icons.psychology_rounded, size: 15, color: Colors.purpleAccent),
                            SizedBox(width: 6),
                            Text(
                              'FELIX COACHING INSIGHT',
                              style: TextStyle(
                                fontSize: 10.5,
                                fontWeight: FontWeight.w800,
                                color: Colors.purpleAccent,
                                letterSpacing: 0.6,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 4),
                        Text(
                          report.coachInsight!,
                          style: TextStyle(
                            fontSize: 12.5,
                            height: 1.4,
                            color: isDark ? Colors.white : Colors.black87,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 10),
                ],

                // 6. Saved File & Memory Status Pill
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  decoration: BoxDecoration(
                    color: isDark ? colors.surfaceContainerLow : Colors.grey[100],
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: isDark ? Colors.white10 : Colors.black.withValues(alpha: 0.06),
                    ),
                  ),
                  child: Row(
                    children: [
                      Icon(Icons.description_rounded, size: 16, color: colors.primary),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              report.savedFileName ?? 'FlexiTrack_Report.md',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w600,
                                fontFamily: 'monospace',
                                color: isDark ? Colors.grey[300] : Colors.grey[800],
                              ),
                            ),
                            Text(
                              'Saved on device • Indexed in Felix memory',
                              style: TextStyle(
                                fontSize: 10,
                                color: isDark ? Colors.grey[500] : Colors.grey[600],
                              ),
                            ),
                          ],
                        ),
                      ),
                      const Icon(Icons.check_circle_rounded, size: 15, color: Colors.teal),
                    ],
                  ),
                ),
                const SizedBox(height: 12),

                // 7. Interactive CTA Button
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton.icon(
                    onPressed: () {
                      HapticFeedback.lightImpact();
                      Navigator.push(
                        context,
                        MaterialPageRoute(builder: (_) => const AnalysisScreen()),
                      );
                    },
                    icon: const Icon(Icons.analytics_rounded, size: 18),
                    label: const Text(
                      'Open Full Analytics Breakdown',
                      style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
                    ),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: isDaily ? Colors.deepPurple : Colors.teal,
                      foregroundColor: Colors.white,
                      elevation: 0,
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSuggestedReplies(AgentActionPlan plan, AppThemeColors colors, bool isDark) {
    return Wrap(
      spacing: 8,
      runSpacing: 6,
      children: plan.suggestedReplies!.map((reply) {
        return ActionChip(
          avatar: Icon(Icons.touch_app_rounded, size: 14, color: colors.primary),
          label: Text(
            reply,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w500,
              color: isDark ? Colors.white : Colors.black87,
            ),
          ),
          backgroundColor: isDark ? colors.surfaceContainerLow : Colors.grey[200],
          side: BorderSide(color: colors.primary.withValues(alpha: 0.3)),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          onPressed: () => _handleSendMessage(reply),
        );
      }).toList(),
    );
  }

  Widget _buildAnalysisActionCard(AgentActionPlan plan, AppThemeColors colors, bool isDark) {
    final payload = plan.analysisActionPayload ?? {};
    final isDaily = payload['type']?.toString().toLowerCase() == 'daily';
    final range = (payload['time_range']?.toString().toLowerCase() ?? '30d').toUpperCase();
    final title = isDaily ? 'DAILY PERFORMANCE BRIEFING' : '$range HABIT ANALYSIS RUN';
    final desc = isDaily
        ? 'Generate official daily performance review comparing today\'s logs with your goals & streaks.'
        : 'Generate verified $range statistical correlation and behavioral trend analysis from your habit entries.';

    final appState = Provider.of<AppState>(context, listen: false);

    return Container(
      constraints: BoxConstraints(maxWidth: MediaQuery.of(context).size.width * 0.92),
      decoration: BoxDecoration(
        color: isDark ? colors.surfaceContainerLowest : Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: Colors.tealAccent.withValues(alpha: 0.4),
          width: 1.5,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.teal.withValues(alpha: 0.1),
            blurRadius: 16,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            decoration: BoxDecoration(
              color: Colors.teal.withValues(alpha: 0.12),
              borderRadius: const BorderRadius.only(
                topLeft: Radius.circular(18),
                topRight: Radius.circular(18),
              ),
            ),
            child: Row(
              children: [
                const Icon(Icons.analytics_rounded, color: Colors.tealAccent, size: 20),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.bold,
                      color: Colors.tealAccent,
                      letterSpacing: 1.1,
                    ),
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: appState.isPro
                        ? Colors.amber.withValues(alpha: 0.2)
                        : Colors.blueAccent.withValues(alpha: 0.2),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        appState.isPro ? Icons.star_rounded : Icons.video_library_rounded,
                        size: 12,
                        color: appState.isPro ? Colors.amber : Colors.lightBlueAccent,
                      ),
                      const SizedBox(width: 4),
                      Text(
                        appState.isPro ? 'PRO UNLOCKED' : 'WATCH AD',
                        style: TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.bold,
                          color: appState.isPro ? Colors.amber : Colors.lightBlueAccent,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  desc,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w500,
                    color: isDark ? Colors.grey[200] : Colors.grey[800],
                    height: 1.4,
                  ),
                ),
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  decoration: BoxDecoration(
                    color: isDark ? colors.surfaceContainerLow : Colors.grey[100],
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Row(
                    children: [
                      const Icon(Icons.verified_rounded, size: 14, color: Colors.teal),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          'Saves .md & .json on device + synchronizes with Felix memory',
                          style: TextStyle(fontSize: 11, color: isDark ? Colors.grey[400] : Colors.grey[600]),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton.icon(
                    onPressed: plan.isApplied ? null : () => _confirmAndLaunchPlan(plan),
                    icon: Icon(
                      plan.isApplied ? Icons.check_circle_rounded : Icons.bolt_rounded,
                      size: 18,
                    ),
                    label: Text(
                      plan.isApplied
                          ? 'Analysis Completed'
                          : (appState.isPro ? 'Generate Analysis' : 'Watch Ad & Generate'),
                      style: const TextStyle(fontWeight: FontWeight.bold),
                    ),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.teal,
                      foregroundColor: Colors.white,
                      disabledBackgroundColor: isDark ? Colors.grey[800] : Colors.grey[300],
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTrackerMutationCard(AgentActionPlan plan, AppThemeColors colors, bool isDark) {
    String title = 'AGENT ACTION';
    String desc = '';
    IconData icon = Icons.tune_rounded;
    Color accentColor = colors.primary;
    String buttonText = 'Confirm Action';

    if (plan.hasDeleteTracker) {
      final name = plan.deleteTrackerPayload!['tracker_name'] ?? plan.deleteTrackerPayload!['name'] ?? 'Tracker';
      title = 'REMOVE TRACKER PROPOSAL';
      desc = 'Agent proposes to permanently delete tracker: "$name"';
      icon = Icons.delete_sweep_rounded;
      accentColor = Colors.redAccent;
      buttonText = 'Delete Tracker';
    } else if (plan.hasDuplicateTracker) {
      final name = plan.duplicateTrackerPayload!['tracker_name'] ?? plan.duplicateTrackerPayload!['name'] ?? 'Tracker';
      title = 'DUPLICATE TRACKER PROPOSAL';
      desc = 'Agent proposes to duplicate tracker: "$name"';
      icon = Icons.copy_all_rounded;
      accentColor = Colors.purpleAccent;
      buttonText = 'Duplicate Tracker';
    } else if (plan.hasEditTracker) {
      final name = plan.editTrackerPayload!['tracker_name'] ?? plan.editTrackerPayload!['name'] ?? 'Tracker';
      final newName = plan.editTrackerPayload!['new_name'] ?? plan.editTrackerPayload!['name'];
      title = 'EDIT TRACKER PROPOSAL';
      desc = 'Agent proposes to edit tracker: "$name"${newName != null && newName != name ? " -> Rename to: $newName" : ""}';
      icon = Icons.edit_note_rounded;
      accentColor = Colors.blueAccent;
      buttonText = 'Apply Edits';
    }

    return Container(
      constraints: BoxConstraints(maxWidth: MediaQuery.of(context).size.width * 0.92),
      decoration: BoxDecoration(
        color: isDark ? colors.surfaceContainerLowest : Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: accentColor.withValues(alpha: 0.35),
          width: 1.5,
        ),
        boxShadow: [
          BoxShadow(
            color: accentColor.withValues(alpha: 0.08),
            blurRadius: 16,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            decoration: BoxDecoration(
              color: accentColor.withValues(alpha: 0.1),
              borderRadius: const BorderRadius.only(
                topLeft: Radius.circular(18),
                topRight: Radius.circular(18),
              ),
            ),
            child: Row(
              children: [
                Icon(icon, color: accentColor, size: 20),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.bold,
                      color: accentColor,
                      letterSpacing: 1.1,
                    ),
                  ),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  desc,
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: isDark ? Colors.white : Colors.black87,
                  ),
                ),
                const SizedBox(height: 16),
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton.icon(
                    onPressed: plan.isApplied ? null : () => _confirmAndLaunchPlan(plan),
                    icon: Icon(plan.isApplied ? Icons.check_circle_rounded : icon, size: 18),
                    label: Text(plan.isApplied ? 'Action Completed' : buttonText),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: accentColor,
                      foregroundColor: Colors.white,
                      disabledBackgroundColor: isDark ? Colors.grey[800] : Colors.grey[300],
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildActionPlanCard(AgentActionPlan plan, AppThemeColors colors, bool isDark) {
    if (plan.hasAnalysisAction && !plan.hasTracker) {
      return _buildAnalysisActionCard(plan, colors, isDark);
    }
    if (plan.hasEntryLog && !plan.hasTracker) {
      return _buildLogEntryCard(plan, colors, isDark);
    }
    if ((plan.hasDeleteTracker || plan.hasDuplicateTracker || plan.hasEditTracker) && !plan.hasTracker) {
      return _buildTrackerMutationCard(plan, colors, isDark);
    }

    final routine = plan.routinePayload;
    final goal = plan.goalPayload;

    return Container(
      constraints: BoxConstraints(maxWidth: MediaQuery.of(context).size.width * 0.92),
      decoration: BoxDecoration(
        color: isDark ? colors.surfaceContainerLowest : Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: colors.primary.withValues(alpha: 0.35),
          width: 1.5,
        ),
        boxShadow: [
          BoxShadow(
            color: colors.primary.withValues(alpha: 0.08),
            blurRadius: 16,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header Badge
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            decoration: BoxDecoration(
              color: colors.primary.withValues(alpha: 0.1),
              borderRadius: const BorderRadius.only(
                topLeft: Radius.circular(18),
                topRight: Radius.circular(18),
              ),
            ),
            child: Row(
              children: [
                Icon(Icons.hub_rounded, color: colors.primary, size: 20),
                const SizedBox(width: 8),
                Text(
                  'ARCHITECTED HABIT SYSTEM',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w900,
                    letterSpacing: 1.1,
                    color: colors.primary,
                  ),
                ),
                const Spacer(),
                if (plan.isApplied)
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    decoration: BoxDecoration(
                      color: Colors.green.withValues(alpha: 0.15),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: const Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.check_circle, color: Colors.green, size: 14),
                        SizedBox(width: 4),
                        Text(
                          'LAUNCHED',
                          style: TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.bold,
                            color: Colors.green,
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),

          Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Category Grouping Badge
                if (plan.categoryName != null) ...[
                  Container(
                    margin: const EdgeInsets.only(bottom: 14),
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                    decoration: BoxDecoration(
                      color: colors.primary.withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: colors.primary.withValues(alpha: 0.25)),
                    ),
                    child: Row(
                      children: [
                        Icon(Icons.folder_special_rounded, color: colors.primary, size: 18),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'GROUPED UNDER CATEGORY',
                                style: TextStyle(
                                  fontSize: 10,
                                  fontWeight: FontWeight.w900,
                                  letterSpacing: 0.8,
                                  color: isDark ? Colors.grey[400] : Colors.grey[600],
                                ),
                              ),
                              Text(
                                plan.categoryName!,
                                style: TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.bold,
                                  color: colors.primary,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ],

                // Trackers List Preview
                ...List.generate(plan.trackersList.length, (idx) {
                  final t = plan.trackersList[idx];
                  final tFields = plan.parseTrackerFields(idx);

                  return Container(
                    margin: EdgeInsets.only(bottom: idx == plan.trackersList.length - 1 ? 8 : 12),
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: isDark ? colors.surfaceContainerLow : Colors.grey[50],
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                        color: isDark ? Colors.grey[800]! : Colors.grey[200]!,
                      ),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            CircleAvatar(
                              radius: 14,
                              backgroundColor: colors.primary.withValues(alpha: 0.15),
                              child: Text(
                                '${idx + 1}',
                                style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: colors.primary),
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    (t['name'] ?? 'Habit Tracker').toString(),
                                    style: const TextStyle(fontSize: 14, fontWeight: FontWeight.bold),
                                  ),
                                  if (t['description'] != null)
                                    Text(
                                      t['description'].toString(),
                                      style: TextStyle(fontSize: 11, color: Colors.grey[600]),
                                    ),
                                ],
                              ),
                            ),
                          ],
                        ),
                        if (tFields.isNotEmpty) ...[
                          const SizedBox(height: 8),
                          Wrap(
                            spacing: 6,
                            runSpacing: 6,
                            children: tFields.map((f) {
                              return Container(
                                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                                decoration: BoxDecoration(
                                  color: isDark ? colors.surfaceContainerLowest : Colors.white,
                                  borderRadius: BorderRadius.circular(8),
                                  border: Border.all(color: isDark ? Colors.white10 : Colors.black12),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(_getFieldIcon(f.type), size: 12, color: colors.primary),
                                    const SizedBox(width: 4),
                                    Text(
                                      f.label,
                                      style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w600),
                                    ),
                                    if (f.unit != null && f.unit!.isNotEmpty) ...[
                                      const SizedBox(width: 3),
                                      Text('(${f.unit})', style: const TextStyle(fontSize: 9, color: Colors.grey)),
                                    ],
                                  ],
                                ),
                              );
                            }).toList(),
                          ),
                        ],
                      ],
                    ),
                  );
                }),

                // Schedule Preview
                if (routine != null) ...[
                  const Divider(height: 1),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      const CircleAvatar(
                        radius: 16,
                        backgroundColor: Colors.blueAccent,
                        child: Icon(Icons.alarm_on_rounded, color: Colors.white, size: 18),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              (routine['display'] ?? 'Smart Schedule').toString(),
                              style: const TextStyle(fontSize: 13, fontWeight: FontWeight.bold),
                            ),
                            if (routine['message'] != null)
                              Text(
                                '"${routine['message']}"',
                                style: const TextStyle(fontSize: 11, fontStyle: FontStyle.italic, color: Colors.blueAccent),
                              ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                ],

                // Goal Preview
                if (goal != null) ...[
                  const Divider(height: 1),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      const CircleAvatar(
                        radius: 16,
                        backgroundColor: Colors.amber,
                        child: Icon(Icons.emoji_events_rounded, color: Colors.white, size: 18),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          'Goal: Target ${goal['end_goal']} within ${goal['final_time_days'] ?? 30} days',
                          style: const TextStyle(fontSize: 13, fontWeight: FontWeight.bold),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                ],

                // Collaborative Customization Callout
                if (!plan.isApplied) ...[
                  Container(
                    margin: const EdgeInsets.only(top: 4, bottom: 12),
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: isDark ? colors.surfaceContainerLow : Colors.grey[100],
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Row(
                      children: [
                        Icon(Icons.tune_rounded, size: 16, color: colors.primary),
                        const SizedBox(width: 8),
                        const Expanded(
                          child: Text(
                            'Want to tweak metrics, names, or reminders? Tap Customize or tell me in chat before building!',
                            style: TextStyle(fontSize: 11, fontStyle: FontStyle.italic),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],

                // Action Buttons
                SizedBox(
                  width: double.infinity,
                  child: plan.isApplied
                      ? OutlinedButton.icon(
                          onPressed: () {
                            Navigator.pop(context);
                          },
                          icon: const Icon(Icons.check_rounded, color: Colors.green),
                          label: const Text('System Active • Return to Home'),
                          style: OutlinedButton.styleFrom(
                            padding: const EdgeInsets.symmetric(vertical: 14),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                          ),
                        )
                      : Row(
                          children: [
                            Expanded(
                              flex: 2,
                              child: OutlinedButton.icon(
                                onPressed: () => _showCustomizePlanSheet(plan),
                                icon: const Icon(Icons.edit_note_rounded, size: 18),
                                label: const FittedBox(
                                  fit: BoxFit.scaleDown,
                                  child: Text('Customize', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold)),
                                ),
                                style: OutlinedButton.styleFrom(
                                  padding: const EdgeInsets.symmetric(vertical: 13, horizontal: 8),
                                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              flex: 3,
                              child: ElevatedButton.icon(
                                onPressed: () => _confirmAndLaunchPlan(plan),
                                icon: const Icon(Icons.rocket_launch_rounded, color: Colors.white, size: 16),
                                label: FittedBox(
                                  fit: BoxFit.scaleDown,
                                  child: Text(
                                    plan.trackersList.length > 1
                                        ? 'Launch All (${plan.trackersList.length})'
                                        : 'Launch System',
                                    style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
                                  ),
                                ),
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: colors.primary,
                                  foregroundColor: Colors.white,
                                  padding: const EdgeInsets.symmetric(vertical: 13, horizontal: 8),
                                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                                  elevation: 4,
                                ),
                              ),
                            ),
                          ],
                        ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildLogEntryCard(AgentActionPlan plan, AppThemeColors colors, bool isDark) {
    final appState = Provider.of<AppState>(context, listen: false);
    final isMulti = plan.hasMultipleEntryLogs;
    final logCount = plan.entryLogs.length;

    return Container(
      constraints: BoxConstraints(maxWidth: MediaQuery.of(context).size.width * 0.92),
      decoration: BoxDecoration(
        color: isDark ? colors.surfaceContainerLowest : Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: Colors.amber.withValues(alpha: 0.45),
          width: 1.5,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.amber.withValues(alpha: 0.08),
            blurRadius: 16,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header Badge
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            decoration: BoxDecoration(
              color: Colors.amber.withValues(alpha: 0.15),
              borderRadius: const BorderRadius.only(
                topLeft: Radius.circular(18),
                topRight: Radius.circular(18),
              ),
            ),
            child: Row(
              children: [
                Icon(
                  isMulti ? Icons.checklist_rounded : Icons.edit_calendar_rounded,
                  color: Colors.amber,
                  size: 20,
                ),
                const SizedBox(width: 8),
                Text(
                  isMulti ? 'RECORD MULTIPLE HABIT ENTRIES ($logCount)' : 'RECORD HABIT ENTRY',
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w900,
                    letterSpacing: 1.1,
                    color: Colors.amber,
                  ),
                ),
                const Spacer(),
                if (plan.isApplied)
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    decoration: BoxDecoration(
                      color: Colors.green.withValues(alpha: 0.15),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: const Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.check_circle, color: Colors.green, size: 14),
                        SizedBox(width: 4),
                        Text(
                          'SAVED',
                          style: TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.bold,
                            color: Colors.green,
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),

          Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                ...plan.entryLogs.asMap().entries.map((entry) {
                  final idx = entry.key;
                  final logData = entry.value;
                  final trackerName = (logData['tracker_name'] ?? logData['tracker'] ?? 'Habit').toString();
                  final rawValues = logData['values'] ?? logData['data'] ?? {};
                  final values = Map<String, dynamic>.from(rawValues is Map ? rawValues : {});

                  final normName = trackerName.trim().toLowerCase();
                  final matchedTracker = appState.trackers.cast<Tracker?>().firstWhere(
                    (t) => t!.name.trim().toLowerCase() == normName ||
                           (normName.length >= 3 && t.name.trim().toLowerCase().contains(normName)),
                    orElse: () => null,
                  );

                  return Container(
                    margin: EdgeInsets.only(bottom: idx < plan.entryLogs.length - 1 ? 14 : 0),
                    padding: isMulti ? const EdgeInsets.all(12) : EdgeInsets.zero,
                    decoration: isMulti
                        ? BoxDecoration(
                            color: isDark ? colors.surfaceContainerLow : Colors.grey[50],
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(
                              color: isDark ? Colors.white10 : Colors.black.withValues(alpha: 0.06),
                            ),
                          )
                        : null,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            CircleAvatar(
                              radius: 16,
                              backgroundColor: Colors.amber.withValues(alpha: 0.18),
                              child: Icon(
                                isMulti ? Icons.check_circle_outline_rounded : Icons.bolt_rounded,
                                color: Colors.amber[800] ?? Colors.amber,
                                size: 18,
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                trackerName,
                                style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 10),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: values.entries.map((e) {
                            final rawKey = e.key;
                            final val = e.value;

                            final cleanKey = rawKey.trim().toLowerCase().replaceAll(' ', '_');
                            TrackerField? field;
                            if (matchedTracker != null) {
                              for (final f in matchedTracker.fields) {
                                if (f.id.trim().toLowerCase() == cleanKey ||
                                    f.label.trim().toLowerCase().replaceAll(' ', '_') == cleanKey) {
                                  field = f;
                                  break;
                                }
                              }
                            }

                            final label = field?.label ?? rawKey.replaceAll('_', ' ');
                            String displayVal = val.toString();

                            if (field?.type == TrackerFieldType.duration ||
                                cleanKey.contains('duration') ||
                                cleanKey.contains('time')) {
                              final secs = AgentExecutor.parseDurationToSeconds(val, unitHint: field?.unit);
                              if (secs > 0) {
                                displayVal = AgentExecutor.formatDurationSeconds(secs);
                              }
                            } else if (field?.type == TrackerFieldType.slider) {
                              final max = field?.maxValue != null ? '/${field!.maxValue!.toInt()}' : '/10';
                              displayVal = '$val$max';
                            } else if (field?.type == TrackerFieldType.boolean) {
                              final isDone = val == true || val == 1 || val == 'true' || val == 'done' || val == 'yes';
                              displayVal = isDone ? '✓ Completed' : 'Not Completed';
                            } else if (field?.unit != null && field!.unit!.isNotEmpty && !displayVal.contains(field.unit!)) {
                              displayVal = '$displayVal ${field.unit}';
                            }

                            return Container(
                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                              decoration: BoxDecoration(
                                color: isDark
                                    ? (isMulti ? colors.surfaceContainerLowest : colors.surfaceContainerLow)
                                    : (isMulti ? Colors.white : Colors.grey[100]),
                                borderRadius: BorderRadius.circular(10),
                                border: isMulti
                                    ? Border.all(color: isDark ? Colors.white12 : Colors.black12)
                                    : null,
                              ),
                              child: Text(
                                '$label: $displayVal',
                                style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                              ),
                            );
                          }).toList(),
                        ),
                      ],
                    ),
                  );
                }),
                const SizedBox(height: 16),
                SizedBox(
                  width: double.infinity,
                  child: plan.isApplied
                      ? OutlinedButton.icon(
                          onPressed: null,
                          icon: const Icon(Icons.check_circle_rounded, color: Colors.green),
                          label: Text(
                            isMulti ? 'All $logCount Entries Recorded' : 'Entry Recorded',
                            style: const TextStyle(color: Colors.green),
                          ),
                        )
                      : ElevatedButton.icon(
                          onPressed: () => _executePlan(plan),
                          icon: const Icon(Icons.check_rounded, color: Colors.white),
                          label: Text(
                            isMulti ? 'Save All Entries ($logCount Trackers)' : 'Save Log Entry (1-Tap)',
                            style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
                          ),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: Colors.amber[700],
                            foregroundColor: Colors.white,
                            padding: const EdgeInsets.symmetric(vertical: 14),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                          ),
                        ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  void _showAchievementUnlockedDialog(
    BuildContext context,
    List<TrackerAchievement> achievements,
    AppThemeColors colors,
    bool isDark,
  ) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        backgroundColor: isDark ? const Color(0xFF1E1E24) : Colors.white,
        title: Column(
          children: [
            const Icon(Icons.emoji_events_rounded, color: Colors.amber, size: 50),
            const SizedBox(height: 8),
            Text(
              'Achievement Unlocked!',
              style: TextStyle(
                fontWeight: FontWeight.w900,
                color: isDark ? Colors.white : Colors.black87,
              ),
            ),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: achievements.map((ach) {
            return Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Colors.amber.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: Colors.amber.withValues(alpha: 0.3)),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.stars_rounded, color: Colors.amber, size: 28),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            ach.title,
                            style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
                          ),
                          if (ach.description.isNotEmpty) ...[
                            const SizedBox(height: 2),
                            Text(
                              ach.description,
                              style: TextStyle(fontSize: 12, color: isDark ? Colors.grey[400] : Colors.grey[600]),
                            ),
                          ],
                          const SizedBox(height: 4),
                          Row(
                            children: [
                              if (ach.coinReward > 0) ...[
                                const Icon(Icons.monetization_on_rounded, size: 14, color: Colors.amber),
                                const SizedBox(width: 4),
                                Text(
                                  '+${ach.coinReward} Coins',
                                  style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Colors.amber),
                                ),
                                const SizedBox(width: 8),
                              ],
                              if (ach.trophyReward > 0) ...[
                                const Icon(Icons.emoji_events_rounded, size: 14, color: Colors.amber),
                                const SizedBox(width: 4),
                                Text(
                                  '+${ach.trophyReward} Trophy',
                                  style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Colors.amber),
                                ),
                              ],
                            ],
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            );
          }).toList(),
        ),
        actions: [
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx),
            style: ElevatedButton.styleFrom(
              backgroundColor: colors.primary,
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            ),
            child: const Text('Awesome!', style: TextStyle(fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    );
  }

  IconData _getFieldIcon(TrackerFieldType type) {
    switch (type) {
      case TrackerFieldType.slider:
        return Icons.linear_scale_rounded;
      case TrackerFieldType.number:
        return Icons.pin_rounded;
      case TrackerFieldType.duration:
        return Icons.timer_outlined;
      case TrackerFieldType.boolean:
        return Icons.check_circle_outline_rounded;
      case TrackerFieldType.text:
        return Icons.notes_rounded;
      case TrackerFieldType.photo:
        return Icons.photo_camera_rounded;
      case TrackerFieldType.list:
        return Icons.list_rounded;
      case TrackerFieldType.location:
        return Icons.place_rounded;
    }
  }

  Widget _buildInputBar(AppThemeColors colors, bool isDark) {
    final appState = Provider.of<AppState>(context, listen: true);
    final isPro = appState.isPro;

    return Container(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 20),
      decoration: BoxDecoration(
        color: isDark ? colors.surfaceContainerLowest : Colors.white,
        border: Border(
          top: BorderSide(
            color: isDark ? Colors.white10 : Colors.black12,
          ),
        ),
      ),
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Selected Image Preview Chip
            if (_selectedAttachmentFile != null)
              Container(
                margin: const EdgeInsets.only(bottom: 8),
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                decoration: BoxDecoration(
                  color: isDark ? colors.surfaceContainerLow : Colors.grey[200],
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: colors.primary.withValues(alpha: 0.3)),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    ClipRRect(
                      borderRadius: BorderRadius.circular(6),
                      child: Image.file(
                        File(_selectedAttachmentFile!.path),
                        width: 32,
                        height: 32,
                        fit: BoxFit.cover,
                        errorBuilder: (context, error, stackTrace) => const Icon(Icons.image, size: 24),
                      ),
                    ),
                    const SizedBox(width: 8),
                    ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 160),
                      child: Text(
                        _selectedAttachmentFile!.name,
                        style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    const SizedBox(width: 4),
                    InkWell(
                      onTap: () => setState(() {
                        _selectedAttachmentFile = null;
                        _selectedAttachmentMimeType = null;
                      }),
                      child: const Padding(
                        padding: EdgeInsets.all(4.0),
                        child: Icon(Icons.close_rounded, size: 16, color: Colors.grey),
                      ),
                    ),
                  ],
                ),
              ),

            Row(
              children: [
                // Attach button with free-user lock & popup trigger
                Builder(
                  builder: (btnCtx) {
                    return Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: GestureDetector(
                        onTap: () {
                          if (isPro) {
                            _showAttachmentPicker(context);
                          } else {
                            _showProFeaturePopup(btnCtx);
                          }
                        },
                        child: Stack(
                          clipBehavior: Clip.none,
                          children: [
                            Container(
                              width: 40,
                              height: 40,
                              decoration: BoxDecoration(
                                color: isPro
                                    ? colors.primary.withValues(alpha: 0.12)
                                    : (isDark ? Colors.white10 : Colors.grey[200]),
                                shape: BoxShape.circle,
                                border: Border.all(
                                  color: isPro
                                      ? colors.primary.withValues(alpha: 0.3)
                                      : (isDark ? Colors.white12 : Colors.grey[300]!),
                                ),
                              ),
                              child: Icon(
                                Icons.attach_file_rounded,
                                color: isPro ? colors.primary : (isDark ? Colors.grey[400] : Colors.grey[600]),
                                size: 20,
                              ),
                            ),
                            if (!isPro)
                              Positioned(
                                right: -2,
                                top: -2,
                                child: Container(
                                  padding: const EdgeInsets.all(3),
                                  decoration: const BoxDecoration(
                                    color: Colors.amber,
                                    shape: BoxShape.circle,
                                  ),
                                  child: const Icon(
                                    Icons.lock_rounded,
                                    size: 10,
                                    color: Colors.black,
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                    );
                  },
                ),

                Expanded(
                  child: TextField(
                    controller: _textController,
                    minLines: 1,
                    maxLines: 4,
                    textCapitalization: TextCapitalization.sentences,
                    textInputAction: TextInputAction.send,
                    onSubmitted: (val) => _handleSendMessage(val),
                    decoration: InputDecoration(
                      hintText: 'Ask Felix anything or tell a habit goal...',
                      hintStyle: const TextStyle(fontSize: 13, color: Colors.grey),
                      filled: true,
                      fillColor: isDark ? colors.surfaceContainerLow : Colors.grey[100],
                      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(24),
                        borderSide: BorderSide.none,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Container(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      colors: [colors.primary, colors.secondary],
                    ),
                    shape: BoxShape.circle,
                  ),
                  child: IconButton(
                    icon: const Icon(Icons.arrow_upward_rounded, color: Colors.white),
                    onPressed: _isLoading ? null : () => _handleSendMessage(),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  void _showProFeaturePopup(BuildContext btnCtx) {
    HapticFeedback.lightImpact();
    _proPopupOverlay?.remove();

    final renderBox = btnCtx.findRenderObject() as RenderBox?;
    final offset = renderBox?.localToGlobal(Offset.zero) ?? Offset.zero;

    late OverlayEntry entry;
    entry = OverlayEntry(
      builder: (context) => Stack(
        children: [
          Positioned.fill(
            child: GestureDetector(
              behavior: HitTestBehavior.translucent,
              onTap: () {
                entry.remove();
                _proPopupOverlay = null;
              },
            ),
          ),
          Positioned(
            left: 16,
            bottom: MediaQuery.of(context).size.height - offset.dy + 8,
            child: Material(
              color: Colors.transparent,
              child: TweenAnimationBuilder<double>(
                duration: const Duration(milliseconds: 220),
                curve: Curves.easeOutBack,
                tween: Tween(begin: 0.85, end: 1.0),
                builder: (context, val, child) => Transform.scale(
                  scale: val,
                  alignment: Alignment.bottomLeft,
                  child: child,
                ),
                child: Container(
                  width: 290,
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: const Color(0xFF1E1E2E),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: Colors.amberAccent.withValues(alpha: 0.7), width: 1.2),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.45),
                        blurRadius: 14,
                        offset: const Offset(0, 4),
                      ),
                    ],
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          const Icon(Icons.workspace_premium_rounded, color: Colors.amberAccent, size: 18),
                          const SizedBox(width: 6),
                          const Text(
                            'Pro Feature',
                            style: TextStyle(
                              color: Colors.amberAccent,
                              fontSize: 13,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          const Spacer(),
                          GestureDetector(
                            onTap: () {
                              entry.remove();
                              _proPopupOverlay = null;
                            },
                            child: const Icon(Icons.close_rounded, size: 16, color: Colors.white54),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      const Text(
                        'Only Pro users can attach images and files to Felix for multimodal analysis.',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 11,
                          height: 1.35,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Align(
                        alignment: Alignment.centerRight,
                        child: TextButton(
                          style: TextButton.styleFrom(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                            minimumSize: Size.zero,
                            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                            foregroundColor: Colors.amberAccent,
                          ),
                          onPressed: () {
                            entry.remove();
                            _proPopupOverlay = null;
                            // Single paywall everywhere: go through RevenueCat
                            // (attemptProAction) instead of a bespoke screen, so
                            // there is exactly one paywall to design and A/B test.
                            attemptProAction(context, () {});
                          },
                          child: const Text(
                            'Upgrade to Pro →',
                            style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );

    _proPopupOverlay = entry;
    Overlay.of(context).insert(entry);

    Future.delayed(const Duration(milliseconds: 4000), () {
      if (_proPopupOverlay == entry) {
        entry.remove();
        _proPopupOverlay = null;
      }
    });
  }

  void _showAttachmentPicker(BuildContext context) {
    HapticFeedback.lightImpact();
    final colors = Theme.of(context).extension<AppThemeColors>()!;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    showModalBottomSheet(
      context: context,
      backgroundColor: isDark ? const Color(0xFF1E1E2E) : Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: colors.primary.withValues(alpha: 0.15),
                        shape: BoxShape.circle,
                      ),
                      child: Icon(Icons.attach_file_rounded, color: colors.primary, size: 20),
                    ),
                    const SizedBox(width: 12),
                    const Text(
                      'Attach to Felix',
                      style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                ListTile(
                  leading: Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: Colors.blue.withValues(alpha: 0.15),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: const Icon(Icons.camera_alt_rounded, color: Colors.blue, size: 22),
                  ),
                  title: const Text('Take Photo', style: TextStyle(fontWeight: FontWeight.w600)),
                  subtitle: const Text('Capture meals, gym boards, or smartwatch screens', style: TextStyle(fontSize: 11)),
                  onTap: () async {
                    Navigator.pop(ctx);
                    final picker = ImagePicker();
                    final image = await picker.pickImage(
                      source: ImageSource.camera,
                      maxWidth: 1024,
                      maxHeight: 1024,
                      imageQuality: 80,
                    );
                    if (image != null && mounted) {
                      setState(() {
                        _selectedAttachmentFile = image;
                        _selectedAttachmentMimeType = image.mimeType ?? 'image/jpeg';
                      });
                    }
                  },
                ),
                ListTile(
                  leading: Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: Colors.purple.withValues(alpha: 0.15),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: const Icon(Icons.photo_library_rounded, color: Colors.purple, size: 22),
                  ),
                  title: const Text('Choose from Gallery', style: TextStyle(fontWeight: FontWeight.w600)),
                  subtitle: const Text('Select gym logs, running stats, or receipts', style: TextStyle(fontSize: 11)),
                  onTap: () async {
                    Navigator.pop(ctx);
                    final picker = ImagePicker();
                    final image = await picker.pickImage(
                      source: ImageSource.gallery,
                      maxWidth: 1024,
                      maxHeight: 1024,
                      imageQuality: 80,
                    );
                    if (image != null && mounted) {
                      setState(() {
                        _selectedAttachmentFile = image;
                        _selectedAttachmentMimeType = image.mimeType ?? 'image/jpeg';
                      });
                    }
                  },
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  void _showFelixCapabilitiesModal(BuildContext context) {
    HapticFeedback.lightImpact();
    final colors = Theme.of(context).extension<AppThemeColors>()!;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) {
        return Container(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.of(context).size.height * 0.85,
          ),
          decoration: BoxDecoration(
            color: isDark ? const Color(0xFF1E1E2E) : Colors.white,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                margin: const EdgeInsets.only(top: 12, bottom: 8),
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: Colors.grey.withValues(alpha: 0.4),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
                child: Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          colors: [colors.primary, colors.secondary],
                        ),
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(Icons.auto_awesome, color: Colors.white, size: 22),
                    ),
                    const SizedBox(width: 12),
                    const Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Meet Felix',
                            style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                          ),
                          Text(
                            'Your Autonomous AI Companion',
                            style: TextStyle(fontSize: 12, color: Colors.grey),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      icon: const Icon(Icons.close_rounded),
                      onPressed: () => Navigator.pop(ctx),
                    ),
                  ],
                ),
              ),
              const Divider(height: 1),
              Flexible(
                child: ListView(
                  shrinkWrap: true,
                  padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
                  children: [
                    _buildCapabilityCard(
                      icon: Icons.architecture_rounded,
                      iconColor: Colors.deepPurpleAccent,
                      title: 'Habit & Tracker Architect',
                      description: 'Tell Felix any goal and he will design complete trackers, custom data fields, target milestones, and reminder schedules.',
                    ),
                    const SizedBox(height: 12),
                    _buildCapabilityCard(
                      icon: Icons.checklist_rtl_rounded,
                      iconColor: Colors.tealAccent,
                      title: 'Multi-Tracker Instant Logging',
                      description: 'Mention multiple activities in one prompt (e.g. "Ran 5km in 25 mins, drank 8 cups of water"). Felix logs all of them simultaneously.',
                    ),
                    const SizedBox(height: 12),
                    _buildCapabilityCard(
                      icon: Icons.analytics_rounded,
                      iconColor: Colors.indigoAccent,
                      title: 'Verified AI Analytics Engine',
                      description: 'Request performance reviews or correlation insights. Felix stages official statistical reports, saves .md/.json files, and remembers results.',
                    ),
                    const SizedBox(height: 12),
                    _buildCapabilityCard(
                      icon: Icons.photo_camera_rounded,
                      iconColor: Colors.amberAccent,
                      title: 'Multimodal Vision (Pro)',
                      description: 'Attach photos of meals, gym boards, workout logs, or smartwatch summaries. Felix extracts the data and logs it directly.',
                      isProBadge: true,
                    ),
                    const SizedBox(height: 12),
                    _buildCapabilityCard(
                      icon: Icons.psychology_rounded,
                      iconColor: Colors.pinkAccent,
                      title: 'Adaptive Memory & Fine-Tuned Controls',
                      description: 'Felix remembers your preferences and targets. You can inspect or erase memories and toggle permissions anytime in Felix Settings.',
                    ),
                    const SizedBox(height: 20),
                    const Text(
                      'Try asking Felix:',
                      style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold),
                    ),
                    const SizedBox(height: 8),
                    ..._quickPrompts.map((prompt) => Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: InkWell(
                        borderRadius: BorderRadius.circular(12),
                        onTap: () {
                          Navigator.pop(ctx);
                          _handleSendMessage(prompt);
                        },
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                          decoration: BoxDecoration(
                            color: isDark ? colors.surfaceContainerLow : Colors.grey[100],
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: colors.primary.withValues(alpha: 0.15)),
                          ),
                          child: Row(
                            children: [
                              Expanded(
                                child: Text(
                                  prompt,
                                  style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w500),
                                ),
                              ),
                              Icon(Icons.arrow_forward_ios_rounded, size: 12, color: colors.primary),
                            ],
                          ),
                        ),
                      ),
                    )),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildCapabilityCard({
    required IconData icon,
    required Color iconColor,
    required String title,
    required String description,
    bool isProBadge = false,
  }) {
    final colors = Theme.of(context).extension<AppThemeColors>()!;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: isDark ? colors.surfaceContainerLow : Colors.grey[50],
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: isProBadge
              ? Colors.amber.withValues(alpha: 0.4)
              : (isDark ? Colors.white10 : Colors.black12),
        ),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: iconColor.withValues(alpha: 0.15),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(icon, color: iconColor, size: 20),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Text(
                      title,
                      style: const TextStyle(fontSize: 13, fontWeight: FontWeight.bold),
                    ),
                    if (isProBadge) ...[
                      const SizedBox(width: 6),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                        decoration: BoxDecoration(
                          color: Colors.amber,
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: const Text(
                          'PRO',
                          style: TextStyle(
                            fontSize: 9,
                            fontWeight: FontWeight.w900,
                            color: Colors.black,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  description,
                  style: const TextStyle(fontSize: 11, color: Colors.grey, height: 1.35),
                ),
              ],
            ),
          ),
        ],
      ),
    );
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
}

/// Data carrier and parser for Felix Executive Briefings and Behavioral Analyses.
class FelixReportData {
  final bool isDaily;
  final String title;
  final String range;
  final String? keyFinding;
  final int? dailyScore;
  final String? scoreLabel;
  final String? coachInsight;
  final String? topTrendMetric;
  final String? topTrendPercentage;
  final String? topTrendDescription;
  final String? correlationVar1;
  final String? correlationVar2;
  final String? correlationStrength;
  final String? correlationDescription;
  final String? savedFileName;

  const FelixReportData({
    required this.isDaily,
    required this.title,
    required this.range,
    this.keyFinding,
    this.dailyScore,
    this.scoreLabel,
    this.coachInsight,
    this.topTrendMetric,
    this.topTrendPercentage,
    this.topTrendDescription,
    this.correlationVar1,
    this.correlationVar2,
    this.correlationStrength,
    this.correlationDescription,
    this.savedFileName,
  });

  /// Factory that checks whether the message represents an analysis report.
  static FelixReportData? fromMessage(AgentChatMessage msg) {
    if (msg.isUser) return null;

    try {
      // 1. Structured data attached directly on message
      if (msg.hasAnalysisData) {
        final data = msg.analysisData!;
        final isDaily = msg.analysisType == 'daily';
        final range = (msg.analysisRange ?? '30d').toUpperCase();
        final title = isDaily ? 'DAILY PERFORMANCE BRIEFING' : '$range BEHAVIORAL SYNTHESIS';

        final trends = (data['trends'] as List?) ?? [];
        final correlations = (data['correlations'] as List?) ?? [];
        final firstTrend = trends.isNotEmpty && trends.first is Map ? trends.first as Map : null;
        final firstCorr = correlations.isNotEmpty && correlations.first is Map ? correlations.first as Map : null;

        final rawScore = data['daily_score'];
        final int? score = rawScore is int ? rawScore : int.tryParse(rawScore?.toString() ?? '');

        return FelixReportData(
          isDaily: isDaily,
          title: title,
          range: range,
          keyFinding: data['summary']?.toString(),
          dailyScore: score,
          scoreLabel: data['score_label']?.toString(),
          coachInsight: data['coach_insight']?.toString(),
          topTrendMetric: firstTrend?['metric']?.toString(),
          topTrendPercentage: firstTrend?['percentage']?.toString(),
          topTrendDescription: firstTrend?['description']?.toString(),
          correlationVar1: firstCorr?['variable1']?.toString(),
          correlationVar2: firstCorr?['variable2']?.toString(),
          correlationStrength: firstCorr?['strength']?.toString(),
          correlationDescription: firstCorr?['description']?.toString(),
          savedFileName: msg.savedReportFileName,
        );
      }

      // 2. Fallback text parser (for messages already in chat history or generated as markdown)
      final text = msg.content;
      if (text.contains('Behavioral Analysis Generated') || text.contains('Behavioral Analysis')) {
        final rangeMatch = RegExp(r'(\d+[A-Za-z]+)\s+Behavioral Analysis', caseSensitive: false).firstMatch(text);
        final range = rangeMatch?.group(1)?.toUpperCase() ?? '30D';

        String? keyFinding;
        final kfMatch = RegExp(r'Key Finding:\*?\*?\s*([^\n]+)').firstMatch(text);
        if (kfMatch != null) keyFinding = kfMatch.group(1)?.trim();

        String? trendMetric;
        String? trendPerc;
        String? trendDesc;
        final trendMatch = RegExp(r'Top Trend:\*?\*?\s*([^:(]+)(?:\(([^)]+)\))?:?\s*([^\n]+)?').firstMatch(text);
        if (trendMatch != null) {
          trendMetric = trendMatch.group(1)?.trim();
          trendPerc = trendMatch.group(2)?.trim();
          trendDesc = trendMatch.group(3)?.trim();
        }

        String? corrVar1;
        String? corrVar2;
        String? corrStrength;
        String? corrDesc;
        final corrMatch = RegExp(r'Key Correlation:\*?\*?\s*([^↔\n]+)↔\s*([^(:\n]+)(?:\(([^)]+)\))?:?\s*([^\n]+)?').firstMatch(text);
        if (corrMatch != null) {
          corrVar1 = corrMatch.group(1)?.trim();
          corrVar2 = corrMatch.group(2)?.trim();
          corrStrength = corrMatch.group(3)?.trim();
          corrDesc = corrMatch.group(4)?.trim();
        }

        String? fileName;
        final fileMatch = RegExp(r'(`|\()([A-Za-z0-9_\-\.]+\.md)(`|\))').firstMatch(text);
        if (fileMatch != null) fileName = fileMatch.group(2);

        return FelixReportData(
          isDaily: false,
          title: '$range BEHAVIORAL SYNTHESIS',
          range: range,
          keyFinding: keyFinding,
          topTrendMetric: trendMetric,
          topTrendPercentage: trendPerc,
          topTrendDescription: trendDesc,
          correlationVar1: corrVar1,
          correlationVar2: corrVar2,
          correlationStrength: corrStrength,
          correlationDescription: corrDesc,
          savedFileName: fileName,
        );
      }

      if (text.contains('Daily Performance Report Generated')) {
        final scoreMatch = RegExp(r'Daily Score:\*?\*?\s*(\d+)/100(?:\s*\(([^)]+)\))?').firstMatch(text);
        final int? score = scoreMatch != null ? int.tryParse(scoreMatch.group(1) ?? '') : null;
        final scoreLabel = scoreMatch?.group(2);

        String? summary;
        final sumMatch = RegExp(r'Summary:\*?\*?\s*([^\n]+)').firstMatch(text);
        if (sumMatch != null) summary = sumMatch.group(1)?.trim();

        String? coachInsight;
        final insightMatch = RegExp(r'Coach Insight:\*?\*?\s*([^\n]+)').firstMatch(text);
        if (insightMatch != null) coachInsight = insightMatch.group(1)?.trim();

        String? fileName;
        final fileMatch = RegExp(r'(`|\()([A-Za-z0-9_\-\.]+\.md)(`|\))').firstMatch(text);
        if (fileMatch != null) fileName = fileMatch.group(2);

        return FelixReportData(
          isDaily: true,
          title: 'DAILY PERFORMANCE BRIEFING',
          range: 'TODAY',
          keyFinding: summary,
          dailyScore: score,
          scoreLabel: scoreLabel,
          coachInsight: coachInsight,
          savedFileName: fileName,
        );
      }
    } catch (e) {
      developer.log('Error parsing Felix report data: $e', name: 'FelixChat');
    }

    return null;
  }
}

