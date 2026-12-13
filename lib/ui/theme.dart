import 'package:material_ui/material_ui.dart';

/// Extra colours the app uses on top of the Material colour scheme.
@immutable
class AppColors extends ThemeExtension<AppColors> {
  final Color surface2;
  final Color muted;
  final Color earn;
  final Color miss;
  final Color outline;

  const AppColors({
    required this.surface2,
    required this.muted,
    required this.earn,
    required this.miss,
    required this.outline,
  });

  @override
  AppColors copyWith({Color? surface2, Color? muted, Color? earn, Color? miss, Color? outline}) => AppColors(
        surface2: surface2 ?? this.surface2,
        muted: muted ?? this.muted,
        earn: earn ?? this.earn,
        miss: miss ?? this.miss,
        outline: outline ?? this.outline,
      );

  @override
  AppColors lerp(ThemeExtension<AppColors>? other, double t) {
    if (other is! AppColors) return this;
    return AppColors(
      surface2: Color.lerp(surface2, other.surface2, t)!,
      muted: Color.lerp(muted, other.muted, t)!,
      earn: Color.lerp(earn, other.earn, t)!,
      miss: Color.lerp(miss, other.miss, t)!,
      outline: Color.lerp(outline, other.outline, t)!,
    );
  }
}

extension AppThemeX on BuildContext {
  AppColors get colors => Theme.of(this).extension<AppColors>()!;
  ColorScheme get scheme => Theme.of(this).colorScheme;
  TextTheme get text => Theme.of(this).textTheme;
}

const accent = Color(0xFF7C5CFF);

/// Colours offered for habits and categories.
const habitPalette = <int>[
  0xFF7C5CFF, // violet
  0xFF5B8DEF, // blue
  0xFF22B8CF, // cyan
  0xFF20C997, // teal
  0xFF51CF66, // green
  0xFFFCC419, // yellow
  0xFFFF922B, // orange
  0xFFFF6B6B, // red
  0xFFF06595, // pink
  0xFFCC5DE8, // purple
  0xFFA9784F, // brown
  0xFF868E96, // grey
];

/// Validated categorical palette (colour-blind safe in light and dark) used
/// for spend categories and multi-series charts. Fixed order, never cycled.
const categoryPalette = <int>[
  0xFF338CED, // blue
  0xFFE76624, // orange
  0xFF00A888, // aqua
  0xFFD28E05, // yellow
  0xFFE24D8B, // magenta
  0xFF0AAC23, // green
  0xFF9887EF, // violet
  0xFFEB6263, // red
  0xFF8A8F98, // grey (other)
];

ThemeData buildTheme(Brightness b) {
  final dark = b == Brightness.dark;
  final bg = dark ? const Color(0xFF0E0E13) : const Color(0xFFF5F5F8);
  final surface = dark ? const Color(0xFF18181F) : Colors.white;
  final surface2 = dark ? const Color(0xFF22222B) : const Color(0xFFEDEDF2);
  final onSurface = dark ? const Color(0xFFF3F3F6) : const Color(0xFF16161C);
  final muted = dark ? const Color(0xFF9696A3) : const Color(0xFF6E6E7A);
  final outline = dark ? const Color(0xFF2C2C36) : const Color(0xFFE2E2E8);

  final scheme = ColorScheme.fromSeed(seedColor: accent, brightness: b).copyWith(
    primary: accent,
    onPrimary: Colors.white,
    surface: surface,
    onSurface: onSurface,
    surfaceContainerHighest: surface2,
    outline: outline,
    outlineVariant: outline,
  );

  final base = ThemeData(useMaterial3: true, colorScheme: scheme, brightness: b);
  final text = base.textTheme.apply(bodyColor: onSurface, displayColor: onSurface);

  return base.copyWith(
    scaffoldBackgroundColor: bg,
    canvasColor: bg,
    textTheme: text.copyWith(
      headlineMedium: text.headlineMedium?.copyWith(fontWeight: FontWeight.w800, letterSpacing: -0.5),
      headlineSmall: text.headlineSmall?.copyWith(fontWeight: FontWeight.w800, letterSpacing: -0.3),
      titleLarge: text.titleLarge?.copyWith(fontWeight: FontWeight.w700),
      titleMedium: text.titleMedium?.copyWith(fontWeight: FontWeight.w600),
    ),
    appBarTheme: AppBarTheme(
      backgroundColor: bg,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      scrolledUnderElevation: 0,
      centerTitle: false,
      titleTextStyle: text.titleLarge?.copyWith(fontWeight: FontWeight.w700),
    ),
    cardTheme: CardThemeData(
      color: surface,
      elevation: 0,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: dark ? BorderSide.none : BorderSide(color: outline),
      ),
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: surface,
      surfaceTintColor: Colors.transparent,
      indicatorColor: accent.withValues(alpha: 0.18),
      height: 68,
      labelTextStyle: WidgetStateProperty.resolveWith(
        (s) => TextStyle(
          fontSize: 12,
          fontWeight: s.contains(WidgetState.selected) ? FontWeight.w700 : FontWeight.w500,
          color: s.contains(WidgetState.selected) ? onSurface : muted,
        ),
      ),
      iconTheme: WidgetStateProperty.resolveWith(
        (s) => IconThemeData(color: s.contains(WidgetState.selected) ? accent : muted),
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: surface2,
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide.none),
      enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide.none),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: accent, width: 1.5),
      ),
      hintStyle: TextStyle(color: muted),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: accent,
        foregroundColor: Colors.white,
        minimumSize: const Size(64, 50),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        textStyle: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        minimumSize: const Size(64, 50),
        side: BorderSide(color: outline),
        foregroundColor: onSurface,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        textStyle: const TextStyle(fontWeight: FontWeight.w600, fontSize: 15),
      ),
    ),
    floatingActionButtonTheme: FloatingActionButtonThemeData(
      backgroundColor: accent,
      foregroundColor: Colors.white,
      elevation: 2,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
    ),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: surface,
      surfaceTintColor: Colors.transparent,
      showDragHandle: true,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(28))),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: surface,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
    ),
    dividerTheme: DividerThemeData(color: outline, thickness: 1, space: 1),
    listTileTheme: const ListTileThemeData(contentPadding: EdgeInsets.symmetric(horizontal: 16)),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
    ),
    segmentedButtonTheme: SegmentedButtonThemeData(
      style: ButtonStyle(
        side: WidgetStatePropertyAll(BorderSide(color: outline)),
        shape: WidgetStatePropertyAll(RoundedRectangleBorder(borderRadius: BorderRadius.circular(12))),
      ),
    ),
    extensions: [
      AppColors(
        surface2: surface2,
        muted: muted,
        earn: const Color(0xFF2FBF71),
        miss: const Color(0xFFF2545B),
        outline: outline,
      ),
    ],
  );
}
