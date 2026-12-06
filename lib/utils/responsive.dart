import 'package:flutter/material.dart';

/// Centralized Responsive & Accessibility Layout Utility for FlexiTrack.
/// Prevents RenderFlex overflows on narrow devices (<360dp) or under large accessibility text scalers.
class FlexiResponsive {
  /// True if the physical/logical width is less than 360dp.
  static bool isSmallScreen(BuildContext context) {
    return MediaQuery.of(context).size.width < 360;
  }

  /// True if the user has enabled large system accessibility text scaling (> 1.15x).
  static bool isLargeFont(BuildContext context) {
    return MediaQuery.of(context).textScaler.scale(14.0) > 16.5;
  }

  /// Screen width shorthand.
  static double width(BuildContext context) => MediaQuery.of(context).size.width;

  /// Screen height shorthand.
  static double height(BuildContext context) => MediaQuery.of(context).size.height;

  /// Returns 12.0 on narrow screens, 16.0 on normal/large screens.
  static double horizontalPadding(BuildContext context) {
    return isSmallScreen(context) ? 12.0 : 16.0;
  }

  /// Returns symmetric padding adapted to screen width.
  static EdgeInsets screenPadding(BuildContext context, {double vertical = 16.0}) {
    return EdgeInsets.symmetric(
      horizontal: horizontalPadding(context),
      vertical: vertical,
    );
  }

  /// Clamps text size or scale factor to avoid extreme overflows.
  static double clampedTextScale(BuildContext context, {double maxScale = 1.25}) {
    final currentScale = MediaQuery.of(context).textScaler.scale(1.0);
    return currentScale.clamp(0.85, maxScale);
  }
}

/// A responsive flex widget that switches between Row and Column depending on screen width
/// and accessibility text scaling, strictly preventing RenderFlex overflows.
class FlexiAdaptiveRow extends StatelessWidget {
  final List<Widget> children;
  final MainAxisAlignment mainAxisAlignment;
  final CrossAxisAlignment crossAxisAlignment;
  final double spacing;
  final double breakpoint;

  const FlexiAdaptiveRow({
    super.key,
    required this.children,
    this.mainAxisAlignment = MainAxisAlignment.start,
    this.crossAxisAlignment = CrossAxisAlignment.center,
    this.spacing = 8.0,
    this.breakpoint = 360.0,
  });

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.of(context).size.width;
    final isEnlarged = FlexiResponsive.isLargeFont(context);

    if (width < breakpoint || isEnlarged) {
      return Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: children.map((w) => Padding(
          padding: EdgeInsets.only(bottom: spacing),
          child: w,
        )).toList(),
      );
    }

    return Row(
      mainAxisAlignment: mainAxisAlignment,
      crossAxisAlignment: crossAxisAlignment,
      children: [
        for (int i = 0; i < children.length; i++) ...[
          if (i > 0) SizedBox(width: spacing),
          children[i],
        ],
      ],
    );
  }
}
