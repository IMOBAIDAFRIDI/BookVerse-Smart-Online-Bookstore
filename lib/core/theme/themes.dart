import 'package:material_ui/material_ui.dart';

/// How a theme lays out navigation, the home page, cards and backgrounds.
enum NavStyle { topBar, masthead, sideRail, floatingPill, marketplace, overlay }

enum HomeLayout { sectionGrid, cinematicRows, shelves, marketplace, editorial, minimalList, floatingGlass, bubbles, neonGrid, luxuryHero }

enum CardFrame { soft, flat, gold, glass, paper, neon, pastel, market, poster, book3d, editorial }

enum BackgroundStyle { aurora, plain, vignetteGold, glassMesh, paper, neonGrid, pastelBlobs, marketplace, cinematic, editorial }

/// A complete front-end theme. Built-in presets below; admins can override
/// colours, fonts, corner radius and animation speed per theme in the CMS.
class ThemeSpec {
  const ThemeSpec({
    required this.id,
    required this.number,
    required this.name,
    required this.description,
    required this.primary,
    required this.secondary,
    required this.accent,
    required this.lightBackground,
    required this.darkBackground,
    required this.lightSurface,
    required this.darkSurface,
    required this.displayFont,
    required this.bodyFont,
    required this.nav,
    required this.home,
    required this.frame,
    required this.background,
    this.titleFont,
    this.radius = 16,
    this.forced,
    this.animationSpeed = 1,
    this.uppercaseTitles = false,
    this.letterSpacing = 0,
    String? baseId,
  }) : _baseId = baseId; // ignore: prefer_initializing_formals

  final String id;
  final int number;
  final String name;
  final String description;
  final Color primary, secondary, accent;
  final Color lightBackground, darkBackground, lightSurface, darkSurface;
  final String displayFont, bodyFont;
  final String? titleFont;
  final double radius;
  final Brightness? forced;
  final NavStyle nav;
  final HomeLayout home;
  final CardFrame frame;
  final BackgroundStyle background;
  final double animationSpeed;
  final bool uppercaseTitles;
  final double letterSpacing;
  final String? _baseId;

  /// The built-in design this theme is built on (its own id for the ten originals).
  String get baseId => _baseId ?? id;

  bool get isDark => forced == Brightness.dark;

  ThemeSpec copyWith({Color? primary, Color? secondary, Color? accent, Color? lightBackground, Color? darkBackground, String? displayFont, String? bodyFont, double? radius, double? animationSpeed}) => ThemeSpec(
    id: id,
    number: number,
    name: name,
    description: description,
    primary: primary ?? this.primary,
    secondary: secondary ?? this.secondary,
    accent: accent ?? this.accent,
    lightBackground: lightBackground ?? this.lightBackground,
    darkBackground: darkBackground ?? this.darkBackground,
    lightSurface: lightSurface,
    darkSurface: darkSurface,
    displayFont: displayFont ?? this.displayFont,
    bodyFont: bodyFont ?? this.bodyFont,
    titleFont: titleFont,
    radius: radius ?? this.radius,
    forced: forced,
    nav: nav,
    home: home,
    frame: frame,
    background: background,
    animationSpeed: animationSpeed ?? this.animationSpeed,
    uppercaseTitles: uppercaseTitles,
    letterSpacing: letterSpacing,
    baseId: _baseId,
  );

  /// Applies the admin's saved overrides (hex colours, font names, numbers).
  ThemeSpec withOverrides(Map<String, dynamic> o) {
    if (o.isEmpty) return this;
    Color? c(String k) {
      final v = o[k];
      if (v is! String || v.length != 7 || !v.startsWith('#')) return null;
      final n = int.tryParse(v.substring(1), radix: 16);
      return n == null ? null : Color(0xFF000000 | n);
    }

    String? f(String k) => o[k] is String && fontChoices.contains(o[k]) ? o[k] as String : null;
    double? d(String k, double min, double max) => o[k] is num ? (o[k] as num).toDouble().clamp(min, max) : null;
    return copyWith(
      primary: c('primary'),
      secondary: c('secondary'),
      accent: c('accent'),
      lightBackground: c('light_background'),
      darkBackground: c('dark_background'),
      displayFont: f('display_font'),
      bodyFont: f('body_font'),
      radius: d('radius', 0, 32),
      animationSpeed: d('animation_speed', 0.25, 3),
    );
  }
}

