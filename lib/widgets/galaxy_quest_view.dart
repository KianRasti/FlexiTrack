import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../utils/theme.dart';

class GalaxyQuestView extends StatefulWidget {
  final int streakDays;
  final String activeTheme;
  final VoidCallback? onTapSpaceship;
  final double? height;
  final bool isExpanded;

  const GalaxyQuestView({
    Key? key,
    required this.streakDays,
    required this.activeTheme,
    this.onTapSpaceship,
    this.height,
    this.isExpanded = false,
  }) : super(key: key);

  @override
  State<GalaxyQuestView> createState() => _GalaxyQuestViewState();
}

class _GalaxyQuestViewState extends State<GalaxyQuestView>
    with SingleTickerProviderStateMixin {
  late AnimationController _animController;
  late List<_Star> _stars;
  late List<_Asteroid> _asteroids;

  @override
  void initState() {
    super.initState();
    _animController = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 10),
    )..repeat();
    _generateCosmicSeed();
  }

  @override
  void didUpdateWidget(GalaxyQuestView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.streakDays != widget.streakDays ||
        oldWidget.activeTheme != widget.activeTheme) {
      _generateCosmicSeed();
    }
  }

  void _generateCosmicSeed() {
    final stage = widget.streakDays == 0 ? 1 : ((widget.streakDays - 1) ~/ 7) + 1;
    final rand = math.Random(stage * 1009 + widget.activeTheme.hashCode);
    final particleCount = 35 + rand.nextInt(35); // 35 to 70 particles
    _stars = List.generate(particleCount, (_) => _Star.generate(rand));
    _asteroids = List.generate(6, (_) => _Asteroid.generate(rand));
  }

  @override
  void dispose() {
    _animController.dispose();
    super.dispose();
  }

  String _getCharacterIcon(bool isBlossom) {
    if (isBlossom) return '🦋';
    return '🚀'; // Spaceship stays constant for space themes!
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final colors = Theme.of(context).extension<AppThemeColors>()!;
    final isBlossom = widget.activeTheme == 'blossom';

    final streak = widget.streakDays;
    final stage = streak == 0 ? 1 : ((streak - 1) ~/ 7) + 1;
    final daysInCurrentLevel = streak == 0 ? 0 : ((streak - 1) % 7) + 1;

    // Progress Ratio along the 7 waypoints (indices 0 to 6)
    final double progressRatio;
    if (streak == 0) {
      progressRatio = 0.0;
    } else {
      progressRatio = ((daysInCurrentLevel - 1) / 6.0).clamp(0.0, 1.0);
    }

    final characterIcon = _getCharacterIcon(isBlossom);

    // Dynamic Stage Header Labels (Subtle & Slick)
    final String levelLabel = isBlossom
        ? '🌸 Blossom Garden • Stage $stage'
        : '🚀 Galaxy Quest • Stage $stage';

    final String distanceLabel = isBlossom
        ? 'Bloomed: $daysInCurrentLevel/7 Flowers'
        : 'Unlocked: $daysInCurrentLevel/7 Planets';

    final String tooltipMsg = isBlossom
        ? 'Tap butterfly to view progress!'
        : 'Tap spaceship to view progress!';

    return AnimatedBuilder(
      animation: _animController,
      builder: (context, child) {
        return Container(
          height: widget.height ?? (widget.isExpanded ? 270.0 : 210.0),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(widget.isExpanded ? 24 : 20),
            border: widget.isExpanded
                ? null
                : Border.all(
                    color: Colors.white.withValues(alpha: isDark ? 0.35 : 0.65),
                    width: 2.0,
                  ),
            boxShadow: widget.isExpanded
                ? []
                : [
                    BoxShadow(
                      color: colors.primary.withValues(alpha: 0.2),
                      blurRadius: 14,
                      spreadRadius: 1,
                      offset: const Offset(0, 4),
                    ),
                  ],
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(widget.isExpanded ? 24 : 20),
            child: Stack(
              children: [
                // Custom Cosmic / Blossom Garden Painter
                CustomPaint(
                  size: Size.infinite,
                  painter: _GalaxyPainter(
                    animationValue: _animController.value,
                    streakDays: widget.streakDays,
                    activeTheme: widget.activeTheme,
                    isDark: isDark,
                    colors: colors,
                    stars: _stars,
                    asteroids: _asteroids,
                    progressRatio: progressRatio,
                    daysInCurrentLevel: daysInCurrentLevel,
                  ),
                ),

                // Interactive Character (Seamless Floating Butterfly 🦋 or Spaceship 🚀)
                Positioned.fill(
                  child: LayoutBuilder(
                    builder: (context, constraints) {
                      final startX = 38.0;
                      final endX = constraints.maxWidth - 52.0;
                      final charX = startX + (endX - startX) * progressRatio;

                      final double charY;
                      final double tiltAngle;

                      if (isBlossom) {
                        final flutterY = math.sin(_animController.value * math.pi * 6) * 3.0;
                        final flowerY = constraints.maxHeight - 65.0;
                        final arcAltitude = math.sin((progressRatio * math.pi).clamp(0.0, math.pi)) * 24.0;
                        charY = (flowerY - 26.0) - arcAltitude + flutterY;
                        tiltAngle = math.sin(progressRatio * math.pi * 2) * 0.12; // Flight tilt
                      } else {
                        // Spaceship hovers ABOVE planets cleanly so planets are never obscured!
                        final spaceFloatY = math.sin(_animController.value * math.pi * 3) * 3.5;
                        charY = (constraints.maxHeight / 2) - 48 + spaceFloatY;
                        tiltAngle = 0.0;
                      }

                      return Stack(
                        children: [
                          Positioned(
                            left: charX - 14,
                            top: charY,
                            child: GestureDetector(
                              onTap: widget.onTapSpaceship,
                              child: Tooltip(
                                message: tooltipMsg,
                                child: Transform.rotate(
                                  angle: tiltAngle,
                                  child: Text(
                                    characterIcon,
                                    style: TextStyle(
                                      fontSize: isBlossom ? 30 : 26, // Clean frameless emoji!
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ],
                      );
                    },
                  ),
                ),

                // Frameless & Distinct Info Badges Footer
                Positioned(
                  bottom: 12,
                  left: 14,
                  right: 14,
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                        decoration: BoxDecoration(
                          color: Colors.black.withValues(alpha: 0.28),
                          borderRadius: BorderRadius.circular(20),
                          border: Border.all(
                            color: Colors.white.withValues(alpha: 0.45),
                            width: 1.4,
                          ),
                        ),
                        child: Text(
                          levelLabel,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 11.5,
                            fontWeight: FontWeight.bold,
                            letterSpacing: 0.2,
                          ),
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                        decoration: BoxDecoration(
                          color: Colors.black.withValues(alpha: 0.28),
                          borderRadius: BorderRadius.circular(20),
                          border: Border.all(
                            color: Colors.white.withValues(alpha: 0.45),
                            width: 1.4,
                          ),
                        ),
                        child: Text(
                          distanceLabel,
                          style: TextStyle(
                            color: Colors.white.withValues(alpha: 0.95),
                            fontSize: 11.5,
                            fontWeight: FontWeight.bold,
                            letterSpacing: 0.2,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _Star {
  final double x; // 0.0 to 1.0
  final double y; // 0.0 to 1.0
  final double radius;
  final double opacity;

  _Star({required this.x, required this.y, required this.radius, required this.opacity});

  factory _Star.generate(math.Random rand) {
    return _Star(
      x: rand.nextDouble(),
      y: rand.nextDouble(),
      radius: 0.8 + rand.nextDouble() * 1.8,
      opacity: 0.3 + rand.nextDouble() * 0.7,
    );
  }
}

class _Asteroid {
  final double x;
  final double y;
  final double radius;

  _Asteroid({required this.x, required this.y, required this.radius});

  factory _Asteroid.generate(math.Random rand) {
    return _Asteroid(
      x: 0.1 + rand.nextDouble() * 0.8,
      y: 0.1 + rand.nextDouble() * 0.8,
      radius: 2.0 + rand.nextDouble() * 4.0,
    );
  }
}

class _GalaxyPainter extends CustomPainter {
  final double animationValue;
  final int streakDays;
  final String activeTheme;
  final bool isDark;
  final AppThemeColors colors;
  final List<_Star> stars;
  final List<_Asteroid> asteroids;
  final double progressRatio;
  final int daysInCurrentLevel;

  _GalaxyPainter({
    required this.animationValue,
    required this.streakDays,
    required this.activeTheme,
    required this.isDark,
    required this.colors,
    required this.stars,
    required this.asteroids,
    required this.progressRatio,
    required this.daysInCurrentLevel,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Rect.fromLTWH(0, 0, size.width, size.height);
    final isBlossom = activeTheme == 'blossom';
    final streak = streakDays;
    final stage = streak == 0 ? 1 : ((streak - 1) ~/ 7) + 1;

    // 1. Expanded 10-Sky / Galaxy Spectrum Palettes
    Gradient bgGradient;
    if (isBlossom) {
      final skyPalettes = [
        [const Color(0xFFFFF0F5), const Color(0xFFFFD1DC), const Color(0xFFFFB7C5)], // 0. Soft Pink
        [const Color(0xFFF3E5F5), const Color(0xFFE1BEE7), const Color(0xFFCE93D8)], // 1. Lavender Lilac
        [const Color(0xFFFBE9E7), const Color(0xFFFFCCBC), const Color(0xFFFFAB91)], // 2. Sunset Peach
        [const Color(0xFFEDE7F6), const Color(0xFFD1C4E9), const Color(0xFFB39DDB)], // 3. Twilight Purple
        [const Color(0xFFE0F7FA), const Color(0xFFB2EBF2), const Color(0xFF80DEEA)], // 4. Celestial Cyan
        [const Color(0xFF2C1320), const Color(0xFF5C243C), const Color(0xFF8B3A62)], // 5. Midnight Rose
        [const Color(0xFFE8EAF6), const Color(0xFFC5CAE9), const Color(0xFF9FA8DA)], // 6. Twilight Indigo
        [const Color(0xFFE0F2F1), const Color(0xFFB2DFDB), const Color(0xFF80CBC4)], // 7. Emerald Mint
        [const Color(0xFFFFFDE7), const Color(0xFFFFF59D), const Color(0xFFFFE082)], // 8. Honey Gold
        [const Color(0xFFFCE4EC), const Color(0xFFF8BBD0), const Color(0xFFF48FB1)], // 9. Warm Berry
      ];

      int skyIndex = (stage - 1) % skyPalettes.length;
      if (stage > 1 && skyIndex == ((stage - 2) % skyPalettes.length)) {
        skyIndex = (skyIndex + 1) % skyPalettes.length;
      }

      bgGradient = LinearGradient(
        colors: skyPalettes[skyIndex],
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
      );
    } else {
      // Both Light Theme AND Dark Theme share the EXACT SAME Galaxy Quest deep space canvas!
      final darkPalettes = [
        [const Color(0xFF090A0F), const Color(0xFF131828), const Color(0xFF1C233D)], // 0. Obsidian Midnight
        [const Color(0xFF0F051D), const Color(0xFF291147), const Color(0xFF4A154B)], // 1. Cyber Violet
        [const Color(0xFF04151F), const Color(0xFF183A37), const Color(0xFF005F73)], // 2. Deep Cyan Abyss
        [const Color(0xFF1A090D), const Color(0xFF38151E), const Color(0xFF5A1827)], // 3. Crimson Nebula
        [const Color(0xFF031A14), const Color(0xFF0D3B2E), const Color(0xFF1B5E4B)], // 4. Emerald Deep Space
        [const Color(0xFF191204), const Color(0xFF3D2C0A), const Color(0xFF5E4511)], // 5. Solar Gold Night
        [const Color(0xFF080E29), const Color(0xFF1B1B47), const Color(0xFF2A1B54)], // 6. Hyperdrive Indigo
        [const Color(0xFF051C2C), const Color(0xFF183C50), const Color(0xFF2C5364)], // 7. Starlight Aurora
        [const Color(0xFF23001E), const Color(0xFF400030), const Color(0xFF5A0033)], // 8. Royal Magenta Void
        [const Color(0xFF0D0D15), const Color(0xFF1D1D2B), const Color(0xFF2E2E42)], // 9. Quantum Charcoal
      ];

      int darkIndex = (stage - 1) % darkPalettes.length;
      if (stage > 1 && darkIndex == ((stage - 2) % darkPalettes.length)) {
        darkIndex = (darkIndex + 1) % darkPalettes.length;
      }

      final orientations = [
        [Alignment.topLeft, Alignment.bottomRight],
        [Alignment.topCenter, Alignment.bottomCenter],
        [Alignment.bottomLeft, Alignment.topRight],
        [Alignment.centerLeft, Alignment.centerRight],
      ];
      final currentAlign = orientations[(stage - 1) % orientations.length];

      bgGradient = LinearGradient(
        colors: darkPalettes[darkIndex],
        begin: currentAlign[0],
        end: currentAlign[1],
      );
    }

    final paintBg = Paint()..shader = bgGradient.createShader(rect);
    canvas.drawRect(rect, paintBg);

    // 2. Dynamic Nebulae Glow
    final nebulaPaint = Paint()
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 35);

    if (isBlossom) {
      nebulaPaint.color = const Color(0xFFFF69B4).withValues(alpha: 0.25);
      canvas.drawCircle(Offset(size.width * 0.3, size.height * 0.3), 65, nebulaPaint);
      nebulaPaint.color = const Color(0xFFFFB7C5).withValues(alpha: 0.35);
      canvas.drawCircle(Offset(size.width * 0.8, size.height * 0.5), 80, nebulaPaint);
    } else {
      final nebulaColors = [Colors.purpleAccent, Colors.cyanAccent, Colors.amberAccent, Colors.pinkAccent];
      final currentNebulaColor = nebulaColors[(stage - 1) % nebulaColors.length];
      nebulaPaint.color = colors.primary.withValues(alpha: 0.3);
      canvas.drawCircle(Offset(size.width * 0.3, size.height * 0.4), 60, nebulaPaint);
      nebulaPaint.color = currentNebulaColor.withValues(alpha: 0.25);
      canvas.drawCircle(Offset(size.width * 0.7, size.height * 0.5), 70, nebulaPaint);
    }

    // 3. Render Stars / Pollen Particles
    final starPaint = Paint()..style = PaintingStyle.fill;
    for (var i = 0; i < stars.length; i++) {
      final star = stars[i];
      final twinkle = math.sin((animationValue * math.pi * 2) + (i * 0.5));
      final opacity = (star.opacity + (twinkle * 0.25)).clamp(0.1, 1.0);

      if (isBlossom) {
        starPaint.color = const Color(0xFFFF1493).withValues(alpha: opacity * 0.65);
      } else {
        starPaint.color = Colors.white.withValues(alpha: opacity);
      }

      final offset = Offset(star.x * size.width, star.y * size.height * (isBlossom ? 0.6 : 1.0));
      canvas.drawCircle(offset, star.radius, starPaint);
    }

    // 4. Render Dynamic Elements (7 Botanical Flowers for Blossom, 7 Celestial Spheres for Space)
    if (isBlossom) {
      _drawDynamicGardenFloor(canvas, size, stage, daysInCurrentLevel);
    } else {
      _drawDynamicSpacePlanets(canvas, size, stage, daysInCurrentLevel);
    }
  }

  // Draw 7-Day Unlocked Pure Celestial Spheres
  void _drawDynamicSpacePlanets(Canvas canvas, Size size, int stage, int daysInCurrentLevel) {
    final startX = 38.0;
    final endX = size.width - 52.0;
    final stepX = (endX - startX) / 6.0;
    final basePlanetY = (size.height / 2) + 6.0;

    // Palette of procedurally generated celestial sphere color schemes
    final planetTypes = [
      [const Color(0xFF00E5FF), const Color(0xFF00838F)], // 0. Ice Cyan Sphere
      [const Color(0xFFFF5252), const Color(0xFFB71C1C)], // 1. Volcanic Crimson Sphere
      [const Color(0xFF7C4DFF), const Color(0xFF311B92)], // 2. Plasma Violet Sphere
      [const Color(0xFFFFD700), const Color(0xFFF57F17)], // 3. Golden Solar Sun
      [const Color(0xFF69F0AE), const Color(0xFF1B5E20)], // 4. Emerald Alien Sphere
      [const Color(0xFF448AFF), const Color(0xFF0D47A1)], // 5. Terrestrial Ocean Sphere
      [const Color(0xFFFF4081), const Color(0xFF880E4F)], // 6. Cosmic Magenta Gas Giant
    ];

    int prevStructuralType = -1;

    for (int day = 0; day < 7; day++) {
      final dayNum = day + 1; // 1 to 7
      final posX = startX + (day * stepX);
      final planetSeed = day * 2017 + stage * 997;
      final planetRand = math.Random(planetSeed);

      // Structural Planet Type & Harmonized Size Range (radius 11.5 to 14.5 px!)
      int structuralType = (day + stage) % 7;
      if (day > 0 && structuralType == prevStructuralType) {
        structuralType = (structuralType + 1) % 7;
      }
      prevStructuralType = structuralType;

      final radius = 11.5 + (planetRand.nextDouble() * 3.0);
      final verticalOffset = (planetRand.nextDouble() - 0.5) * 6.0;
      final planetY = basePlanetY + verticalOffset;

      final planetColors = planetTypes[structuralType % planetTypes.length];

      if (streakDays == 0) {
        // Locked Future Planet Silhouette
        _drawLockedPlanet(canvas, Offset(posX, planetY), radius);
      } else if (dayNum < daysInCurrentLevel) {
        // Fully Unlocked Past Planet
        _drawSinglePlanet(canvas, Offset(posX, planetY), radius, structuralType, planetColors, 1.0, planetRand);
      } else if (dayNum == daysInCurrentLevel) {
        // Active Current Unlocked Planet (Glowing Aura)
        _drawSinglePlanet(canvas, Offset(posX, planetY), radius + 1.5, structuralType, planetColors, 1.4, planetRand);
      } else {
        // Locked Future Planet Silhouette
        _drawLockedPlanet(canvas, Offset(posX, planetY), radius);
      }
    }
  }

  void _drawLockedPlanet(Canvas canvas, Offset center, double radius) {
    final planetPaint = Paint()
      ..color = Colors.white.withValues(alpha: 0.12)
      ..style = PaintingStyle.fill;
    canvas.drawCircle(center, radius * 0.85, planetPaint);

    final outlinePaint = Paint()
      ..color = Colors.white.withValues(alpha: 0.2)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.0;
    canvas.drawCircle(center, radius * 0.85, outlinePaint);
  }

  // Helper method to draw pure, elegant celestial 3D spheres
  void _drawSinglePlanet(Canvas canvas, Offset center, double radius, int structuralType, List<Color> colors, double glowIntensity, math.Random rand) {
    // 1. Multi-Layer Atmosphere Soft Blur Glow
    final glowPaint = Paint()
      ..color = colors[0].withValues(alpha: (0.3 * glowIntensity).clamp(0.1, 0.6))
      ..maskFilter = MaskFilter.blur(BlurStyle.normal, 5 * glowIntensity);
    canvas.drawCircle(center, radius + 3.5, glowPaint);

    // 2. Tilted 3D Rings Back Pass (Gas Giants only)
    final isGasGiant = (structuralType % 7 == 6 || structuralType % 7 == 0);
    if (isGasGiant) {
      final ringBackPaint = Paint()
        ..color = colors[0].withValues(alpha: 0.4)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.6;
      final ringRect = Rect.fromCenter(center: center, width: radius * 2.6, height: radius * 0.7);
      canvas.drawArc(ringRect, math.pi, math.pi, false, ringBackPaint);
    }

    // 3. Pure 3D Specular Celestial Sphere Gradient Base
    final planetGradient = RadialGradient(
      colors: [colors[0], colors[1]],
      center: const Alignment(-0.35, -0.35),
      radius: 0.95,
    );
    final planetPaint = Paint()..shader = planetGradient.createShader(Rect.fromCircle(center: center, radius: radius));
    canvas.drawCircle(center, radius, planetPaint);

    // 4. Pure Surface Shading
    switch (structuralType % 7) {
      case 0:
      case 6: // Gas Giant Front Ring Pass for 3D Depth
        final ringFrontPaint = Paint()
          ..color = colors[0].withValues(alpha: 0.7)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.8;
        final ringRect = Rect.fromCenter(center: center, width: radius * 2.6, height: radius * 0.7);
        canvas.drawArc(ringRect, 0, math.pi, false, ringFrontPaint);
        break;

      case 1: // Cratered Moon - Soft Shaded Impressions
        final craterPaint = Paint()..color = colors[1].withValues(alpha: 0.3);
        canvas.drawCircle(center + Offset(-radius * 0.28, -radius * 0.22), radius * 0.22, craterPaint);
        canvas.drawCircle(center + Offset(radius * 0.25, radius * 0.28), radius * 0.16, craterPaint);
        break;

      case 2: // Radiant Solar Star / Sun Corona Glow
        final sunCorona = Paint()
          ..color = Colors.amberAccent.withValues(alpha: 0.35)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4);
        canvas.drawCircle(center, radius + 2.5, sunCorona);
        break;

      case 3: // Pure Luminous Sphere with High-Gloss Highlight Core
        final highlightPaint = Paint()
          ..color = Colors.white.withValues(alpha: 0.4);
        canvas.drawCircle(center + Offset(-radius * 0.35, -radius * 0.35), radius * 0.25, highlightPaint);
        break;

      case 4: // Lava Core Sphere - Soft Magma Glow
        final magmaGlow = Paint()
          ..color = Colors.orangeAccent.withValues(alpha: 0.3)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 3);
        canvas.drawCircle(center, radius * 0.5, magmaGlow);
        break;

      case 5: // Ice Crystal Sphere - Soft Polar Ice Halo
        final iceCap = Paint()..color = Colors.white.withValues(alpha: 0.35);
        canvas.drawCircle(center + Offset(0, -radius * 0.45), radius * 0.45, iceCap);
        break;
    }
  }

  // Draw 7-Day Blooming Botanical Flowers (ZERO Butterfly Shadow!) & Raised Garden Floor
  void _drawDynamicGardenFloor(Canvas canvas, Size size, int stage, int daysInCurrentLevel) {
    final floorRand = math.Random(stage * 997);

    // 8 Distinct Grass & Meadow Color Gradient Pairs
    final grassPalettes = [
      [const Color(0xFF81C784), const Color(0xFF388E3C)], // 0. Fresh Meadow
      [const Color(0xFF66BB6A), const Color(0xFF2E7D32)], // 1. Deep Emerald
      [const Color(0xFFAED581), const Color(0xFF558B2F)], // 2. Golden Moss
      [const Color(0xFFB2DFDB), const Color(0xFF00796B)], // 3. Mint Meadow
      [const Color(0xFFD4E157), const Color(0xFF689F38)], // 4. Autumn Sage
      [const Color(0xFFC0CA33), const Color(0xFF33691E)], // 5. Spring Lime
      [const Color(0xFF4CAF50), const Color(0xFF1B5E20)], // 6. Pine Forest
      [const Color(0xFFC8E6C9), const Color(0xFF43A047)], // 7. Pastel Moss
    ];

    int grassIndex = (stage - 1) % grassPalettes.length;
    if (stage > 1 && grassIndex == ((stage - 2) % grassPalettes.length)) {
      grassIndex = (grassIndex + 1) % grassPalettes.length;
    }
    final selectedGrass = grassPalettes[grassIndex];

    // Raised Dynamic Grass Hills Floor with Bezier Contours
    final floorHeight = size.height - 65.0;
    final h1 = floorRand.nextDouble() * 12;
    final h2 = floorRand.nextDouble() * 12;

    final grassPath = Path()
      ..moveTo(0, floorHeight)
      ..quadraticBezierTo(size.width * 0.25, floorHeight - 12 + h1, size.width * 0.5, floorHeight - 4)
      ..quadraticBezierTo(size.width * 0.75, floorHeight + 6 - h2, size.width, floorHeight - 6)
      ..lineTo(size.width, size.height)
      ..lineTo(0, size.height)
      ..close();

    final grassGradient = LinearGradient(
      colors: selectedGrass,
      begin: Alignment.topCenter,
      end: Alignment.bottomCenter,
    );

    final grassPaint = Paint()..shader = grassGradient.createShader(Rect.fromLTWH(0, floorHeight - 15, size.width, 80));
    canvas.drawPath(grassPath, grassPaint);

    // 7 Flower Positions along the Raised Path
    final startX = 38.0;
    final endX = size.width - 52.0;
    final stepX = (endX - startX) / 6.0;
    final baseFlowerY = floorHeight - 10.0;

    // Palette of 12 distinct procedural floral colors
    final petalColors = [
      const Color(0xFFFF69B4), // Hot Pink
      const Color(0xFFFFB7C5), // Soft Pink
      const Color(0xFFCE93D8), // Lavender Purple
      const Color(0xFFAB47BC), // Deep Violet
      const Color(0xFFFFAB91), // Sunset Peach
      const Color(0xFFFF7043), // Coral
      const Color(0xFFE91E63), // Rose Red
      const Color(0xFFFF3366), // Lotus White
      const Color(0xFFFFD700), // Golden Sunshine
      const Color(0xFF80DEEA), // Sky Blue Lotus
      const Color(0xFFA5D6A7), // Mint Floral
      const Color(0xFFD81B60), // Magenta
    ];

    int prevColorIndex = -1;
    int prevTypeIndex = -1;

    for (int day = 0; day < 7; day++) {
      final dayNum = day + 1; // 1 to 7
      final posX = startX + (day * stepX);
      final flowerSeed = day * 1337 + stage * 77;
      final flowerRand = math.Random(flowerSeed);

      int typeIndex = flowerRand.nextInt(5);
      int colorIndex = flowerRand.nextInt(petalColors.length);

      if (day > 0) {
        if (typeIndex == prevTypeIndex) typeIndex = (typeIndex + 1) % 5;
        if (colorIndex == prevColorIndex) colorIndex = (colorIndex + 1) % petalColors.length;
      }
      prevTypeIndex = typeIndex;
      prevColorIndex = colorIndex;

      // Waypoint 7 (Day 7) is a Royal Golden Bloom 🌸✨
      final petalColor = (day == 6) ? const Color(0xFFFFD700) : petalColors[colorIndex];
      final petalRingRadius = 12.0 + (flowerRand.nextDouble() * 3.0);
      final stemHeight = 22.0 + (flowerRand.nextDouble() * 4.0);
      final flowerY = baseFlowerY - (stemHeight - 22.0);

      if (streakDays > 0 && dayNum <= daysInCurrentLevel) {
        // Bloomed Flower for Unlocked & Active Days!
        final leafSide = (day % 2 == 0) ? 1 : -1;
        final stemPath = Path()
          ..moveTo(posX, flowerY)
          ..quadraticBezierTo(posX + (leafSide * 2.5), flowerY + (stemHeight * 0.5), posX, flowerY + stemHeight);

        final stemPaint = Paint()
          ..color = const Color(0xFF2E7D32)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3.0;
        canvas.drawPath(stemPath, stemPaint);

        // Organic Leaf Pair
        final leafPaint = Paint()..color = const Color(0xFF388E3C);
        canvas.drawOval(
          Rect.fromCenter(center: Offset(posX + (5.0 * leafSide), flowerY + (stemHeight * 0.55)), width: 7.5, height: 4),
          leafPaint,
        );

        // Draw Botanical Flower
        _drawSingleFlower(canvas, Offset(posX, flowerY), petalRingRadius, typeIndex, petalColor, animationValue, flowerRand);
      } else {
        // Sleeping Unbloomed Flower Bud for Future Days / Day 0
        final stemPaint = Paint()
          ..color = const Color(0xFF388E3C)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.2;
        canvas.drawLine(Offset(posX, baseFlowerY + 6), Offset(posX, baseFlowerY + 22), stemPaint);

        final budPaint = Paint()..color = const Color(0xFF81C784);
        canvas.drawCircle(Offset(posX, baseFlowerY + 4), 4.0, budPaint);
      }
    }
  }

  // Helper method to draw 5 distinct, botanical structural flower types
  void _drawSingleFlower(Canvas canvas, Offset center, double ringRadius, int typeIndex, Color petalColor, double animValue, math.Random rand) {
    final petalPaint = Paint()..color = petalColor;

    switch (typeIndex % 5) {
      case 0: // Classic Bloom (5 heart-shaped gradient petals)
        final petalCount = 5;
        final innerColor = Color.lerp(petalColor, Colors.white, 0.45)!;
        for (int p = 0; p < petalCount; p++) {
          final angle = (p * 2 * math.pi / petalCount) + (animValue * math.pi * 0.08);
          final px = center.dx + math.cos(angle) * (ringRadius * 0.75);
          final py = center.dy + math.sin(angle) * (ringRadius * 0.75);

          final petalGradient = RadialGradient(
            colors: [innerColor, petalColor],
            radius: 0.8,
          );
          final pPaint = Paint()..shader = petalGradient.createShader(Rect.fromCircle(center: Offset(px, py), radius: ringRadius * 0.6));
          canvas.drawCircle(Offset(px, py), ringRadius * 0.55, pPaint);
        }
        // Golden Center Disk & Filament Tips
        canvas.drawCircle(center, ringRadius * 0.35, Paint()..color = const Color(0xFFFFD700));
        break;

      case 1: // Star Lotus (Translucent layered pointed petals)
        final petalCount = 8;
        for (int p = 0; p < petalCount; p++) {
          final angle = (p * 2 * math.pi / petalCount) + (animValue * math.pi * 0.05);
          final px = center.dx + math.cos(angle) * (ringRadius * 0.85);
          final py = center.dy + math.sin(angle) * (ringRadius * 0.85);
          canvas.drawCircle(Offset(px, py), ringRadius * 0.45, petalPaint);
        }
        canvas.drawCircle(center, ringRadius * 0.4, Paint()..color = Colors.amberAccent);
        break;

      case 2: // Double-Layered Rose (Concentric petal rings with shading)
        final outerPaint = Paint()..color = petalColor;
        final innerPaint = Paint()..color = Color.lerp(petalColor, Colors.white, 0.35)!;

        for (int p = 0; p < 6; p++) {
          final angle = (p * 2 * math.pi / 6) + (animValue * math.pi * 0.06);
          final px = center.dx + math.cos(angle) * (ringRadius * 0.8);
          final py = center.dy + math.sin(angle) * (ringRadius * 0.8);
          canvas.drawCircle(Offset(px, py), ringRadius * 0.48, outerPaint);
        }
        for (int p = 0; p < 4; p++) {
          final angle = (p * 2 * math.pi / 4) - (animValue * math.pi * 0.06);
          final px = center.dx + math.cos(angle) * (ringRadius * 0.4);
          final py = center.dy + math.sin(angle) * (ringRadius * 0.4);
          canvas.drawCircle(Offset(px, py), ringRadius * 0.35, innerPaint);
        }
        canvas.drawCircle(center, ringRadius * 0.3, Paint()..color = const Color(0xFFFFD700));
        break;

      case 3: // Wild Daisy / Sunflower (10 smooth radial petals around golden center)
        final petalCount = 10;
        final daisyPetal = Paint()..color = petalColor;
        for (int p = 0; p < petalCount; p++) {
          final angle = (p * 2 * math.pi / petalCount);
          final px = center.dx + math.cos(angle) * (ringRadius * 0.8);
          final py = center.dy + math.sin(angle) * (ringRadius * 0.8);
          canvas.drawCircle(Offset(px, py), ringRadius * 0.38, daisyPetal);
        }
        canvas.drawCircle(center, ringRadius * 0.5, Paint()..color = const Color(0xFFFF8F00));
        canvas.drawCircle(center, ringRadius * 0.3, Paint()..color = const Color(0xFFFFD700));
        break;

      case 4: // Tulip / Bell Blossom (Curved cup petals)
        canvas.drawCircle(center + Offset(-ringRadius * 0.35, 0), ringRadius * 0.55, petalPaint);
        canvas.drawCircle(center + Offset(ringRadius * 0.35, 0), ringRadius * 0.55, petalPaint);
        canvas.drawCircle(center + Offset(0, -ringRadius * 0.25), ringRadius * 0.5, Paint()..color = Color.lerp(petalColor, Colors.white, 0.25)!);
        canvas.drawCircle(center, ringRadius * 0.32, Paint()..color = const Color(0xFFFFD700));
        break;
    }
  }

  @override
  bool shouldRepaint(covariant _GalaxyPainter oldDelegate) => true;
}
