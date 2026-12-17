import 'package:material_ui/material_ui.dart';

/// BookVerse brand palette (from the specification).
abstract final class AppColors {
  static Color primary = Color(0xFF101828);
  static Color secondary = Color(0xFF7C3AED);
  static Color accent = Color(0xFFFBBF24);
  static Color background = Color(0xFFF8FAFC);
  static Color darkBackground = Color(0xFF0B1120);
  static Color success = Color(0xFF10B981);
  static Color discount = Color(0xFFEF4444);

  static Color darkSurface = Color(0xFF131C2E);
  static Color darkSurfaceHigh = Color(0xFF1B2539);
  static Color muted = Color(0xFF667085);
  static Color mutedDark = Color(0xFF98A2B3);
  static Color border = Color(0xFFE4E7EC);
  static Color borderDark = Color(0xFF263045);

  static LinearGradient brandGradient = const LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Color(0xFF7C3AED), Color(0xFF101828)]);

  static Color fromHex(String? hex, {Color? fallback}) {
    final fb = fallback ?? secondary;
    if (hex == null || hex.length != 7) return fb;
    final value = int.tryParse(hex.substring(1), radix: 16);
    return value == null ? fb : Color(0xFF000000 | value);
  }
}
