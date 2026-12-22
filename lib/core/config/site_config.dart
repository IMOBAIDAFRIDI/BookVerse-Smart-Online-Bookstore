import 'dart:convert';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../services/firebase_providers.dart';
import '../theme/theme_controller.dart';

/// Central, database-driven configuration (Firestore `siteConfig/live`).
///
/// Admins edit `siteConfig/draft` in the CMS and publish it; every visitor's
/// app picks up the published copy live (snapshot listener) – no rebuild or
/// redeploy. The last copy is saved on the device so the splash, theme and
/// branding are right from the very first frame of the next launch.
class SiteConfig {
  const SiteConfig(this.raw);
  final Map<String, dynamic> raw;

  static const empty = SiteConfig({});

  Map<String, dynamic> _m(String k) => (raw[k] as Map?)?.cast<String, dynamic>() ?? const {};
  T _v<T>(Map<String, dynamic> m, String k, T d) {
    final v = m[k];
    if (v is T) return v;
    if (d is double && v is num) return v.toDouble() as T;
    if (d is int && v is num) return v.toInt() as T;
    return d;
  }

  // ---------------------------------------------------------------- branding
  Map<String, dynamic> get branding => _m('branding');
  String get appName => _v(branding, 'app_name', 'BookVerse');
  String get tagline => _v(branding, 'tagline', 'Every Book Opens a New World.');
  String get description => _v(branding, 'description', 'Smart Online Bookstore – hard copies and instant PDFs.');
  String? get logoUrl => _nonEmpty(branding['logo_url']);
  String? get faviconUrl => _nonEmpty(branding['favicon_url']);
  String? get splashLogoUrl => _nonEmpty(branding['splash_logo_url']) ?? logoUrl;

  /// Admin wording overrides {original text: replacement} (CMS → Words & texts).
  Map<String, String> get texts => {
    for (final e in ((raw['texts'] as Map?) ?? const {}).entries)
      if ('${e.value}'.trim().isNotEmpty) '${e.key}': '${e.value}',
  };

  /// Word swaps applied everywhere {old word: new word}.
  Map<String, String> get words => {
    for (final e in ((raw['words'] as Map?) ?? const {}).entries)
      if ('${e.key}'.trim().isNotEmpty) '${e.key}': '${e.value}',
  };

  /// Live website address chosen in Admin → Website address (null = default).
  String? get domainUrl => _nonEmpty((raw['domain'] as Map?)?['url']);

  // ---------------------------------------------------------------- splash
  Map<String, dynamic> get splash => _m('splash');
  bool get splashEnabled => _v(splash, 'enabled', true);
  int get splashMs => _v(splash, 'duration_ms', 5000).clamp(1000, 10000);
  String get splashStyle => _v(splash, 'style', 'cinematic'); // cinematic | minimal | particles

  // ---------------------------------------------------------------- theme
  Map<String, dynamic> get theme => _m('theme');
  String get webTheme => _v(theme, 'web', 'aurora');
  String get appTheme => _v(theme, 'app', 'aurora');
  List<Map<String, dynamic>> get themeSchedule =>
      ((theme['schedule'] as List?) ?? const []).whereType<Map>().map((e) => e.cast<String, dynamic>()).toList();
  Map<String, dynamic> themeOverrides(String id) => ((theme['overrides'] as Map?)?[id] as Map?)?.cast<String, dynamic>() ?? const {};

  /// The theme in force now for this platform: the latest schedule entry that
  /// has started wins over the manually activated one.
  String activeTheme({DateTime? now}) {
    final platform = kIsWeb ? 'web' : 'app';
    var id = platform == 'web' ? webTheme : appTheme;
    DateTime? latest;
    final t = now ?? DateTime.now();
    for (final s in themeSchedule) {
      final at = DateTime.tryParse('${s['start_at']}');
      final p = '${s['platform'] ?? 'both'}';
      if (at == null || at.isAfter(t) || (p != 'both' && p != platform)) continue;
      if (latest == null || at.isAfter(latest)) {
        latest = at;
        id = '${s['theme']}';
      }
    }
    return id;
  }

