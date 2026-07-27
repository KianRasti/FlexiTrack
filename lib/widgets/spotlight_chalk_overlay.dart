import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/material.dart';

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
  final Widget? actionWidget;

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
    this.overlayColor = const Color(0x99000000),
    this.actionWidget,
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

        start = Offset(
          localBannerPos.dx + bannerSize.width - 36,
          localBannerPos.dy + bannerSize.height - 2,
        );

        end = Offset(
          computedRect.center.dx,
          computedRect.top + 2,
        );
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

        // 2. Sleek Floating Banner Card with Instructions (NO temp button!)
        Positioned(
          top: MediaQuery.of(context).padding.top + 10,
          left: 16,
          right: 16,
          child: Material(
            key: _bannerKey,
            elevation: 12,
            borderRadius: BorderRadius.circular(18),
            color: Colors.amber[900]?.withValues(alpha: 0.96) ?? Colors.amber,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Icon(Icons.stars_rounded, color: Colors.white, size: 22),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          widget.title,
                          style: const TextStyle(
                            fontWeight: FontWeight.bold,
                            color: Colors.white,
                            fontSize: 14.5,
                          ),
                        ),
                      ),
                      if (widget.onClose != null)
                        GestureDetector(
                          onTap: widget.onClose,
                          child: const Icon(Icons.close_rounded, color: Colors.white70, size: 20),
                        ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Text(
                    widget.description,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 12.5,
                      height: 1.35,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                  if (widget.actionWidget != null) ...[
                    const SizedBox(height: 10),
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

      // Draw starting chalk dot at bottom-right corner of Orange Banner Box
      canvas.drawCircle(arrowStart!, 4.5, Paint()..color = chalkColor);

      final path = Path();
      path.moveTo(arrowStart!.dx, arrowStart!.dy);

      final dyDistance = (arrowEnd!.dy - arrowStart!.dy).abs();
      final Offset controlPoint;
      if (dyDistance > 180) {
        final curveX = math.max(arrowStart!.dx, arrowEnd!.dx) + 45.0;
        controlPoint = Offset(
          curveX.clamp(0.0, size.width - 12.0),
          arrowStart!.dy + (dyDistance * 0.45),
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
