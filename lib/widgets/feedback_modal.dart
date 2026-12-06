import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../providers/app_state.dart';
import '../services/feedback_service.dart';
import '../utils/theme.dart';
import 'glass_container.dart';

class FeedbackModal extends StatefulWidget {
  const FeedbackModal({super.key});

  @override
  State<FeedbackModal> createState() => _FeedbackModalState();
}

class _FeedbackModalState extends State<FeedbackModal> {
  final _feedbackController = TextEditingController();
  String _selectedCategory = 'feature_request';
  bool _isSubmitting = false;

  final Map<String, Map<String, String>> _categoryData = {
    'bug': {
      'label': '🪲 Bug',
      'placeholder':
          'Tell us what happened and what you expected to see. (e.g., "The chart didn\'t update after I logged my weight").',
    },
    'feature_request': {
      'label': '🚀 Feature Request',
      'placeholder':
          'What\'s missing? If you could add one "Superpower" to this app, what would it be?',
    },
    'aesthetic': {
      'label': '🎨 Aesthetic Suggestion',
      'placeholder':
          'What do you think of the theme? Any colors or icons you\'d change?',
    },
    'other': {'label': '💭 Other', 'placeholder': 'What\'s on your mind?'},
  };

  @override
  void dispose() {
    _feedbackController.dispose();
    super.dispose();
  }

  Future<void> _handleSubmit() async {
    if (_feedbackController.text.trim().isEmpty) return;

    setState(() => _isSubmitting = true);

    final appState = Provider.of<AppState>(context, listen: false);
    final success = await FeedbackService().submitFeedback(
      category: _selectedCategory,
      message: _feedbackController.text.trim(),
      submissionNumber: appState.feedbackCount + 1,
      email: null, // Could be linked if available
    );

    if (mounted) {
      final colors = Theme.of(context).extension<AppThemeColors>()!;
      setState(() => _isSubmitting = false);
      if (success) {
        final oldCount = appState.feedbackCount;
        await appState.incrementFeedbackCount();
        if (!mounted) return;
        final newCount = appState.feedbackCount;

        Navigator.pop(context);

        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: const Text(
              'Feedback received! Kian and the KITECH team are on it. 🚀',
            ),
            backgroundColor: colors.secondary,
          ),
        );

        if (newCount == 3 && oldCount < 3) {
          _showRoyaltySuccessModal();
        }
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: const Text('Failed to send feedback. Please try again.'),
            backgroundColor: colors.error,
          ),
        );
      }
    }
  }

  void _showRoyaltySuccessModal() {
    final colors = Theme.of(context).extension<AppThemeColors>()!;
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Text('Royalty Status Locked! 🎁'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text(
              'You\'ve unlocked 1 Month of Pro! We’ve flagged your KITECH ID for your reward. Thank you for being a founder!',
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 20),
            const Text(
              'Since you\'re helping us build, would you mind leaving us a review on the App Store? It helps other creators find us!',
              style: TextStyle(fontStyle: FontStyle.italic, color: Colors.grey),
              textAlign: TextAlign.center,
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Maybe Later'),
          ),
          ElevatedButton(
            onPressed: () {
              // Mock app store link
              Navigator.pop(context);
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: colors.primary,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
              ),
            ),
            child: const Text(
              'Leave a Review',
              style: TextStyle(color: Colors.white),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).extension<AppThemeColors>()!;
    final appState = Provider.of<AppState>(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Container(
      decoration: BoxDecoration(
        color: Theme.of(context).scaffoldBackgroundColor,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
      ),
      padding: EdgeInsets.only(
        bottom: MediaQuery.of(context).viewInsets.bottom + 24,
        left: 20,
        right: 20,
        top: 20,
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: Colors.grey[300],
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            const SizedBox(height: 24),
            const Text(
              'Help Build KITECH 🛠️',
              style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 8),
            const Text(
              'Your feedback directly shapes the future of FlexiTrack. Submit 3 suggestions or bug reports to unlock your reward: 1 Month of Pro!',
              style: TextStyle(height: 1.4, color: Colors.grey),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 20),
            // Progress Bar
            Column(
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    for (int i = 0; i < 3; i++)
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 4),
                        child: Icon(
                          i < appState.feedbackCount
                              ? Icons.circle
                              : Icons.circle_outlined,
                          size: 14,
                          color: colors.primary,
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  '${appState.feedbackCount}/3 Feedback submitted!',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                    color: colors.primary.withValues(alpha: 0.8),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 24),
            // Glassmorphic Form
            GlassContainer(
              padding: const EdgeInsets.all(16),
              opacity: isDark ? 0.05 : 0.03,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Category',
                    style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
                  ),
                  const SizedBox(height: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    decoration: BoxDecoration(
                      color: isDark
                          ? Colors.white.withValues(alpha: 0.05)
                          : Colors.black.withValues(alpha: 0.05),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: DropdownButtonHideUnderline(
                      child: DropdownButton<String>(
                        value: _selectedCategory,
                        isExpanded: true,
                        items: _categoryData.entries.map((entry) {
                          return DropdownMenuItem(
                            value: entry.key,
                            child: Text(entry.value['label']!),
                          );
                        }).toList(),
                        onChanged: (val) {
                          if (val != null) {
                            setState(() => _selectedCategory = val);
                          }
                        },
                      ),
                    ),
                  ),
                  const SizedBox(height: 20),
                  const Text(
                    'Message',
                    style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    controller: _feedbackController,
                    maxLines: 4,
                    onChanged: (_) => setState(() {}),
                    decoration: InputDecoration(
                      hintText:
                          _categoryData[_selectedCategory]!['placeholder'],
                      hintStyle: const TextStyle(
                        fontSize: 14,
                        color: Colors.grey,
                      ),
                      filled: true,
                      fillColor: isDark
                          ? Colors.white.withValues(alpha: 0.05)
                          : Colors.black.withValues(alpha: 0.05),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: BorderSide.none,
                      ),
                      contentPadding: const EdgeInsets.all(12),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Align(
                    alignment: Alignment.centerRight,
                    child: Text(
                      '${_feedbackController.text.length} characters',
                      style: const TextStyle(fontSize: 11, color: Colors.grey),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 24),
            ElevatedButton(
              onPressed:
                  _isSubmitting || _feedbackController.text.trim().isEmpty
                  ? null
                  : _handleSubmit,
              style: ElevatedButton.styleFrom(
                backgroundColor: colors.primary,
                padding: const EdgeInsets.symmetric(vertical: 16),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
                ),
                elevation: 0,
              ),
              child: _isSubmitting
                  ? const SizedBox(
                      height: 20,
                      width: 20,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : const Text(
                      'Submit Feedback',
                      style: TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
            ),
          ],
        ),
      ),
    );
  }
}
