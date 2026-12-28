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
  static const Color inkFaint = Color(0xFF7D9284);
  static const Color line = Color(0xFFDDE9E1);
  static const Color lineStrong = Color(0xFFC2D4C8);

  // Light — the one accent.
  static const Color accent = Color(0xFF1E8E5A);
  static const Color accentStrong = Color(0xFF156B43);
  static const Color accentSoft = Color(0xFFE2F3EA);
  static const Color accentInk = Color(0xFFFFFFFF);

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
  static const Color inkFaintDark = Color(0xFF68806F);
  static const Color lineDark = Color(0xFF1F382C);
  static const Color lineStrongDark = Color(0xFF2E4D3D);

  // Dark — accent.
  static const Color accentDark = Color(0xFF5EC992);
  static const Color accentStrongDark = Color(0xFF8ADCB0);
  static const Color accentSoftDark = Color(0xFF123525);
  static const Color accentInkDark = Color(0xFF081410);

  // Dark — meaning.
  static const Color positiveDark = Color(0xFF5EC992);
  static const Color positiveSoftDark = Color(0xFF0F2C22);
  static const Color cautionDark = Color(0xFFF2B54D);
  static const Color cautionSoftDark = Color(0xFF33260C);
  static const Color criticalDark = Color(0xFFFF7E71);
  static const Color criticalSoftDark = Color(0xFF3A1714);
  static const Color warmDark = Color(0xFFFFA463);
  static const Color warmSoftDark = Color(0xFF3A2212);

  // Advice tag colours, shared by both modes.
  static const Color adviceSleep = Color(0xFF7C6CF0);
  static const Color adviceWater = Color(0xFF2F9AD1);
}

/// Material 3 themes built from [HealthColors]: the app's shell and the
/// health components draw from the same tokens.
abstract final class HealthTheme {
  static final ThemeData light = _build(Brightness.light);
  static final ThemeData dark = _build(Brightness.dark);

  static ThemeData _build(Brightness brightness) {
    final bool isDark = brightness == Brightness.dark;
    final ColorScheme scheme = ColorScheme(
      brightness: brightness,
      primary: isDark ? HealthColors.accentDark : HealthColors.accent,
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
      surface: isDark ? HealthColors.surfaceDark : HealthColors.surface,
      onSurface: isDark ? HealthColors.inkDark : HealthColors.ink,
      onSurfaceVariant:
          isDark ? HealthColors.inkMutedDark : HealthColors.inkMuted,
      outline: isDark ? HealthColors.lineStrongDark : HealthColors.lineStrong,
      outlineVariant: isDark ? HealthColors.lineDark : HealthColors.line,
      tertiary: isDark ? HealthColors.warmDark : HealthColors.warm,
      onTertiary: HealthColors.accentInk,
    );
    return ThemeData(
      useMaterial3: true,
      brightness: brightness,
      colorScheme: scheme,
      scaffoldBackgroundColor:
          isDark ? HealthColors.paperDark : HealthColors.paper,
    );
  }
}