/// Google Fonts offered in the theme editor.
const fontChoices = [
  'Inter', 'Poppins', 'Playfair Display', 'Montserrat', 'Cormorant Garamond', 'Outfit', 'Libre Baskerville', 'Lora',
  'Orbitron', 'Rajdhani', 'Nunito', 'Quicksand', 'Roboto', 'Bebas Neue', 'Source Serif 4', 'DM Serif Display', 'Space Grotesk', 'Merriweather',
];

const _white = Color(0xFFFFFFFF);

/// The ten original front-end designs.
const baseThemes = <ThemeSpec>[
  ThemeSpec(
    id: 'minimal', number: 1, name: 'Modern Minimalist',
    description: 'Clean white space, elegant type, quiet animations.',
    primary: Color(0xFF111111), secondary: Color(0xFF3B82F6), accent: Color(0xFF111111),
    lightBackground: Color(0xFFFFFFFF), darkBackground: Color(0xFF0A0A0A), lightSurface: _white, darkSurface: Color(0xFF161616),
    displayFont: 'Inter', bodyFont: 'Inter', radius: 10, forced: Brightness.light,
    nav: NavStyle.topBar, home: HomeLayout.minimalList, frame: CardFrame.flat, background: BackgroundStyle.plain, animationSpeed: 0.85,
  ),
  ThemeSpec(
    id: 'luxury', number: 2, name: 'Luxury Black & Gold',
    description: 'Black velvet, gold accents and cinematic transitions.',
    primary: Color(0xFFD4AF37), secondary: Color(0xFFD4AF37), accent: Color(0xFFF5D27A),
    lightBackground: Color(0xFFF7F3EA), darkBackground: Color(0xFF070707), lightSurface: _white, darkSurface: Color(0xFF131210),
    displayFont: 'Cormorant Garamond', bodyFont: 'Montserrat', radius: 4, forced: Brightness.dark,
    nav: NavStyle.masthead, home: HomeLayout.luxuryHero, frame: CardFrame.gold, background: BackgroundStyle.vignetteGold, uppercaseTitles: true, letterSpacing: 1.2,
  ),
  ThemeSpec(
    id: 'glass', number: 3, name: 'Futuristic Glassmorphism',
    description: 'Frosted glass cards over glowing gradients, floating elements.',
    primary: Color(0xFF22D3EE), secondary: Color(0xFF8B5CF6), accent: Color(0xFF22D3EE),
    lightBackground: Color(0xFFEEF2FF), darkBackground: Color(0xFF0B0B1E), lightSurface: _white, darkSurface: Color(0x33FFFFFF),
    displayFont: 'Outfit', bodyFont: 'Outfit', radius: 24, forced: Brightness.dark,
    nav: NavStyle.floatingPill, home: HomeLayout.floatingGlass, frame: CardFrame.glass, background: BackgroundStyle.glassMesh,
  ),
  ThemeSpec(
    id: 'vintage', number: 4, name: 'Classic Vintage Library',
    description: 'Warm browns, serif type, wooden bookshelves and paper textures.',
    primary: Color(0xFF4A2C17), secondary: Color(0xFF8B5A2B), accent: Color(0xFFC08A3E),
    lightBackground: Color(0xFFF3E9D2), darkBackground: Color(0xFF1E140C), lightSurface: Color(0xFFFBF5E6), darkSurface: Color(0xFF2B1D12),
    displayFont: 'Libre Baskerville', bodyFont: 'Lora', radius: 6, forced: Brightness.light,
    nav: NavStyle.masthead, home: HomeLayout.shelves, frame: CardFrame.paper, background: BackgroundStyle.paper,
  ),
  ThemeSpec(
    id: 'cyberpunk', number: 5, name: 'Neon Cyberpunk',
    description: 'Dark streets, electric blue & purple neon, glitchy motion.',
    primary: Color(0xFF00E5FF), secondary: Color(0xFFFF2BD6), accent: Color(0xFF00E5FF),
    lightBackground: Color(0xFFE0F7FA), darkBackground: Color(0xFF05030F), lightSurface: _white, darkSurface: Color(0xFF0E0A1F),
    displayFont: 'Orbitron', bodyFont: 'Rajdhani', radius: 2, forced: Brightness.dark,
    nav: NavStyle.sideRail, home: HomeLayout.neonGrid, frame: CardFrame.neon, background: BackgroundStyle.neonGrid, animationSpeed: 1.3, uppercaseTitles: true, letterSpacing: 1,
  ),
  ThemeSpec(
    id: 'pastel', number: 6, name: 'Soft Pastel',
    description: 'Soft colours, round shapes, friendly type, playful bounces.',
    primary: Color(0xFF6D5BD0), secondary: Color(0xFFF472B6), accent: Color(0xFF34D399),
    lightBackground: Color(0xFFFFF7FB), darkBackground: Color(0xFF1F1B2E), lightSurface: _white, darkSurface: Color(0xFF2A2540),
    displayFont: 'Quicksand', bodyFont: 'Nunito', radius: 28, forced: Brightness.light,
    nav: NavStyle.floatingPill, home: HomeLayout.bubbles, frame: CardFrame.pastel, background: BackgroundStyle.pastelBlobs, animationSpeed: 1.1,
  ),
  ThemeSpec(
    id: 'ecommerce', number: 7, name: 'Premium E-Commerce',
    description: 'Marketplace header, promo banners, filters and dense product grids.',
    primary: Color(0xFF1E3A8A), secondary: Color(0xFF2563EB), accent: Color(0xFFF97316),
    lightBackground: Color(0xFFF3F4F6), darkBackground: Color(0xFF0F172A), lightSurface: _white, darkSurface: Color(0xFF1E293B),
    displayFont: 'Roboto', bodyFont: 'Roboto', radius: 8, forced: Brightness.light,
    nav: NavStyle.marketplace, home: HomeLayout.marketplace, frame: CardFrame.market, background: BackgroundStyle.marketplace,
  ),
  ThemeSpec(
    id: 'cinematic', number: 8, name: 'Cinematic Dark Mode',
    description: 'Full-width featured banners, horizontal collections, dramatic fades.',
    primary: Color(0xFFE11D48), secondary: Color(0xFFE11D48), accent: Color(0xFFFBBF24),
    lightBackground: Color(0xFFF5F5F5), darkBackground: Color(0xFF0A0A0A), lightSurface: _white, darkSurface: Color(0xFF181818),
    displayFont: 'Bebas Neue', bodyFont: 'Inter', titleFont: 'Inter', radius: 6, forced: Brightness.dark,
    nav: NavStyle.overlay, home: HomeLayout.cinematicRows, frame: CardFrame.poster, background: BackgroundStyle.cinematic, letterSpacing: 0.5,
  ),
  ThemeSpec(
    id: 'aurora', number: 9, name: '3D Interactive Bookstore',
    description: 'The signature BookVerse look: 3D tilting covers, aurora light, animated shelves.',
    primary: Color(0xFF101828), secondary: Color(0xFF7C3AED), accent: Color(0xFFFBBF24),
    lightBackground: Color(0xFFF8FAFC), darkBackground: Color(0xFF0B1120), lightSurface: _white, darkSurface: Color(0xFF131C2E),
    displayFont: 'Playfair Display', bodyFont: 'Inter', titleFont: 'Poppins', radius: 16,
    nav: NavStyle.topBar, home: HomeLayout.sectionGrid, frame: CardFrame.book3d, background: BackgroundStyle.aurora,
  ),
  ThemeSpec(
    id: 'editorial', number: 10, name: 'Elegant Editorial',
    description: 'Magazine layouts, large serif headlines, artistic arrangements.',
    primary: Color(0xFF111111), secondary: Color(0xFFB91C1C), accent: Color(0xFFB91C1C),
    lightBackground: Color(0xFFFAF8F4), darkBackground: Color(0xFF121212), lightSurface: Color(0xFFFFFFFF), darkSurface: Color(0xFF1C1C1C),
    displayFont: 'DM Serif Display', bodyFont: 'Source Serif 4', titleFont: 'Montserrat', radius: 0, forced: Brightness.light,
    nav: NavStyle.masthead, home: HomeLayout.editorial, frame: CardFrame.editorial, background: BackgroundStyle.editorial,
  ),
];

