import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../utils/theme.dart';

/// FelixAnimations — Delightful, micro-animated widgets representing the
/// different cognitive and active stages of Felix (Idle, Thinking, Evaluating,
/// Building, and Message Delivery).
///
/// Designed to strictly follow Project Constitution guidelines:
/// - Isolated via [RepaintBoundary] to eliminate redundant parent rebuilds.
/// - Proper lifecycle disposal of all [AnimationController]s.
/// - Strict 8dp grid spacing and zero-overflow flexible layouts.

// ============================================================================
// 1. FELIX THINKING INDICATOR (In-chat typing/reasoning wave)
// ============================================================================

class FelixThinkingIndicator extends StatefulWidget {
  final AppThemeColors colors;
  final bool isDark;
  final String statusText;

  const FelixThinkingIndicator({
    super.key,
    required this.colors,
    required this.isDark,
    this.statusText = 'Felix is formulating response...',
  });

  @override
  State<FelixThinkingIndicator> createState() => _FelixThinkingIndicatorState();
}

class _FelixThinkingIndicatorState extends State<FelixThinkingIndicator>
    with TickerProviderStateMixin {
  late final AnimationController _pulseController;
  late final AnimationController _sparkleController;
  late final Animation<double> _pulseScale;
  late final Animation<double> _pulseGlow;
  late final Animation<double> _sparkleRotation;

  @override
  void initState() {
    super.initState();

    // Breathing pulse for avatar
    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1400),
    )..repeat(reverse: true);

    _pulseScale = Tween<double>(begin: 0.96, end: 1.06).animate(
      CurvedAnimation(parent: _pulseController, curve: Curves.easeInOut),
    );

    _pulseGlow = Tween<double>(begin: 3.0, end: 9.0).animate(
      CurvedAnimation(parent: _pulseController, curve: Curves.easeInOut),
    );

    // Subtle twinkling rotation for the sparkle icon
    _sparkleController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2200),
    )..repeat();

    _sparkleRotation = Tween<double>(begin: -0.15, end: 0.15).animate(
      CurvedAnimation(parent: _sparkleController, curve: Curves.easeInOut),
    );
  }

  @override
  void dispose() {
    _pulseController.dispose();
    _sparkleController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = widget.colors;
    final isDark = widget.isDark;

    return RepaintBoundary(
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        alignment: Alignment.centerLeft,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            // Animated Pulsing Avatar
            AnimatedBuilder(
              animation: _pulseController,
              builder: (context, child) {
                return Transform.scale(
                  scale: _pulseScale.value,
                  child: Container(
                    width: 26,
                    height: 26,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: LinearGradient(
                        colors: [colors.primary, colors.secondary],
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: colors.primary.withValues(alpha: 0.45),
                          blurRadius: _pulseGlow.value,
                          spreadRadius: 1,
                          offset: const Offset(0, 2),
                        ),
                      ],
                    ),
                    child: Center(
                      child: AnimatedBuilder(
                        animation: _sparkleController,
                        builder: (context, child) {
                          return Transform.rotate(
                            angle: _sparkleRotation.value,
                            child: const Icon(
                              Icons.auto_awesome,
                              color: Colors.white,
                              size: 14,
                            ),
                          );
                        },
                      ),
                    ),
                  ),
                );
              },
            ),
            const SizedBox(width: 8),

            // Speech Capsule Container
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              decoration: BoxDecoration(
                color: isDark ? colors.surfaceContainerLowest : Colors.white,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(
                  color: colors.primary.withValues(alpha: isDark ? 0.35 : 0.22),
                  width: 1.2,
                ),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: isDark ? 0.25 : 0.04),
                    blurRadius: 8,
                    offset: const Offset(0, 2),
                  ),
                ],
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  // Three smooth bouncing dots
                  FelixBouncingDots(color: colors.primary),
                  const SizedBox(width: 8),
                  Text(
                    widget.statusText,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w500,
                      color: isDark ? Colors.grey[300] : Colors.grey[700],
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ============================================================================
// 2. BOUNCING WAVE DOTS (3-dot staggered wave)
// ============================================================================

class FelixBouncingDots extends StatefulWidget {
  final Color color;
  final double size;

  const FelixBouncingDots({
    super.key,
    required this.color,
    this.size = 5.0,
  });

  @override
  State<FelixBouncingDots> createState() => _FelixBouncingDotsState();
}

class _FelixBouncingDotsState extends State<FelixBouncingDots>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1100),
    )..repeat();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return RepaintBoundary(
      child: AnimatedBuilder(
        animation: _controller,
        builder: (context, child) {
          return Row(
            mainAxisSize: MainAxisSize.min,
            children: List.generate(3, (index) {
              final delay = index * 0.2;
              final progress = (_controller.value - delay) % 1.0;
              final offsetY = math.sin(progress * math.pi * 2) * -3.0;

              return Padding(
                padding: EdgeInsets.symmetric(horizontal: widget.size * 0.25),
                child: Transform.translate(
                  offset: Offset(0, offsetY.clamp(-4.0, 0.0)),
                  child: Container(
                    width: widget.size,
                    height: widget.size,
                    decoration: BoxDecoration(
                      color: widget.color.withValues(
                        alpha: 0.5 + (0.5 * (1.0 - (offsetY.abs() / 4.0))),
                      ),
                      shape: BoxShape.circle,
                    ),
                  ),
                ),
              );
            }),
          );
        },
      ),
    );
  }
}

