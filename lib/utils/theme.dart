import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

class LightTheme {
  static const Color primary = Color(0xFF0050D4);
  static const Color secondary = Color(0xFF702AE1);
  static const Color tertiary = Color(0xFF815100);
  static const Color error = Color(0xFFB31B25);
  static const Color background = Color(0xFFF5F7F9);
  static const Color surfaceContainerLow = Color(0xFFEEF1F3);
  static const Color surfaceContainerLowest = Color(0xFFFFFFFF);
  static const Color onSurface = Color(0xFF2C2F31);
  static const Color onSurfaceVariant = Color(0xFF595C5E);
  static const Color onPrimary = Colors.white;

  static List<BoxShadow> get ambientShadow => const [
        BoxShadow(
          color: Color.fromRGBO(0, 80, 212, 0.08),
          blurRadius: 32,
          offset: Offset(0, 12),
        ),
      ];
}

class DarkTheme {
  static const Color primary = Color(0xFF2563EB);
  static const Color secondary = Color(0xFF702AE1);
  static const Color tertiary = Color(0xFF815100);
  static const Color error = Color(0xFFB31B25);
  static const Color background = Color(0xFF0F172A);
  static const Color surfaceContainerLow = Color(0xFF1E293B);
  static const Color surfaceContainerLowest = Color(0xFF1E293B);
  static const Color onSurface = Color(0xFFF8FAFC);
  static const Color onSurfaceVariant = Color(0xFF94A3B8);
  static const Color onPrimary = Colors.white;

  static List<BoxShadow> get ambientShadow => [];
}

class BlossomTheme {
  static const Color primary = Color(0xFFFF528E); // Hot cherry blossom pink
  static const Color secondary = Color(0xFFFF85A7); // Soft pink
  static const Color tertiary = Color(0xFFFFC2D1); // Light blush pink
  static const Color error = Color(0xFFD32F2F);
  static const Color background = Color(0xFFFFF0F3); // Pale pastel pink background
  static const Color surfaceContainerLow = Color(0xFFFFECEF); // Mid pink border/field background
  static const Color surfaceContainerLowest = Color(0xFFFFFFFF); // Pure white card surface
  static const Color onSurface = Color(0xFF4A1525); // Deep plum/maroon text for high contrast
  static const Color onSurfaceVariant = Color(0xFF8C5C6A); // Faded plum
  static const Color onPrimary = Colors.white;

  static List<BoxShadow> get ambientShadow => const [
        BoxShadow(
          color: Color.fromRGBO(255, 82, 142, 0.08),
          blurRadius: 32,
          offset: Offset(0, 12),
        ),
      ];
}

class AppThemeColors extends ThemeExtension<AppThemeColors> {
  final Color primary;
  final Color secondary;
  final Color tertiary;
  final Color error;
  final Color background;
  final Color surfaceContainerLow;
  final Color surfaceContainerLowest;
  final Color onSurface;
  final Color onSurfaceVariant;
  final Color onPrimary;
  final List<BoxShadow> ambientShadow;

  const AppThemeColors({
    required this.primary,
    required this.secondary,
    required this.tertiary,
    required this.error,
    required this.background,
    required this.surfaceContainerLow,
    required this.surfaceContainerLowest,
    required this.onSurface,
    required this.onSurfaceVariant,
    required this.onPrimary,
    required this.ambientShadow,
  });

  @override
  AppThemeColors copyWith({
    Color? primary,
    Color? secondary,
    Color? tertiary,
    Color? error,
    Color? background,
    Color? surfaceContainerLow,
    Color? surfaceContainerLowest,
    Color? onSurface,
    Color? onSurfaceVariant,
    Color? onPrimary,
    List<BoxShadow>? ambientShadow,
  }) {
    return AppThemeColors(
      primary: primary ?? this.primary,
      secondary: secondary ?? this.secondary,
      tertiary: tertiary ?? this.tertiary,
      error: error ?? this.error,
      background: background ?? this.background,
      surfaceContainerLow: surfaceContainerLow ?? this.surfaceContainerLow,
      surfaceContainerLowest: surfaceContainerLowest ?? this.surfaceContainerLowest,
      onSurface: onSurface ?? this.onSurface,
      onSurfaceVariant: onSurfaceVariant ?? this.onSurfaceVariant,
      onPrimary: onPrimary ?? this.onPrimary,
      ambientShadow: ambientShadow ?? this.ambientShadow,
    );
  }

