import 'package:flutter/material.dart';
import '../utils/theme.dart';

class FlexiUI {
  /// Base function to display a clean, reliable, non-stacking SnackBar notification.
  /// Automatically clears old snackbars before presenting new ones to prevent queue stacking.
  /// Features an explicit close (X) dismiss button, swipe-down dismiss, and a 3.2 second auto-fade duration.
  static void showSnackBar(
    BuildContext context, {
    required String message,
    IconData? icon,
    Color? backgroundColor,
    Color? textColor,
    Duration duration = const Duration(milliseconds: 3200),
    SnackBarAction? action,
  }) {
    if (!context.mounted) return;
    final scaffoldMessenger = ScaffoldMessenger.of(context);
    
    // 1. Clear any existing stacked snackbars instantly to prevent queue stacking
    scaffoldMessenger.clearSnackBars();

    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bg = backgroundColor ?? (isDark ? const Color(0xFF2D2D3D) : const Color(0xFF1E293B));
    final txt = textColor ?? Colors.white;

    // Guaranteed fallback timer to ensure auto-fade even if pointer/accessibility holds focus
    Future.delayed(duration, () {
      try {
        scaffoldMessenger.hideCurrentSnackBar();
      } catch (_) {}
    });

    scaffoldMessenger.showSnackBar(
      SnackBar(
        content: Row(
          children: [
            if (icon != null) ...[
              Icon(icon, color: txt, size: 20),
              const SizedBox(width: 10),
            ],
            Expanded(
              child: Text(
                message,
                style: TextStyle(
                  color: txt,
                  fontWeight: FontWeight.w600,
                  fontSize: 14,
                ),
              ),
            ),
            if (action == null) ...[
              const SizedBox(width: 8),
              Material(
                color: Colors.transparent,
                child: InkWell(
                  onTap: () {
                    scaffoldMessenger.hideCurrentSnackBar();
                  },
                  borderRadius: BorderRadius.circular(20),
                  child: Padding(
                    padding: const EdgeInsets.all(4.0),
                    child: Icon(Icons.close_rounded, color: txt.withValues(alpha: 0.8), size: 18),
                  ),
                ),
              ),
            ],
          ],
        ),
        action: action,
        backgroundColor: bg,
        behavior: SnackBarBehavior.floating,
        dismissDirection: DismissDirection.down,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        duration: duration,
      ),
    );
  }

  /// Shows a standardized error SnackBar.
  static void showErrorSnackBar(BuildContext context, {required String message}) {
    showSnackBar(
      context,
      message: message,
      icon: Icons.warning_amber_rounded,
      backgroundColor: Colors.redAccent.shade700,
      textColor: Colors.white,
    );
  }

  /// Shows a standardized success SnackBar.
  static void showSuccessSnackBar(BuildContext context, {required String message}) {
    showSnackBar(
      context,
      message: message,
      icon: Icons.check_circle_rounded,
      backgroundColor: const Color(0xFF10B981),
      textColor: Colors.white,
    );
  }

  /// Shows a standardized info SnackBar.
  static void showInfoSnackBar(BuildContext context, {required String message, IconData? icon}) {
    showSnackBar(
      context,
      message: message,
      icon: icon ?? Icons.info_outline_rounded,
      backgroundColor: const Color(0xFF3B82F6),
      textColor: Colors.white,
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
