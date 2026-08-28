import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/material.dart';

enum SpotlightBannerPosition { auto, top, bottom }

class SpotlightChalkOverlay extends StatefulWidget {
  final GlobalKey? targetKey;
  final Rect? targetRect;
  final double spotlightPadding;
  final double spotlightRadius;
  final String title;
  final String description;
  final VoidCallback? onClose;
  final Color chalkColor;
  final Color overlayColor;
  final Color? bannerColor;
  final Color? bannerTextColor;
  final IconData? bannerIcon;
  final String? stepBadge;
  final Widget? actionWidget;
  final SpotlightBannerPosition bannerPosition;

  const SpotlightChalkOverlay({
    Key? key,
    this.targetKey,
    this.targetRect,
    this.spotlightPadding = 8.0,
    this.spotlightRadius = 16.0,
    required this.title,
    required this.description,
    this.onClose,
    this.chalkColor = Colors.amberAccent,
    this.overlayColor = const Color(0x66000000),
    this.bannerColor,
    this.bannerTextColor,
    this.bannerIcon,
    this.stepBadge,
    this.actionWidget,
    this.bannerPosition = SpotlightBannerPosition.auto,
  }) : super(key: key);

  @override
  State<SpotlightChalkOverlay> createState() => _SpotlightChalkOverlayState();
}

class _SpotlightChalkOverlayState extends State<SpotlightChalkOverlay> {
  Rect? _computedTargetRect;
  Offset? _arrowStart;
  Offset? _arrowEnd;
  final GlobalKey _bannerKey = GlobalKey();

