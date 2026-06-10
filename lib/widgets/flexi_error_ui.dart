import 'package:flutter/material.dart';
import '../utils/theme.dart';

class FlexiUI {
  /// Shows a standardized error SnackBar with consistent styling.
  static void showErrorSnackBar(BuildContext context, {required String message}) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Row(
          children: [
            const Icon(Icons.warning_amber_rounded, color: Colors.white, size: 20),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                message,
                style: const TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.w600,
                  fontSize: 14,
                ),
              ),
            ),
          ],
        ),
        backgroundColor: Colors.redAccent.shade700,
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        margin: const EdgeInsets.all(16),
        duration: const Duration(seconds: 4),
      ),
    );
  }

  /// Shows a standardized error Dialog for more critical issues.
  static Future<void> showErrorDialog(BuildContext context, {
    required String title,
    required String message,
  }) async {
    final colors = Theme.of(context).extension<AppThemeColors>()!;
    
    return showDialog(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: colors.surfaceContainerLow,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Row(
          children: [
            Icon(Icons.error_outline_rounded, color: Colors.redAccent.shade700),
            const SizedBox(width: 12),
            Text(title, style: const TextStyle(fontWeight: FontWeight.w900)),
          ],
        ),
        content: Text(
          message,
          style: TextStyle(
            color: Theme.of(context).brightness == Brightness.dark 
              ? Colors.grey[300] 
              : Colors.grey[700],
            fontSize: 15,
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(
              'RETRY',
              style: TextStyle(
                color: colors.primary,
                fontWeight: FontWeight.w900,
                letterSpacing: 0.5,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