/// Ten themes inspired by the 3D bookstores (same layouts and effects, new palettes and type).
const bookstoreThemes = <ThemeSpec>[
  ThemeSpec(
    id: 'oak_ember', number: 11, name: 'Oak & Ember',
    description: 'Fireside browns and amber glow from the Oak & Ember Bookshop.',
    primary: Color(0xFF5B3A1E), secondary: Color(0xFFFFA94D), accent: Color(0xFFFF7A1A),
    lightBackground: Color(0xFFF6ECDF), darkBackground: Color(0xFF1C110A), lightSurface: Color(0xFFFFF8EF), darkSurface: Color(0xFF2A1A10),
    displayFont: 'Libre Baskerville', bodyFont: 'Lora', radius: 8,
    nav: NavStyle.masthead, home: HomeLayout.shelves, frame: CardFrame.paper, background: BackgroundStyle.paper,
  ),
  ThemeSpec(
    id: 'orbital', number: 12, name: 'Orbital Station',
    description: 'Steel blue panels and teal lights from the Orbital Library.',
    primary: Color(0xFF5EEAD4), secondary: Color(0xFF9AA8C7), accent: Color(0xFF5EEAD4),
    lightBackground: Color(0xFFEFF3FA), darkBackground: Color(0xFF05060F), lightSurface: _white, darkSurface: Color(0xFF151A28),
    displayFont: 'Space Grotesk', bodyFont: 'Inter', radius: 14, forced: Brightness.dark,
    nav: NavStyle.floatingPill, home: HomeLayout.floatingGlass, frame: CardFrame.glass, background: BackgroundStyle.glassMesh,
  ),
  ThemeSpec(
    id: 'coral', number: 13, name: 'Coral Reef',
    description: 'Sea blues and coral pink from the underwater reading dome.',
    primary: Color(0xFF1E6F8C), secondary: Color(0xFFFF8FA3), accent: Color(0xFF7FD4F0),
    lightBackground: Color(0xFFEFF9FC), darkBackground: Color(0xFF032B43), lightSurface: _white, darkSurface: Color(0xFF0A3B55),
    displayFont: 'Quicksand', bodyFont: 'Nunito', radius: 22,
    nav: NavStyle.floatingPill, home: HomeLayout.bubbles, frame: CardFrame.pastel, background: BackgroundStyle.pastelBlobs,
  ),
  ThemeSpec(
    id: 'treetop', number: 14, name: 'Treetop Green',
    description: 'Leaf greens and bark browns from the treehouse store.',
    primary: Color(0xFF2F5D2A), secondary: Color(0xFF7DB257), accent: Color(0xFFFFE08A),
    lightBackground: Color(0xFFF3F8EE), darkBackground: Color(0xFF13210F), lightSurface: _white, darkSurface: Color(0xFF1E3318),
    displayFont: 'Merriweather', bodyFont: 'Nunito', radius: 14,
    nav: NavStyle.topBar, home: HomeLayout.sectionGrid, frame: CardFrame.soft, background: BackgroundStyle.aurora,
  ),
  ThemeSpec(
    id: 'frost', number: 15, name: 'Frost Archive',
    description: 'Ice white and glacier blue, crisp and calm.',
    primary: Color(0xFF0E7490), secondary: Color(0xFF7DD3FC), accent: Color(0xFF38BDF8),
    lightBackground: Color(0xFFF4FAFD), darkBackground: Color(0xFF0B2236), lightSurface: _white, darkSurface: Color(0xFF12304A),
    displayFont: 'Montserrat', bodyFont: 'Inter', radius: 18, forced: Brightness.light,
    nav: NavStyle.topBar, home: HomeLayout.minimalList, frame: CardFrame.flat, background: BackgroundStyle.plain, animationSpeed: 0.9,
  ),
  ThemeSpec(
    id: 'oasis', number: 16, name: 'Desert Oasis',
    description: 'Sand, terracotta and spring-water turquoise from the book bazaar.',
    primary: Color(0xFF8A4F23), secondary: Color(0xFF22D3EE), accent: Color(0xFFE5A86A),
    lightBackground: Color(0xFFFBF3E6), darkBackground: Color(0xFF2A1609), lightSurface: _white, darkSurface: Color(0xFF3B2312),
    displayFont: 'DM Serif Display', bodyFont: 'Poppins', radius: 12,
    nav: NavStyle.marketplace, home: HomeLayout.marketplace, frame: CardFrame.market, background: BackgroundStyle.marketplace,
  ),
  ThemeSpec(
    id: 'clockwork', number: 17, name: 'Clockwork Brass',
    description: 'Brass, copper and dark iron from the steam-powered library.',
    primary: Color(0xFFB08D57), secondary: Color(0xFFE0B252), accent: Color(0xFFE0B252),
    lightBackground: Color(0xFFF4EEE4), darkBackground: Color(0xFF14100B), lightSurface: _white, darkSurface: Color(0xFF221B13),
    displayFont: 'Cormorant Garamond', bodyFont: 'Rajdhani', radius: 4, forced: Brightness.dark,
    nav: NavStyle.masthead, home: HomeLayout.luxuryHero, frame: CardFrame.gold, background: BackgroundStyle.vignetteGold, letterSpacing: 0.6,
  ),
  ThemeSpec(
    id: 'sakura', number: 18, name: 'Sakura Paper',
    description: 'Blossom pink on paper white, quiet like a tea house.',
    primary: Color(0xFF7A3E2E), secondary: Color(0xFFF9A8D4), accent: Color(0xFFEC4899),
    lightBackground: Color(0xFFFDF8F3), darkBackground: Color(0xFF221420), lightSurface: _white, darkSurface: Color(0xFF2F1D2B),
    displayFont: 'Playfair Display', bodyFont: 'Lora', radius: 10, forced: Brightness.light,
    nav: NavStyle.masthead, home: HomeLayout.editorial, frame: CardFrame.editorial, background: BackgroundStyle.editorial,
  ),
  ThemeSpec(
    id: 'neon_stacks', number: 19, name: 'Neon Stacks',
    description: 'Magenta and cyan rain-soaked neon from the rooftop loft.',
    primary: Color(0xFFE879F9), secondary: Color(0xFF22D3EE), accent: Color(0xFFE879F9),
    lightBackground: Color(0xFFFBEFFF), darkBackground: Color(0xFF07040F), lightSurface: _white, darkSurface: Color(0xFF160F24),
    displayFont: 'Orbitron', bodyFont: 'Rajdhani', radius: 6, forced: Brightness.dark,
    nav: NavStyle.sideRail, home: HomeLayout.neonGrid, frame: CardFrame.neon, background: BackgroundStyle.neonGrid, animationSpeed: 1.2, uppercaseTitles: true, letterSpacing: 1,
  ),
  ThemeSpec(
    id: 'royal_athenaeum', number: 20, name: 'Royal Athenaeum',
    description: 'Crimson velvet, marble and gold leaf.',
    primary: Color(0xFF8C2F39), secondary: Color(0xFFD4AF37), accent: Color(0xFFD4AF37),
    lightBackground: Color(0xFFFAF6EF), darkBackground: Color(0xFF14080A), lightSurface: _white, darkSurface: Color(0xFF241014),
    displayFont: 'Cormorant Garamond', bodyFont: 'Montserrat', radius: 6,
    nav: NavStyle.overlay, home: HomeLayout.cinematicRows, frame: CardFrame.poster, background: BackgroundStyle.cinematic, uppercaseTitles: true, letterSpacing: 0.8,
  ),
];

/// All themes offered in the Theme Manager.
const List<ThemeSpec> themePresets = [...baseThemes, ...bookstoreThemes];

ThemeSpec themeById(String? id) => themePresets.firstWhere((t) => t.id == id, orElse: () => themePresets.firstWhere((t) => t.id == 'aurora'));

/// Theme-specific style values that widgets read via `Theme.of(context).extension<BookVerseStyle>()`.
class BookVerseStyle extends ThemeExtension<BookVerseStyle> {
  const BookVerseStyle(this.spec);
  final ThemeSpec spec;

  static ThemeSpec of(BuildContext context) => Theme.of(context).extension<BookVerseStyle>()?.spec ?? themeById('aurora');

  @override
  BookVerseStyle copyWith({ThemeSpec? spec}) => BookVerseStyle(spec ?? this.spec);

  @override
  BookVerseStyle lerp(BookVerseStyle? other, double t) => t < 0.5 ? this : (other ?? this);
}