  // ---------------------------------------------------------------- design
  Map<String, dynamic> get design => _m('design');
  double get animationSpeed => _v(design, 'animation_speed', 1.0).clamp(0.25, 3.0);
  List<String> get homeSectionOrder => ((design['home_sections'] as List?) ?? const []).map((e) => '$e').toList();
  /// 3D space home explorer: off | galaxy | planets | warp (Admin → Themes).
  String get spaceHome => _v(design, 'space_home', 'galaxy');
  /// aurora = only on the 3D Interactive Bookstore theme, all = every theme.
  /// Navbar look: auto (follows the space style) | simple | dock | galaxy | planets | warp
  /// Robot World character: human | robot
  String get worldAvatar => _v(design, 'world_avatar', 'robot');
  /// Universe World admin settings (event, quests, rewards, multiplayer…).
  Map<String, dynamic> get universe => Map<String, dynamic>.from((design['universe'] as Map?) ?? const {});
  String get navStyle => _v(design, 'nav_style', 'auto');
  /// Footer look: auto | simple | galaxy | planets | warp
  String get footerStyle => _v(design, 'footer_style', 'auto');
  String get spaceScope => _v(design, 'space_scope', 'aurora');
  bool sectionVisible(String id) => ((design['hidden_sections'] as List?) ?? const []).contains(id) == false;

  // ---------------------------------------------------------------- content
  Map<String, dynamic> get pages => _m('pages');
  String? page(String id) => _nonEmpty((pages[id] as Map?)?['body']);
  String? pageTitle(String id) => _nonEmpty((pages[id] as Map?)?['title']);
  List<Map<String, dynamic>> get faqs => ((raw['faqs'] as List?) ?? const []).whereType<Map>().map((e) => e.cast<String, dynamic>()).toList();
  Map<String, dynamic> get social => _m('social');
  Map<String, dynamic> get contact => _m('contact');
  String get contactEmail => _v(contact, 'email', 'bookverse.co.pk@gmail.com');
  String get contactPhone => _v(contact, 'phone', '');
  String get contactAddress => _v(contact, 'address', 'Karachi, Pakistan');

  // ---------------------------------------------------------------- features / maintenance / seo
  Map<String, dynamic> get features => _m('features');
  bool feature(String id) => _v(features, id, true);
  Map<String, dynamic> get maintenance => _m('maintenance');
  bool get maintenanceOn => _v(maintenance, 'enabled', false);
  String get maintenanceMessage => _v(maintenance, 'message', 'We are improving BookVerse. Please check back shortly.');
  Map<String, dynamic> get seo => _m('seo');

  // ---------------------------------------------------------------- refunds
  Map<String, dynamic> get refund => _m('refund');
  double get pdfDeduction => _v(refund, 'pdf_deduction_percent', 10.0);
  double get hardDeduction => _v(refund, 'hard_deduction_percent', 25.0);
  int get pdfWindowDays => _v(refund, 'pdf_window_days', 7);
  int get hardWindowDays => _v(refund, 'hard_window_days', 7);

  int get version => _v(raw, 'version', 0);

  static String? _nonEmpty(Object? v) => v is String && v.trim().isNotEmpty ? v.trim() : null;
}

const _cacheKey = 'site_config_v1';

/// Live published configuration. Starts from the device copy (instant) and
/// follows Firestore for changes.
final siteConfigProvider = StreamProvider<SiteConfig>((ref) async* {
  final prefs = ref.read(sharedPrefsProvider);
  final saved = prefs.getString(_cacheKey);
  if (saved != null) {
    try {
      yield SiteConfig((jsonDecode(saved) as Map).cast<String, dynamic>());
    } catch (_) {}
  } else {
    yield SiteConfig.empty;
  }
  await for (final d in ref.watch(firestoreProvider).doc('siteConfig/live').snapshots()) {
    final data = d.data() ?? const <String, dynamic>{};
    try {
      prefs.setString(_cacheKey, jsonEncode(data, toEncodable: (o) => o.toString()));
    } catch (_) {}
    yield SiteConfig(data);
  }
});

/// Admin preview: when set, the whole app renders with this (draft) config
/// instead of the published one – only on the admin's own screen.
final configPreviewProvider = NotifierProvider<ConfigPreview, SiteConfig?>(ConfigPreview.new);

class ConfigPreview extends Notifier<SiteConfig?> {
  @override
  SiteConfig? build() => null;
  void set(SiteConfig? c) => state = c;
}

/// What the UI should use: preview (admin only) or the live config.
final configProvider = Provider<SiteConfig>((ref) {
  final preview = ref.watch(configPreviewProvider);
  if (preview != null) return preview;
  // until the stream's first event, use this device's saved copy (never a blank default for a frame)
  final live = ref.watch(siteConfigProvider).value;
  if (live != null) return live;
  try {
    return savedSiteConfig(ref.read(sharedPrefsProvider));
  } catch (_) {
    return SiteConfig.empty; // tests / no device storage
  }
});

/// Synchronous read of the device copy (used before the first frame).
SiteConfig savedSiteConfig(dynamic prefs) {
  final s = prefs.getString(_cacheKey) as String?;
  if (s == null) return SiteConfig.empty;
  try {
    return SiteConfig((jsonDecode(s) as Map).cast<String, dynamic>());
  } catch (_) {
    return SiteConfig.empty;
  }
}