  @override
  AppThemeColors lerp(ThemeExtension<AppThemeColors>? other, double t) {
    if (other is! AppThemeColors) {
      return this;
    }
    return AppThemeColors(
      primary: Color.lerp(primary, other.primary, t)!,
      secondary: Color.lerp(secondary, other.secondary, t)!,
      tertiary: Color.lerp(tertiary, other.tertiary, t)!,
      error: Color.lerp(error, other.error, t)!,
      background: Color.lerp(background, other.background, t)!,
      surfaceContainerLow: Color.lerp(surfaceContainerLow, other.surfaceContainerLow, t)!,
      surfaceContainerLowest: Color.lerp(surfaceContainerLowest, other.surfaceContainerLowest, t)!,
      onSurface: Color.lerp(onSurface, other.onSurface, t)!,
      onSurfaceVariant: Color.lerp(onSurfaceVariant, other.onSurfaceVariant, t)!,
      onPrimary: Color.lerp(onPrimary, other.onPrimary, t)!,
      ambientShadow: t < 0.5 ? ambientShadow : other.ambientShadow,
    );
  }
}

class AppTheme {
  static final AppThemeColors _lightColors = AppThemeColors(
    primary: LightTheme.primary,
    secondary: LightTheme.secondary,
    tertiary: LightTheme.tertiary,
    error: LightTheme.error,
    background: LightTheme.background,
    surfaceContainerLow: LightTheme.surfaceContainerLow,
    surfaceContainerLowest: LightTheme.surfaceContainerLowest,
    onSurface: LightTheme.onSurface,
    onSurfaceVariant: LightTheme.onSurfaceVariant,
    onPrimary: LightTheme.onPrimary,
    ambientShadow: LightTheme.ambientShadow,
  );

  static final AppThemeColors _darkColors = AppThemeColors(
    primary: DarkTheme.primary,
    secondary: DarkTheme.secondary,
    tertiary: DarkTheme.tertiary,
    error: DarkTheme.error,
    background: DarkTheme.background,
    surfaceContainerLow: DarkTheme.surfaceContainerLow,
    surfaceContainerLowest: DarkTheme.surfaceContainerLowest,
    onSurface: DarkTheme.onSurface,
    onSurfaceVariant: DarkTheme.onSurfaceVariant,
    onPrimary: DarkTheme.onPrimary,
    ambientShadow: DarkTheme.ambientShadow,
  );

  static final AppThemeColors _blossomColors = AppThemeColors(
    primary: BlossomTheme.primary,
    secondary: BlossomTheme.secondary,
    tertiary: BlossomTheme.tertiary,
    error: BlossomTheme.error,
    background: BlossomTheme.background,
    surfaceContainerLow: BlossomTheme.surfaceContainerLow,
    surfaceContainerLowest: BlossomTheme.surfaceContainerLowest,
    onSurface: BlossomTheme.onSurface,
    onSurfaceVariant: BlossomTheme.onSurfaceVariant,
    onPrimary: BlossomTheme.onPrimary,
    ambientShadow: BlossomTheme.ambientShadow,
  );

  static TextTheme _buildManropeTextTheme(TextTheme base, Color color) {
    return GoogleFonts.manropeTextTheme(base)
        .apply(
          bodyColor: color,
          displayColor: color,
        )
        .copyWith(
          displayLarge: base.displayLarge?.copyWith(inherit: true, color: color),
          displayMedium: base.displayMedium?.copyWith(inherit: true, color: color),
          displaySmall: base.displaySmall?.copyWith(inherit: true, color: color),
          headlineLarge: base.headlineLarge?.copyWith(inherit: true, color: color),
          headlineMedium: base.headlineMedium?.copyWith(inherit: true, color: color),
          headlineSmall: base.headlineSmall?.copyWith(inherit: true, color: color),
          titleLarge: base.titleLarge?.copyWith(inherit: true, color: color),
          titleMedium: base.titleMedium?.copyWith(inherit: true, color: color),
          titleSmall: base.titleSmall?.copyWith(inherit: true, color: color),
          bodyLarge: base.bodyLarge?.copyWith(inherit: true, color: color),
          bodyMedium: base.bodyMedium?.copyWith(inherit: true, color: color),
          bodySmall: base.bodySmall?.copyWith(inherit: true, color: color),
          labelLarge: base.labelLarge?.copyWith(inherit: true, color: color),
          labelMedium: base.labelMedium?.copyWith(inherit: true, color: color),
          labelSmall: base.labelSmall?.copyWith(inherit: true, color: color),
        );
  }

