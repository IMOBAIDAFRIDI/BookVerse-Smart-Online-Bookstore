import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../config/site_config.dart';
import 'themes.dart';

/// Re-evaluates scheduled theme changes once a minute while the app is open.
final _minuteTick = StreamProvider<int>((ref) => Stream.periodic(const Duration(minutes: 1), (i) => i));

/// `?previewTheme=<id>` (used by the admin's device previews) forces a theme
/// for that browser tab only.
final String? _urlPreviewTheme = Uri.base.queryParameters['previewTheme'];

/// Admin "preview on this device": shows a theme only on the admin's own screen.
final localThemePreviewProvider = NotifierProvider<LocalThemePreview, ThemeSpec?>(LocalThemePreview.new);

class LocalThemePreview extends Notifier<ThemeSpec?> {
  @override
  ThemeSpec? build() => null;
  void set(ThemeSpec? s) => state = s;
}

/// The theme the whole front end renders with right now.
final activeThemeSpecProvider = Provider<ThemeSpec>((ref) {
  final local = ref.watch(localThemePreviewProvider);
  if (local != null) return local;
  ref.watch(_minuteTick);
  final cfg = ref.watch(configProvider);
  final id = _urlPreviewTheme ?? cfg.activeTheme();
  return themeById(id).withOverrides(cfg.themeOverrides(themeById(id).id));
});
