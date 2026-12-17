import 'package:google_fonts/google_fonts.dart';
import 'package:material_ui/material_ui.dart';

import '../animations/motion.dart';

import 'app_colors.dart';
import 'themes.dart';

/// Centralised Material 3 theme.
/// Playfair Display → display/headlines, Poppins → titles, Inter → body.
abstract final class AppTheme {
  static ThemeData light([ThemeSpec? spec]) => _build(Brightness.light, spec ?? themeById('aurora'));
  static ThemeData dark([ThemeSpec? spec]) => _build(Brightness.dark, spec ?? themeById('aurora'));

  static String? _appliedKey;

  /// Points the shared brand colours at the active theme (widgets read
  /// [AppColors] directly; the app rebuilds when the theme changes).
  static void applyPalette(ThemeSpec s) {
    final key = '${s.id}${s.primary}${s.secondary}${s.accent}${s.lightBackground}${s.darkBackground}';
    if (_appliedKey == key) return;
    _appliedKey = key;
    // primary = dark ink / filled buttons on light pages (dark-only themes never show light pages)
    AppColors.primary = s.forced == Brightness.dark ? const Color(0xFF101828) : s.primary;
    AppColors.secondary = s.secondary;
    AppColors.accent = s.accent;
    AppColors.background = s.lightBackground;
    AppColors.darkBackground = s.darkBackground;
    AppColors.darkSurface = s.darkSurface.a < 1 ? Color.alphaBlend(s.darkSurface, s.darkBackground) : s.darkSurface;
    AppColors.darkSurfaceHigh = Color.lerp(AppColors.darkSurface, Colors.white, 0.06)!;
    AppColors.borderDark = Color.lerp(AppColors.darkSurface, Colors.white, 0.12)!;
    AppColors.border = Color.lerp(s.lightBackground, Colors.black, 0.1)!;
    AppColors.brandGradient = LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [s.secondary, s.forced == Brightness.dark ? s.darkBackground : s.primary]);
  }

  static TextTheme _font(String name, TextTheme base) {
    try {
      return GoogleFonts.getTextTheme(name, base);
    } catch (_) {
      return GoogleFonts.interTextTheme(base);
    }
  }

  /// Tests disable runtime font fetching; production loads Google Fonts.
  static bool useGoogleFonts = true;

  static TextTheme _text(Brightness b, ThemeSpec spec) {
    final base = (b == Brightness.light ? Typography.material2021().black : Typography.material2021().white);
    if (!useGoogleFonts) return base;
    final display = _font(spec.displayFont, base).apply(bodyColor: null);
    final titles = _font(spec.titleFont ?? spec.bodyFont, base);
    final body = _font(spec.bodyFont, base);
    return body.copyWith(
      displayLarge: display.displayLarge?.copyWith(fontWeight: FontWeight.w700),
      displayMedium: display.displayMedium?.copyWith(fontWeight: FontWeight.w700),
      displaySmall: display.displaySmall?.copyWith(fontWeight: FontWeight.w700),
      headlineLarge: display.headlineLarge?.copyWith(fontWeight: FontWeight.w700),
      headlineMedium: display.headlineMedium?.copyWith(fontWeight: FontWeight.w700),
      headlineSmall: display.headlineSmall?.copyWith(fontWeight: FontWeight.w700),
      titleLarge: titles.titleLarge?.copyWith(fontWeight: FontWeight.w600),
      titleMedium: titles.titleMedium?.copyWith(fontWeight: FontWeight.w600),
      titleSmall: titles.titleSmall?.copyWith(fontWeight: FontWeight.w600),
      labelLarge: titles.labelLarge?.copyWith(fontWeight: FontWeight.w600),
    );
  }

  static ThemeData _build(Brightness b, ThemeSpec spec) {
    applyPalette(spec);
    final dark = b == Brightness.dark;
    final scheme = ColorScheme.fromSeed(
      seedColor: AppColors.secondary,
      brightness: b,
      primary: dark ? Color.lerp(AppColors.secondary, Colors.white, 0.35)! : AppColors.primary,
      secondary: AppColors.secondary,
      tertiary: AppColors.accent,
      error: AppColors.discount,
      surface: dark ? AppColors.darkSurface : Colors.white,
    );
    var text = _text(b, spec);
    if (spec.letterSpacing != 0) {
      text = text.copyWith(headlineSmall: text.headlineSmall?.copyWith(letterSpacing: spec.letterSpacing), titleLarge: text.titleLarge?.copyWith(letterSpacing: spec.letterSpacing * 0.5));
    }
    final radius = BorderRadius.circular(spec.radius);
    return ThemeData(
      useMaterial3: true,
      extensions: [BookVerseStyle(spec)],
      brightness: b,
      colorScheme: scheme,
      scaffoldBackgroundColor: Colors.transparent, // painted once by the animated app background
      textTheme: text,
      splashFactory: InkSparkle.splashFactory,
      appBarTheme: AppBarTheme(
        backgroundColor: Colors.transparent,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        centerTitle: false,
        titleTextStyle: text.titleLarge?.copyWith(color: dark ? Colors.white : AppColors.primary),
        foregroundColor: dark ? Colors.white : AppColors.primary,
      ),
      cardTheme: CardThemeData(
        elevation: 0,
        color: dark ? AppColors.darkSurface : Colors.white,
        shape: RoundedRectangleBorder(
          borderRadius: radius,
          side: BorderSide(color: dark ? AppColors.borderDark : AppColors.border),
        ),
        margin: EdgeInsets.zero,
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: dark ? AppColors.darkSurfaceHigh : Colors.white,
        contentPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
        border: OutlineInputBorder(
          borderRadius: radius,
          borderSide: BorderSide(color: dark ? AppColors.borderDark : AppColors.border),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: radius,
          borderSide: BorderSide(color: dark ? AppColors.borderDark : AppColors.border),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: radius,
          borderSide: BorderSide(color: AppColors.secondary, width: 1.6),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: radius,
          borderSide: BorderSide(color: AppColors.discount),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: dark ? AppColors.secondary : AppColors.primary,
          foregroundColor: (dark ? AppColors.secondary : AppColors.primary).computeLuminance() > 0.45 ? Colors.black : Colors.white,
          minimumSize: const Size(64, 52),
          shape: RoundedRectangleBorder(borderRadius: radius),
          textStyle: text.labelLarge,
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          minimumSize: const Size(64, 52),
          shape: RoundedRectangleBorder(borderRadius: radius),
          side: BorderSide(color: dark ? AppColors.borderDark : AppColors.border),
          textStyle: text.labelLarge,
        ),
      ),
      chipTheme: ChipThemeData(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(spec.radius < 8 ? spec.radius : 40)),
        side: BorderSide(color: dark ? AppColors.borderDark : AppColors.border),
        labelStyle: text.labelMedium,
      ),
      dividerTheme: DividerThemeData(color: dark ? AppColors.borderDark : AppColors.border, space: 1),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        backgroundColor: AppColors.primary,
      ),
      pageTransitionsTheme: const PageTransitionsTheme(
        builders: {
          TargetPlatform.android: Perspective3DTransitionsBuilder(),
          TargetPlatform.iOS: Perspective3DTransitionsBuilder(),
          TargetPlatform.windows: Perspective3DTransitionsBuilder(),
          TargetPlatform.macOS: Perspective3DTransitionsBuilder(),
          TargetPlatform.linux: Perspective3DTransitionsBuilder(),
          TargetPlatform.fuchsia: Perspective3DTransitionsBuilder(),
        },
      ),
    );
  }
}