  static ThemeData getTheme(String themeName) {
    final bool isDark = themeName == 'dark';
    final colors = themeName == 'dark'
        ? _darkColors
        : themeName == 'blossom'
            ? _blossomColors
            : _lightColors;
            
    final brightness = isDark ? Brightness.dark : Brightness.light;
    final baseTextTheme =
        isDark ? ThemeData.dark().textTheme : ThemeData.light().textTheme;

    return ThemeData(
      brightness: brightness,
      primaryColor: colors.primary,
      scaffoldBackgroundColor: colors.background,
      colorScheme: ColorScheme(
        brightness: brightness,
        primary: colors.primary,
        onPrimary: colors.onPrimary,
        secondary: colors.secondary,
        onSecondary: colors.onPrimary,
        error: colors.error,
        onError: colors.onPrimary,
        surface: colors.surfaceContainerLowest,
        onSurface: colors.onSurface,
      ),
      appBarTheme: AppBarTheme(
        backgroundColor: colors.background,
        elevation: 0,
        iconTheme: IconThemeData(color: colors.onSurface),
        titleTextStyle: TextStyle(
          color: colors.onSurface,
          fontSize: 20,
          fontWeight: FontWeight.bold,
          fontFamily: 'Manrope',
          inherit: true,
        ),
      ),
      bottomNavigationBarTheme: BottomNavigationBarThemeData(
        backgroundColor: colors.surfaceContainerLowest,
        selectedItemColor: colors.primary,
        unselectedItemColor: colors.onSurfaceVariant,
        elevation: 0,
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: isDark ? const Color(0xFFE0E0E0) : colors.onSurface,
        contentTextStyle: TextStyle(
          color: isDark ? Colors.black : colors.surfaceContainerLowest,
          fontWeight: FontWeight.bold,
        ),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        dismissDirection: DismissDirection.down,
        elevation: 6,
      ),
      cardColor: colors.surfaceContainerLowest,
      cardTheme: CardThemeData(
        color: colors.surfaceContainerLowest,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
        ),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: colors.primary,
          foregroundColor: colors.onPrimary,
          elevation: 0,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(24),
          ),
          padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 24),
          textStyle: const TextStyle(fontWeight: FontWeight.bold),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: colors.primary,
          textStyle: const TextStyle(fontWeight: FontWeight.bold),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: colors.primary,
          side: const BorderSide(
            color: Colors.transparent,
          ),
          backgroundColor: colors.surfaceContainerLow,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(24),
          ),
        ),
      ),
      chipTheme: ChipThemeData(
        backgroundColor: colors.surfaceContainerLow,
        labelStyle: TextStyle(color: colors.onSurfaceVariant),
        selectedColor: colors.primary,
        secondaryLabelStyle: TextStyle(color: colors.onPrimary),
        shape: const StadiumBorder(side: BorderSide(color: Colors.transparent)),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: colors.surfaceContainerLow,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide.none,
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide.none,
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(
            color: colors.primary.withValues(alpha: 0.3),
            width: 1,
          ),
        ),
      ),
      scrollbarTheme: ScrollbarThemeData(
        thumbVisibility: WidgetStateProperty.all(true),
        trackVisibility: WidgetStateProperty.all(false),
        thickness: WidgetStateProperty.all(4.0),
        radius: const Radius.circular(8),
        thumbColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.dragged) || states.contains(WidgetState.hovered)) {
            return colors.primary.withValues(alpha: 0.85);
          }
          return colors.primary.withValues(alpha: 0.45);
        }),
      ),
      textTheme: _buildManropeTextTheme(baseTextTheme, colors.onSurface),
      useMaterial3: true,
      extensions: [colors],
    );
  }

  static ThemeData get lightTheme => getTheme('light');
  static ThemeData get darkTheme => getTheme('dark');
  static ThemeData get blossomTheme => getTheme('blossom');
}
