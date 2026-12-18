import 'package:material_ui/material_ui.dart';

/// Brand colours for TripMate.
///
/// The palette is travel-oriented: a deep lagoon teal as the primary colour,
/// a warm sunset coral as the accent, and soft sand neutrals.
abstract final class AppColors {
  static const Color primary = Color(0xFF0F766E); // Lagoon teal
  static const Color primaryLight = Color(0xFF5EEAD4);
  static const Color accent = Color(0xFFF97352); // Sunset coral
  static const Color accentLight = Color(0xFFFFB4A0);
  static const Color ink = Color(0xFF0F1B2D);

  static const Color lightBackground = Color(0xFFF7F6F2);
  static const Color lightSurface = Color(0xFFFFFFFF);
  static const Color lightSurfaceAlt = Color(0xFFF0EEE8);
  static const Color lightOutline = Color(0xFFE4E1D9);

  static const Color darkBackground = Color(0xFF0B1220);
  static const Color darkSurface = Color(0xFF131C2E);
  static const Color darkSurfaceAlt = Color(0xFF1B2539);
  static const Color darkOutline = Color(0xFF263149);

  /// Gradient pairs used for trip covers when no photo is available.
  static const List<List<Color>> coverGradients = [
    [Color(0xFF0EA5E9), Color(0xFF0F766E)], // Ocean
    [Color(0xFF6366F1), Color(0xFF0EA5E9)], // Dusk sky
    [Color(0xFF16A34A), Color(0xFF0F766E)], // Forest
    [Color(0xFFF97352), Color(0xFFDB2777)], // Sunset
    [Color(0xFFF59E0B), Color(0xFFF97352)], // Desert
    [Color(0xFF7C3AED), Color(0xFFDB2777)], // Twilight
    [Color(0xFF334155), Color(0xFF0F766E)], // Mountain mist
  ];

  /// Colours used to distinguish people (avatars) and chart series.
  static const List<Color> people = [
    Color(0xFF0F766E),
    Color(0xFFF97352),
    Color(0xFF6366F1),
    Color(0xFFDB2777),
    Color(0xFFF59E0B),
    Color(0xFF0EA5E9),
    Color(0xFF16A34A),
    Color(0xFF7C3AED),
    Color(0xFF64748B),
    Color(0xFFB45309),
  ];
}

/// Semantic colours that Material's [ColorScheme] does not cover.
@immutable
class AppPalette extends ThemeExtension<AppPalette> {
  const AppPalette({
    required this.positive,
    required this.negative,
    required this.warning,
    required this.info,
    required this.muted,
    required this.surfaceAlt,
    required this.positiveContainer,
    required this.negativeContainer,
    required this.warningContainer,
    required this.infoContainer,
  });

  final Color positive;
  final Color negative;
  final Color warning;
  final Color info;
  final Color muted;
  final Color surfaceAlt;
  final Color positiveContainer;
  final Color negativeContainer;
  final Color warningContainer;
  final Color infoContainer;

  static const light = AppPalette(
    positive: Color(0xFF15803D),
    negative: Color(0xFFDC2626),
    warning: Color(0xFFB45309),
    info: Color(0xFF2563EB),
    muted: Color(0xFF6B7280),
    surfaceAlt: AppColors.lightSurfaceAlt,
    positiveContainer: Color(0xFFDCFCE7),
    negativeContainer: Color(0xFFFEE2E2),
    warningContainer: Color(0xFFFEF3C7),
    infoContainer: Color(0xFFDBEAFE),
  );

  static const dark = AppPalette(
    positive: Color(0xFF4ADE80),
    negative: Color(0xFFF87171),
    warning: Color(0xFFFBBF24),
    info: Color(0xFF60A5FA),
    muted: Color(0xFF94A3B8),
    surfaceAlt: AppColors.darkSurfaceAlt,
    positiveContainer: Color(0xFF14321F),
    negativeContainer: Color(0xFF3B1717),
    warningContainer: Color(0xFF3A2A0B),
    infoContainer: Color(0xFF172554),
  );

  @override
  AppPalette copyWith({
    Color? positive,
    Color? negative,
    Color? warning,
    Color? info,
    Color? muted,
    Color? surfaceAlt,
    Color? positiveContainer,
    Color? negativeContainer,
    Color? warningContainer,
    Color? infoContainer,
  }) {
    return AppPalette(
      positive: positive ?? this.positive,
      negative: negative ?? this.negative,
      warning: warning ?? this.warning,
      info: info ?? this.info,
      muted: muted ?? this.muted,
      surfaceAlt: surfaceAlt ?? this.surfaceAlt,
      positiveContainer: positiveContainer ?? this.positiveContainer,
      negativeContainer: negativeContainer ?? this.negativeContainer,
      warningContainer: warningContainer ?? this.warningContainer,
      infoContainer: infoContainer ?? this.infoContainer,
    );
  }

  @override
  AppPalette lerp(ThemeExtension<AppPalette>? other, double t) {
    if (other is! AppPalette) return this;
    return AppPalette(
      positive: Color.lerp(positive, other.positive, t)!,
      negative: Color.lerp(negative, other.negative, t)!,
      warning: Color.lerp(warning, other.warning, t)!,
      info: Color.lerp(info, other.info, t)!,
      muted: Color.lerp(muted, other.muted, t)!,
      surfaceAlt: Color.lerp(surfaceAlt, other.surfaceAlt, t)!,
      positiveContainer: Color.lerp(
        positiveContainer,
        other.positiveContainer,
        t,
      )!,
      negativeContainer: Color.lerp(
        negativeContainer,
        other.negativeContainer,
        t,
      )!,
      warningContainer: Color.lerp(
        warningContainer,
        other.warningContainer,
        t,
      )!,
      infoContainer: Color.lerp(infoContainer, other.infoContainer, t)!,
    );
  }
}

/// Convenience accessors: `context.palette`, `context.colors`, `context.text`.
extension ThemeContextX on BuildContext {
  AppPalette get palette => Theme.of(this).extension<AppPalette>()!;
  ColorScheme get colors => Theme.of(this).colorScheme;
  TextTheme get text => Theme.of(this).textTheme;
  bool get isDark => Theme.of(this).brightness == Brightness.dark;
}