// ============================================================================
// 3. FELIX EVALUATING ORB (For Deep Analysis, Reports & System Building)
// ============================================================================

class FelixEvaluatingOrb extends StatefulWidget {
  final AppThemeColors colors;
  final bool isDark;
  final String title;
  final String? subtitle;
  final double orbSize;

  const FelixEvaluatingOrb({
    super.key,
    required this.colors,
    required this.isDark,
    required this.title,
    this.subtitle,
    this.orbSize = 64.0,
  });

  @override
  State<FelixEvaluatingOrb> createState() => _FelixEvaluatingOrbState();
}

class _FelixEvaluatingOrbState extends State<FelixEvaluatingOrb>
    with TickerProviderStateMixin {
  late final AnimationController _rippleController;
  late final AnimationController _rotateController;
  late final Animation<double> _rippleProgress;

  @override
  void initState() {
    super.initState();

    _rippleController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1800),
    )..repeat();

    _rippleProgress = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(parent: _rippleController, curve: Curves.easeOutCubic),
    );

    _rotateController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 4000),
    )..repeat();
  }

  @override
  void dispose() {
    _rippleController.dispose();
    _rotateController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = widget.colors;
    final isDark = widget.isDark;
    final size = widget.orbSize;

    return RepaintBoundary(
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // Glowing pulsing orb stack
            SizedBox(
              width: size * 1.5,
              height: size * 1.5,
              child: Stack(
                alignment: Alignment.center,
                children: [
                  // Outer ripple wave 1
                  AnimatedBuilder(
                    animation: _rippleController,
                    builder: (context, child) {
                      final waveScale = 1.0 + (_rippleProgress.value * 0.45);
                      final waveAlpha = (1.0 - _rippleProgress.value).clamp(0.0, 1.0) * 0.35;
                      return Transform.scale(
                        scale: waveScale,
                        child: Container(
                          width: size,
                          height: size,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            border: Border.all(
                              color: colors.primary.withValues(alpha: waveAlpha),
                              width: 2.0,
                            ),
                          ),
                        ),
                      );
                    },
                  ),

                  // Core Pulsing Gradient Sphere
                  Container(
                    width: size,
                    height: size,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: LinearGradient(
                        colors: [colors.primary, colors.secondary],
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: colors.primary.withValues(alpha: 0.4),
                          blurRadius: 18,
                          spreadRadius: 2,
                          offset: const Offset(0, 4),
                        ),
                      ],
                    ),
                    child: Center(
                      child: AnimatedBuilder(
                        animation: _rotateController,
                        builder: (context, child) {
                          return Transform.rotate(
                            angle: _rotateController.value * 2 * math.pi,
                            child: Icon(
                              Icons.auto_awesome,
                              size: size * 0.42,
                              color: Colors.white,
                            ),
                          );
                        },
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),

            // Title with Bouncing Dots
            Row(
              mainAxisSize: MainAxisSize.min,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Flexible(
                  child: Text(
                    widget.title,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 14.5,
                      fontWeight: FontWeight.w600,
                      color: isDark ? Colors.grey[200] : Colors.grey[800],
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                FelixBouncingDots(color: colors.primary, size: 4.5),
              ],
            ),

            if (widget.subtitle != null) ...[
              const SizedBox(height: 6),
              Text(
                widget.subtitle!,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 12,
                  color: isDark ? Colors.grey[400] : Colors.grey[600],
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

// ============================================================================
// 4. AMBIENT BREATHING AVATAR / FAB WRAPPER
// ============================================================================

class FelixAmbientPulse extends StatefulWidget {
  final Widget child;
  final Color glowColor;
  final double maxScale;
  final bool enabled;

  const FelixAmbientPulse({
    super.key,
    required this.child,
    required this.glowColor,
    this.maxScale = 1.05,
    this.enabled = true,
  });

  @override
  State<FelixAmbientPulse> createState() => _FelixAmbientPulseState();
}

class _FelixAmbientPulseState extends State<FelixAmbientPulse>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<double> _scaleAnimation;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2400),
    );

    _scaleAnimation = Tween<double>(begin: 1.0, end: widget.maxScale).animate(
      CurvedAnimation(parent: _controller, curve: Curves.easeInOut),
    );

    if (widget.enabled) {
      _controller.repeat(reverse: true);
    }
  }

  @override
  void didUpdateWidget(covariant FelixAmbientPulse oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.enabled != oldWidget.enabled) {
      if (widget.enabled) {
        _controller.repeat(reverse: true);
      } else {
        _controller.stop();
        _controller.reset();
      }
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.enabled) return widget.child;

    return RepaintBoundary(
      child: AnimatedBuilder(
        animation: _scaleAnimation,
        builder: (context, child) {
          return Transform.scale(
            scale: _scaleAnimation.value,
            child: widget.child,
          );
        },
      ),
    );
  }
}

// ============================================================================
// 5. MESSAGE ENTRANCE TRANSITION (Smooth organic slide & fade for chat)
// ============================================================================

class FelixMessageEntrance extends StatefulWidget {
  final Widget child;
  final Duration duration;

  const FelixMessageEntrance({
    super.key,
    required this.child,
    this.duration = const Duration(milliseconds: 320),
  });

  @override
  State<FelixMessageEntrance> createState() => _FelixMessageEntranceState();
}

class _FelixMessageEntranceState extends State<FelixMessageEntrance>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<double> _fadeAnimation;
  late final Animation<Offset> _slideAnimation;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: widget.duration,
    );

    _fadeAnimation = CurvedAnimation(
      parent: _controller,
      curve: Curves.easeOut,
    );

    _slideAnimation = Tween<Offset>(
      begin: const Offset(0.0, 0.08),
      end: Offset.zero,
    ).animate(CurvedAnimation(
      parent: _controller,
      curve: Curves.easeOutCubic,
    ));

    _controller.forward();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return FadeTransition(
      opacity: _fadeAnimation,
      child: SlideTransition(
        position: _slideAnimation,
        child: widget.child,
      ),
    );
  }
}

// ============================================================================
// 6. FELIX BUILDING DIALOG (Modal indicator when batch executing plans)
// ============================================================================

class FelixBuildingDialog extends StatelessWidget {
  final AppThemeColors colors;
  final bool isDark;
  final String title;
  final String message;

  const FelixBuildingDialog({
    super.key,
    required this.colors,
    required this.isDark,
    this.title = 'Felix is architecting...',
    this.message = 'Setting up trackers, categories & routines',
  });

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Card(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        elevation: 12,
        color: isDark ? colors.surfaceContainerLowest : Colors.white,
        child: Container(
          constraints: const BoxConstraints(maxWidth: 320),
          padding: const EdgeInsets.all(28.0),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              FelixEvaluatingOrb(
                colors: colors,
                isDark: isDark,
                title: title,
                subtitle: message,
                orbSize: 56,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
