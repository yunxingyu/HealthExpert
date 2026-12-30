import 'package:material_ui/material_ui.dart';

/// The health palette, mirroring the `--he-*` tokens of
/// `renderers/react/src/styles.css`.
///
/// Light values carry the plain name; dark values are the same names with a
/// `Dark` suffix. The advice tag colours are shared by both modes.
abstract final class HealthColors {
  // Light — ground and ink.
  static const Color paper = Color(0xFFF2F7F4);
  static const Color surface = Color(0xFFFFFFFF);
  static const Color surface2 = Color(0xFFE9F2EC);
  static const Color surface3 = Color(0xFFDCE9E0);
  static const Color ink = Color(0xFF0C2418);
  static const Color inkMuted = Color(0xFF46604F);
  static const Color inkFaint = Color(0xFF5F7568);
  static const Color line = Color(0xFFDDE9E1);
  static const Color lineStrong = Color(0xFFC2D4C8);

  // Light — the one accent.
  static const Color accent = Color(0xFF1E8E5A);
  static const Color accentStrong = Color(0xFF156B43);
  static const Color accentBright = Color(0xFF35B77F);
  static const Color accentSoft = Color(0xFFE2F3EA);
  static const Color accentInk = Color(0xFFFFFFFF);
  static const Color teal = Color(0xFF1A9F96);

  // Light — meaning, kept apart from the accent.
  static const Color positive = Color(0xFF1E8E5A);
  static const Color positiveSoft = Color(0xFFE2F3EA);
  static const Color caution = Color(0xFFA96300);
  static const Color cautionSoft = Color(0xFFFFF1D6);
  static const Color critical = Color(0xFFC4362B);
  static const Color criticalSoft = Color(0xFFFDEBE9);
  static const Color warm = Color(0xFFFF8A3D);
  static const Color warmSoft = Color(0xFFFFF0E5);

  // Dark — ground and ink.
  static const Color paperDark = Color(0xFF081410);
  static const Color surfaceDark = Color(0xFF0E1F17);
  static const Color surface2Dark = Color(0xFF14291F);
  static const Color surface3Dark = Color(0xFF1B3529);
  static const Color inkDark = Color(0xFFE6F2EA);
  static const Color inkMutedDark = Color(0xFF9DB8A6);
  static const Color inkFaintDark = Color(0xFF7F9788);
  static const Color lineDark = Color(0xFF1F382C);
  static const Color lineStrongDark = Color(0xFF2E4D3D);

  // Dark — accent.
  static const Color accentDark = Color(0xFF5EC992);
  static const Color accentStrongDark = Color(0xFF8ADCB0);
  static const Color accentBrightDark = Color(0xFF92E2BA);
  static const Color accentSoftDark = Color(0xFF123525);
  static const Color accentInkDark = Color(0xFF081410);
  static const Color tealDark = Color(0xFF5AD9CF);

  // Dark — meaning.
  static const Color positiveDark = Color(0xFF5EC992);
  static const Color positiveSoftDark = Color(0xFF0F2C22);
  static const Color cautionDark = Color(0xFFF2B54D);
  static const Color cautionSoftDark = Color(0xFF33260C);
  static const Color criticalDark = Color(0xFFFF7E71);
  static const Color criticalSoftDark = Color(0xFF3A1714);
  static const Color warmDark = Color(0xFFFFA463);
  static const Color warmSoftDark = Color(0xFF3A2212);

  // Advice tag colours.
  static const Color adviceSleep = Color(0xFF7C6CF0);
  static const Color adviceWater = Color(0xFF2F9AD1);

  // Health domains — light.
  static const Color adviceSleepBright = Color(0xFF9C90FF);
  static const Color adviceSleepSoft = Color(0xFFEEECFF);
  static const Color adviceWaterBright = Color(0xFF5BBDED);
  static const Color adviceWaterSoft = Color(0xFFE6F4FB);
  static const Color adviceHeart = Color(0xFFE75A70);
  static const Color adviceHeartBright = Color(0xFFFF8396);
  static const Color adviceHeartSoft = Color(0xFFFFE9ED);
  static const Color adviceFood = Color(0xFFB97800);
  static const Color adviceFoodBright = Color(0xFFE7A61A);
  static const Color adviceFoodSoft = Color(0xFFFFF3D9);

  // Health domains — dark.
  static const Color adviceExerciseDark = Color(0xFFFFA463);
  static const Color adviceExerciseBrightDark = Color(0xFFFFC18F);
  static const Color adviceExerciseSoftDark = Color(0xFF3A2212);
  static const Color adviceSleepDark = Color(0xFF9A8DFF);
  static const Color adviceSleepBrightDark = Color(0xFFC1B9FF);
  static const Color adviceSleepSoftDark = Color(0xFF1C1C45);
  static const Color adviceWaterDark = Color(0xFF5FC0F0);
  static const Color adviceWaterBrightDark = Color(0xFF93D8F8);
  static const Color adviceWaterSoftDark = Color(0xFF0F2A3A);
  static const Color adviceHeartDark = Color(0xFFFF8095);
  static const Color adviceHeartBrightDark = Color(0xFFFFA6B5);
  static const Color adviceHeartSoftDark = Color(0xFF3D1720);
  static const Color adviceFoodDark = Color(0xFFF2B54D);
  static const Color adviceFoodBrightDark = Color(0xFFFFD48A);
  static const Color adviceFoodSoftDark = Color(0xFF33260C);