  Timer? _boundsTimer;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _calculateBounds());
    _boundsTimer = Timer.periodic(const Duration(milliseconds: 150), (_) {
      if (mounted) _calculateBounds();
    });
  }

  @override
  void dispose() {
    _boundsTimer?.cancel();
    super.dispose();
  }

  @override
  void didUpdateWidget(covariant SpotlightChalkOverlay oldWidget) {
    super.didUpdateWidget(oldWidget);
    WidgetsBinding.instance.addPostFrameCallback((_) => _calculateBounds());
  }

  void _calculateBounds() {
    if (!mounted) return;
    final overlayBox = context.findRenderObject() as RenderBox?;
    if (overlayBox == null || !overlayBox.hasSize) return;

    Rect? computedRect = widget.targetRect;

    if (widget.targetKey != null && widget.targetKey!.currentContext != null) {
      final renderBox = widget.targetKey!.currentContext!.findRenderObject() as RenderBox?;
      if (renderBox != null && renderBox.hasSize) {
        final globalPos = renderBox.localToGlobal(Offset.zero);
        final localPos = overlayBox.globalToLocal(globalPos);
        final size = renderBox.size;
        computedRect = Rect.fromLTWH(
          localPos.dx - widget.spotlightPadding,
          localPos.dy - widget.spotlightPadding,
          size.width + (widget.spotlightPadding * 2),
          size.height + (widget.spotlightPadding * 2),
        );
      }
    }

    Offset? start;
    Offset? end;

    if (_bannerKey.currentContext != null && computedRect != null) {
      final bannerBox = _bannerKey.currentContext!.findRenderObject() as RenderBox?;
      if (bannerBox != null && bannerBox.hasSize) {
        final globalBannerPos = bannerBox.localToGlobal(Offset.zero);
        final localBannerPos = overlayBox.globalToLocal(globalBannerPos);
        final bannerSize = bannerBox.size;

        final isBannerAbove = (localBannerPos.dy + (bannerSize.height / 2)) < computedRect.center.dy;

        if (isBannerAbove) {
          // Banner is above target -> arrow goes down from bottom of banner to top of target
          start = Offset(
            localBannerPos.dx + bannerSize.width - 40,
            localBannerPos.dy + bannerSize.height - 2,
          );
          end = Offset(
            computedRect.center.dx,
            computedRect.top + 2,
          );
        } else {
          // Banner is below target -> arrow goes up from top of banner to bottom of target
          start = Offset(
            localBannerPos.dx + bannerSize.width - 40,
            localBannerPos.dy + 2,
          );
          end = Offset(
            computedRect.center.dx,
            computedRect.bottom - 2,
          );
        }
      }
    }

    if (computedRect != _computedTargetRect || start != _arrowStart || end != _arrowEnd) {
      setState(() {
        _computedTargetRect = computedRect;
        _arrowStart = start;
        _arrowEnd = end;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final defaultBannerColor = widget.bannerColor ?? const Color(0xFF1E1E2C);
    final textCol = widget.bannerTextColor ?? Colors.white;

    final screenHeight = MediaQuery.of(context).size.height;
    final bool placeAtBottom;
    if (widget.bannerPosition == SpotlightBannerPosition.bottom) {
      placeAtBottom = true;
    } else if (widget.bannerPosition == SpotlightBannerPosition.top) {
      placeAtBottom = false;
    } else {
      // Auto: if computed target is in upper 48% of screen, place banner at bottom
      if (_computedTargetRect != null && _computedTargetRect!.top < (screenHeight * 0.48)) {
        placeAtBottom = true;
      } else {
        placeAtBottom = false;
      }
    }

    return Stack(
      children: [
        // 1. Spotlight Cutout Backdrop & Chalk Pointer Arrow
        Positioned.fill(
          child: IgnorePointer(
            ignoring: true,
            child: CustomPaint(
              painter: _SpotlightChalkPainter(
                spotlightRect: _computedTargetRect,
                spotlightRadius: widget.spotlightRadius,
                arrowStart: _arrowStart,
                arrowEnd: _arrowEnd,
                chalkColor: widget.chalkColor,
                overlayColor: widget.overlayColor,
              ),
            ),
          ),
        ),

        // 2. Sleek Floating Banner Card with Instructions
        Positioned(
          top: placeAtBottom ? null : (MediaQuery.of(context).padding.top + 10),
          bottom: placeAtBottom ? (MediaQuery.of(context).padding.bottom + 16) : null,
          left: 16,
          right: 16,
          child: Material(
            key: _bannerKey,
            elevation: 14,
            borderRadius: BorderRadius.circular(20),
            color: defaultBannerColor,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(20),
                border: Border.all(
                  color: widget.chalkColor.withValues(alpha: 0.35),
                  width: 1.5,
                ),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(widget.bannerIcon ?? Icons.stars_rounded, color: widget.chalkColor, size: 22),
                      const SizedBox(width: 8),
                      if (widget.stepBadge != null) ...[
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                          decoration: BoxDecoration(
                            color: widget.chalkColor.withValues(alpha: 0.2),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Text(
                            widget.stepBadge!,
                            style: TextStyle(
                              color: widget.chalkColor,
                              fontSize: 11,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                      ],
                      Expanded(
                        child: Text(
                          widget.title,
                          style: TextStyle(
                            fontWeight: FontWeight.bold,
                            color: textCol,
                            fontSize: 14.5,
                          ),
                        ),
                      ),
                      if (widget.onClose != null)
                        GestureDetector(
                          onTap: widget.onClose,
                          child: Container(
                            padding: const EdgeInsets.all(4),
                            decoration: const BoxDecoration(
                              color: Colors.black26,
                              shape: BoxShape.circle,
                            ),
                            child: Icon(Icons.close_rounded, color: textCol.withValues(alpha: 0.8), size: 18),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Text(
                    widget.description,
                    style: TextStyle(
                      fontSize: 12.5,
                      color: textCol.withValues(alpha: 0.9),
                      height: 1.35,
                    ),
                  ),
                  if (widget.actionWidget != null) ...[
                    const SizedBox(height: 12),
                    widget.actionWidget!,
                  ],
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _SpotlightChalkPainter extends CustomPainter {
  final Rect? spotlightRect;
  final double spotlightRadius;
  final Offset? arrowStart;
  final Offset? arrowEnd;
  final Color chalkColor;
  final Color overlayColor;

  _SpotlightChalkPainter({
    this.spotlightRect,
    required this.spotlightRadius,
    this.arrowStart,
    this.arrowEnd,
    required this.chalkColor,
    required this.overlayColor,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final backgroundPath = Path()..addRect(Rect.fromLTWH(0, 0, size.width, size.height));

    if (spotlightRect != null) {
      final cutoutPath = Path()
        ..addRRect(RRect.fromRectAndRadius(spotlightRect!, Radius.circular(spotlightRadius)));
      final combinedPath = Path.combine(PathOperation.difference, backgroundPath, cutoutPath);

      final overlayPaint = Paint()..color = overlayColor;
      canvas.drawPath(combinedPath, overlayPaint);

      // Glowing chalk border around spotlight aperture
      final borderPaint = Paint()
        ..color = chalkColor.withValues(alpha: 0.9)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.5;
      canvas.drawRRect(RRect.fromRectAndRadius(spotlightRect!, Radius.circular(spotlightRadius)), borderPaint);
    } else {
      final overlayPaint = Paint()..color = overlayColor;
      canvas.drawPath(backgroundPath, overlayPaint);
    }

    // Curved Chalk Pointer Line + Arrow Head
    if (arrowStart != null && arrowEnd != null) {
      final glowPaint = Paint()
        ..color = chalkColor.withValues(alpha: 0.35)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 6.0
        ..strokeCap = StrokeCap.round;

      final chalkPaint = Paint()
        ..color = chalkColor
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3.2
        ..strokeCap = StrokeCap.round;

      // Draw starting chalk dot
      canvas.drawCircle(arrowStart!, 4.5, Paint()..color = chalkColor);

      final path = Path();
      path.moveTo(arrowStart!.dx, arrowStart!.dy);

      final dyDistance = (arrowEnd!.dy - arrowStart!.dy).abs();
      final Offset controlPoint;
      if (dyDistance > 180) {
        final curveX = math.max(arrowStart!.dx, arrowEnd!.dx) + 45.0;
        controlPoint = Offset(
          curveX.clamp(0.0, size.width - 12.0),
          arrowStart!.dy + (arrowEnd!.dy > arrowStart!.dy ? (dyDistance * 0.45) : -(dyDistance * 0.45)),
        );
      } else {
        controlPoint = Offset(
          (arrowStart!.dx + arrowEnd!.dx) / 2 + 25,
          (arrowStart!.dy + arrowEnd!.dy) / 2,
        );
      }

      path.quadraticBezierTo(controlPoint.dx, controlPoint.dy, arrowEnd!.dx, arrowEnd!.dy);

      canvas.drawPath(path, glowPaint);
      canvas.drawPath(path, chalkPaint);

      final angle = math.atan2(arrowEnd!.dy - controlPoint.dy, arrowEnd!.dx - controlPoint.dx);
      final arrowSize = 14.0;
      final arrowPath = Path();
      arrowPath.moveTo(arrowEnd!.dx, arrowEnd!.dy);
      arrowPath.lineTo(
        arrowEnd!.dx - arrowSize * math.cos(angle - math.pi / 5.5),
        arrowEnd!.dy - arrowSize * math.sin(angle - math.pi / 5.5),
      );
      arrowPath.moveTo(arrowEnd!.dx, arrowEnd!.dy);
      arrowPath.lineTo(
        arrowEnd!.dx - arrowSize * math.cos(angle + math.pi / 5.5),
        arrowEnd!.dy - arrowSize * math.sin(angle + math.pi / 5.5),
      );

      canvas.drawPath(arrowPath, glowPaint);
      canvas.drawPath(arrowPath, chalkPaint);
    }
  }

  @override
  bool shouldRepaint(covariant _SpotlightChalkPainter oldDelegate) => true;
}
