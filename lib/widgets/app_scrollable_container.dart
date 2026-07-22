import 'package:flutter/material.dart';
import '../utils/theme.dart';

/// A reusable wrapper that renders horizontal scroll views with a visible, styled scrollbar.
class AppHorizontalScrollView extends StatefulWidget {
  final Widget child;
  final EdgeInsetsGeometry? padding;

  const AppHorizontalScrollView({
    Key? key,
    required this.child,
    this.padding,
  }) : super(key: key);

  @override
  State<AppHorizontalScrollView> createState() => _AppHorizontalScrollViewState();
}

class _AppHorizontalScrollViewState extends State<AppHorizontalScrollView> {
  late final ScrollController _scrollController;

  @override
  void initState() {
    super.initState();
    _scrollController = ScrollController();
  }

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).extension<AppThemeColors>()!;

    return RawScrollbar(
      controller: _scrollController,
      thumbVisibility: true,
      trackVisibility: false,
      thickness: 4.0,
      radius: const Radius.circular(8),
      padding: const EdgeInsets.only(bottom: 0),
      thumbColor: colors.primary.withValues(alpha: 0.55),
      child: SingleChildScrollView(
        controller: _scrollController,
        scrollDirection: Axis.horizontal,
        padding: widget.padding ?? const EdgeInsets.only(bottom: 8),
        child: widget.child,
      ),
    );
  }
}