  // Night sky, for the sleep summary.
  static const Color night1 = Color(0xFF14173F);
  static const Color night2 = Color(0xFF24235F);
  static const Color night3 = Color(0xFF3C3179);
  static const Color nightInk = Color(0xFFF4F2FF);
  static const Color nightMuted = Color(0xFFB9B6E8);
  static const Color nightMoon = Color(0xFFFFE5A3);
}

/// Gradients shared by the shell and the health components.
abstract final class HealthGradients {
  /// The brand accent sweep: deep green to teal, bright enough for a CTA.
  static LinearGradient accent(Brightness brightness) => brightness == Brightness.dark
      ? const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            HealthColors.accentStrongDark,
            HealthColors.accentDark,
            HealthColors.tealDark,
          ],
        )
      : const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            HealthColors.accentStrong,
            HealthColors.accent,
            HealthColors.teal,
          ],
        );

  /// The sleep card's night sky.
  static const LinearGradient night = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [
      HealthColors.night1,
      HealthColors.night2,
      HealthColors.night3,
    ],
    stops: [0.0, 0.56, 1.0],
  );
}

/// Material 3 themes built from [HealthColors]: the app's shell and the
/// health components draw from the same tokens.
abstract final class HealthTheme {
  static final ThemeData light = _build(Brightness.light);
  static final ThemeData dark = _build(Brightness.dark);

  static ThemeData _build(Brightness brightness) {
    final bool isDark = brightness == Brightness.dark;
    final Color primary = isDark ? HealthColors.accentDark : HealthColors.accent;
    final Color ink = isDark ? HealthColors.inkDark : HealthColors.ink;
    final Color inkMuted = isDark
        ? HealthColors.inkMutedDark
        : HealthColors.inkMuted;
    final Color inkFaint = isDark
        ? HealthColors.inkFaintDark
        : HealthColors.inkFaint;
    final Color surface = isDark ? HealthColors.surfaceDark : HealthColors.surface;
    final Color surface2 = isDark
        ? HealthColors.surface2Dark
        : HealthColors.surface2;
    final Color line = isDark ? HealthColors.lineDark : HealthColors.line;
    final Color lineStrong = isDark
        ? HealthColors.lineStrongDark
        : HealthColors.lineStrong;
    final ColorScheme scheme = ColorScheme(
      brightness: brightness,
      primary: primary,
      onPrimary: isDark ? HealthColors.accentInkDark : HealthColors.accentInk,
      primaryContainer:
          isDark ? HealthColors.accentSoftDark : HealthColors.accentSoft,
      onPrimaryContainer:
          isDark ? HealthColors.accentStrongDark : HealthColors.accentStrong,
      secondary: isDark ? HealthColors.accentStrongDark : HealthColors.accentStrong,
      onSecondary: isDark ? HealthColors.accentInkDark : HealthColors.accentInk,
      secondaryContainer:
          isDark ? HealthColors.accentSoftDark : HealthColors.accentSoft,
      onSecondaryContainer:
          isDark ? HealthColors.accentStrongDark : HealthColors.accentStrong,
      error: isDark ? HealthColors.criticalDark : HealthColors.critical,
      onError: HealthColors.accentInk,
      errorContainer:
          isDark ? HealthColors.criticalSoftDark : HealthColors.criticalSoft,
      onErrorContainer:
          isDark ? HealthColors.criticalDark : HealthColors.critical,
      surface: surface,
      onSurface: ink,
      onSurfaceVariant: inkMuted,
      outline: lineStrong,
      outlineVariant: line,
      tertiary: isDark ? HealthColors.warmDark : HealthColors.warm,
      onTertiary: HealthColors.accentInk,
    );
    final ThemeData base = ThemeData(
      useMaterial3: true,
      brightness: brightness,
      colorScheme: scheme,
      scaffoldBackgroundColor:
          isDark ? HealthColors.paperDark : HealthColors.paper,
    );
    final OutlineInputBorder baseBorder = OutlineInputBorder(
      borderRadius: BorderRadius.circular(16),
      borderSide: BorderSide(color: lineStrong),
    );
    return base.copyWith(
      appBarTheme: AppBarTheme(
        backgroundColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        surfaceTintColor: Colors.transparent,
        foregroundColor: ink,
        titleTextStyle: TextStyle(
          fontSize: 18,
          fontWeight: FontWeight.w800,
          letterSpacing: -0.4,
          color: ink,
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: surface,
        hintStyle: TextStyle(color: inkFaint, fontSize: 14),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 16,
          vertical: 14,
        ),
        border: baseBorder,
        enabledBorder: baseBorder,
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: BorderSide(color: primary, width: 1.6),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: primary,
          foregroundColor: isDark
              ? HealthColors.accentInkDark
              : HealthColors.accentInk,
          minimumSize: const Size(64, 46),
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
          textStyle: const TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: inkMuted,
          minimumSize: const Size(64, 48),
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
          side: BorderSide(color: lineStrong),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
          textStyle: const TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
      dividerTheme: DividerThemeData(color: line, thickness: 1, space: 1),
      progressIndicatorTheme: ProgressIndicatorThemeData(
        color: primary,
        linearTrackColor: surface2,
      ),
    );
  }
}
