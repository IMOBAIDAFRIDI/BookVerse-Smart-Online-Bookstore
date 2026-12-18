import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/config/site_config.dart';
import '../../../core/errors/app_exception.dart';
import '../../../core/theme/active_theme.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/themes.dart';
import '../../../core/widgets/common.dart';
import '../../../core/widgets/web_frame/web_frame.dart';
import '../data/cms_repository.dart';
import 'admin_shell.dart';
import '../../../core/animations/space_fx.dart';

Future<void> _act(BuildContext context, Future<void> Function() f, String ok) async {
  try {
    await f();
    if (context.mounted) showAppSnack(context, ok);
  } catch (e) {
    if (context.mounted) showAppSnack(context, AppException.from(e).message, error: true);
  }
}

String _hex(Color c) => '#${(c.toARGB32() & 0xFFFFFF).toRadixString(16).padLeft(6, '0').toUpperCase()}';

/// Saves the theme section of the draft config and publishes it at once,
/// so the website and app switch live (no rebuild or redeploy).
Future<void> _saveTheme(WidgetRef ref, Map<String, dynamic> theme, String note) async {
  final repo = ref.read(cmsRepositoryProvider);
  await repo.saveSection('theme', theme);
  await repo.publish(note: note);
}

Map<String, dynamic> _themeMap(SiteConfig c) => Map<String, dynamic>.from(c.theme);

/// Admin → Themes: view, preview (desktop / tablet / mobile), activate per
/// platform, customise, reset, restore the previous theme and schedule changes.
class AdminThemesScreen extends ConsumerWidget {
  const AdminThemesScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final live = ref.watch(siteConfigProvider).value ?? SiteConfig.empty;
    final t = Theme.of(context).textTheme;
    final history = ((live.theme['history'] as List?) ?? const []).whereType<Map>().toList();
    return AdminPage(
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Wrap(
              spacing: 24,
              runSpacing: 12,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                _ActiveChip('Website', themeById(live.webTheme).name, Icons.language_rounded),
                _ActiveChip('Mobile app', themeById(live.appTheme).name, Icons.phone_android_rounded),
                if (history.isNotEmpty)
                  OutlinedButton.icon(
                    icon: const Icon(Icons.history_rounded),
                    label: Text('Restore previous (${themeById('${history.first['web']}').name} / ${themeById('${history.first['app']}').name})'),
                    onPressed: () => _act(context, () async {
                      final m = _themeMap(live);
                      final prev = history.first;
                      m['history'] = [{'web': live.webTheme, 'app': live.appTheme, 'at': DateTime.now().toUtc().toIso8601String()}, ...history.skip(1)].take(10).toList();
                      m['web'] = prev['web'];
                      m['app'] = prev['app'];
                      await _saveTheme(ref, m, 'Restored previous theme');
                    }, 'Previous themes restored'),
                  ),
                Text('Changes apply live to every visitor – no rebuild or reinstall needed.', style: t.bodySmall?.copyWith(color: AppColors.muted)),
              ],
            ),
          ),
        ),
        const SizedBox(height: 16),
        _ThemeGallery(live: live),
        const SizedBox(height: 20),
        _ScheduleCard(live: live),
      ],
    );
  }
}

class _ActiveChip extends StatelessWidget {
  const _ActiveChip(this.label, this.value, this.icon);
  final String label, value;
  final IconData icon;
  @override
  Widget build(BuildContext context) => Row(mainAxisSize: MainAxisSize.min, children: [
    Icon(icon, color: AppColors.secondary),
    const SizedBox(width: 8),
    Text('$label: ', style: const TextStyle(fontWeight: FontWeight.w600)),
    Text(value),
  ]);
}

class _ThemeCard extends ConsumerWidget {
  const _ThemeCard({super.key, required this.base, required this.live});
  final ThemeSpec base;
  final SiteConfig live;

  Future<void> _activate(BuildContext context, WidgetRef ref, String platform) => _act(context, () async {
    final m = _themeMap(live);
    final history = ((m['history'] as List?) ?? const []).toList();
    m['history'] = [{'web': live.webTheme, 'app': live.appTheme, 'at': DateTime.now().toUtc().toIso8601String()}, ...history].take(10).toList();
    if (platform != 'app') m['web'] = base.id;
    if (platform != 'web') m['app'] = base.id;
    await _saveTheme(ref, m, 'Activated theme ${base.name} ($platform)');
  }, '${base.name} is now live on ${platform == 'both' ? 'the website and app' : platform == 'web' ? 'the website' : 'the app'}');

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final spec = base.withOverrides(live.themeOverrides(base.id));
    final customised = live.themeOverrides(base.id).isNotEmpty;
    final onWeb = live.webTheme == base.id, onApp = live.appTheme == base.id;
    final t = Theme.of(context).textTheme;
    return Card(
      clipBehavior: Clip.antiAlias,
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        SizedBox(height: 190, child: ThemeThumbnail(spec: spec)),
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 12, 14, 4),
          child: Row(children: [
            Text('${base.number.toString().padLeft(2, '0')}  ', style: t.titleMedium?.copyWith(color: AppColors.muted)),
            Expanded(child: Text(base.name, style: t.titleMedium)),
            if (onWeb) const Padding(padding: EdgeInsets.only(left: 4), child: StatusChip('web live')),
            if (onApp) const Padding(padding: EdgeInsets.only(left: 4), child: StatusChip('app live')),
          ]),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14),
          child: Text(base.description + (customised ? '  (customised)' : ''), style: t.bodySmall?.copyWith(color: AppColors.muted)),
        ),
        Padding(
          padding: const EdgeInsets.all(10),
          child: Wrap(spacing: 6, runSpacing: 6, children: [
            OutlinedButton.icon(onPressed: () => showDialog<void>(context: context, builder: (_) => _PreviewDialog(spec: spec)), icon: const Icon(Icons.devices_rounded, size: 18), label: const Text('Preview')),
            PopupMenuButton<String>(
              tooltip: 'Activate',
              onSelected: (p) => _activate(context, ref, p),
              itemBuilder: (_) => const [
                PopupMenuItem(value: 'both', child: Text('Website + app')),
                PopupMenuItem(value: 'web', child: Text('Website only')),
                PopupMenuItem(value: 'app', child: Text('Mobile app only')),
              ],
              child: IgnorePointer(child: FilledButton.icon(onPressed: () {}, icon: const Icon(Icons.bolt_rounded, size: 18), label: const Text('Activate'))),
            ),
            IconButton(tooltip: 'Customise colours, fonts & animation', onPressed: () => showDialog<void>(context: context, builder: (_) => _CustomiseDialog(base: base, live: live)), icon: const Icon(Icons.tune_rounded)),
          ]),
        ),
      ]),
    );
  }
}

/// A small, real rendering of the theme: background, nav, cards and type.
class ThemeThumbnail extends StatelessWidget {
  const ThemeThumbnail({super.key, required this.spec});
  final ThemeSpec spec;

  @override
  Widget build(BuildContext context) {
    final dark = spec.forced == Brightness.dark || (spec.forced == null && Theme.of(context).brightness == Brightness.dark);
    final bg = dark ? spec.darkBackground : spec.lightBackground;
    final fg = dark ? Colors.white : spec.primary;
    final surface = dark ? (spec.darkSurface.a < 1 ? Color.alphaBlend(spec.darkSurface, bg) : spec.darkSurface) : spec.lightSurface;
    TextStyle font(String f, double size, {FontWeight w = FontWeight.w700, Color? c}) {
      try {
        return GoogleFonts.getFont(f, fontSize: size, fontWeight: w, color: c ?? fg);
      } catch (_) {
        return TextStyle(fontSize: size, fontWeight: w, color: c ?? fg);
      }
    }

    final r = BorderRadius.circular(spec.radius / 3);
    Widget book(int i) => Expanded(
      child: Container(
        margin: const EdgeInsets.symmetric(horizontal: 4),
        decoration: BoxDecoration(
          borderRadius: r,
          gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [[spec.secondary, spec.accent, spec.primary][i % 3], [spec.secondary, spec.accent, spec.primary][(i + 1) % 3].withValues(alpha: 0.6)]),
          border: spec.frame == CardFrame.neon || spec.frame == CardFrame.gold ? Border.all(color: spec.accent) : null,
          boxShadow: spec.frame == CardFrame.neon ? [BoxShadow(color: spec.accent.withValues(alpha: 0.6), blurRadius: 8)] : [const BoxShadow(color: Color(0x33000000), blurRadius: 6, offset: Offset(0, 3))],
        ),
      ),
    );
    final nav = switch (spec.nav) {
      NavStyle.masthead => Column(children: [
        Text('BookVerse', style: font(spec.displayFont, 14)),
        const SizedBox(height: 3),
        Row(mainAxisAlignment: MainAxisAlignment.center, children: [for (final s in ['HOME', 'SEARCH', 'LIBRARY']) Padding(padding: const EdgeInsets.symmetric(horizontal: 5), child: Text(s, style: font(spec.bodyFont, 6, w: FontWeight.w600)))]),
        Divider(height: 8, color: fg.withValues(alpha: 0.6)),
      ]),
      NavStyle.marketplace => Container(
        color: spec.primary,
        padding: const EdgeInsets.all(5),
        child: Row(children: [Text('BookVerse', style: font(spec.bodyFont, 9, c: Colors.white)), const SizedBox(width: 6), Expanded(child: Container(height: 12, decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(3)))), const SizedBox(width: 4), Container(width: 18, height: 12, color: spec.accent)]),
      ),
      NavStyle.floatingPill => Center(child: Container(width: 140, height: 16, decoration: BoxDecoration(color: Colors.white.withValues(alpha: dark ? 0.15 : 0.8), borderRadius: BorderRadius.circular(20), border: Border.all(color: Colors.white30)))),
      NavStyle.sideRail => const SizedBox(),
      NavStyle.overlay => Row(children: [Text('BOOKVERSE', style: font(spec.displayFont, 11, c: spec.secondary)), const Spacer(), Text('Home  Search', style: font(spec.bodyFont, 6, c: Colors.white70))]),
      NavStyle.topBar => Row(children: [Container(width: 12, height: 12, decoration: BoxDecoration(color: spec.secondary, borderRadius: BorderRadius.circular(3))), const SizedBox(width: 4), Text('BookVerse', style: font(spec.bodyFont, 9)), const Spacer(), Container(width: 26, height: 10, decoration: BoxDecoration(color: spec.secondary, borderRadius: BorderRadius.circular(spec.radius / 4)))]),
    };
    final content = Padding(
      padding: const EdgeInsets.all(10),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        nav,
        const SizedBox(height: 8),
        Text(spec.uppercaseTitles ? 'EVERY BOOK OPENS A WORLD' : 'Every book opens a world', style: font(spec.displayFont, 13)),
        const SizedBox(height: 2),
        Text('Hard copies & instant PDFs', style: font(spec.bodyFont, 7.5, w: FontWeight.w400, c: fg.withValues(alpha: 0.7))),
        const SizedBox(height: 8),
        Expanded(child: Row(children: [for (var i = 0; i < 4; i++) book(i)])),
        const SizedBox(height: 8),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
          decoration: BoxDecoration(color: surface, borderRadius: r, border: Border.all(color: fg.withValues(alpha: 0.12))),
          child: Row(mainAxisSize: MainAxisSize.min, children: [Text('Rs. 1,900 ', style: font(spec.bodyFont, 8)), Text('Buy now', style: font(spec.bodyFont, 7, c: spec.secondary))]),
        ),
      ]),
    );
    return Container(
      color: bg,
      child: Stack(fit: StackFit.expand, children: [
        if (spec.background == BackgroundStyle.glassMesh || spec.background == BackgroundStyle.aurora || spec.background == BackgroundStyle.pastelBlobs)
          DecoratedBox(decoration: BoxDecoration(gradient: RadialGradient(center: const Alignment(-0.6, -0.6), radius: 1.2, colors: [spec.secondary.withValues(alpha: 0.35), Colors.transparent]))),
        if (spec.background == BackgroundStyle.neonGrid)
          DecoratedBox(decoration: BoxDecoration(gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Colors.transparent, spec.secondary.withValues(alpha: 0.25)]))),
        if (spec.nav == NavStyle.sideRail)
          Row(children: [Container(width: 22, decoration: BoxDecoration(color: surface, border: Border(right: BorderSide(color: spec.accent)))), Expanded(child: content)])
        else
          content,
      ]),
    );
  }
}

class _PreviewDialog extends ConsumerStatefulWidget {
  const _PreviewDialog({required this.spec});
  final ThemeSpec spec;
  @override
  ConsumerState<_PreviewDialog> createState() => _PreviewDialogState();
}

class _PreviewDialogState extends ConsumerState<_PreviewDialog> {
  String _device = 'desktop';
  static const _sizes = {'desktop': Size(1280, 800), 'tablet': Size(820, 1180), 'mobile': Size(390, 844)};

  @override
  Widget build(BuildContext context) {
    final size = _sizes[_device]!;
    final origin = Uri.base.origin;
    final url = '$origin/?previewTheme=${widget.spec.id}&nosplash=1#/home';
    return Dialog(
      insetPadding: const EdgeInsets.all(20),
      child: SizedBox(
        width: 1400,
        height: 900,
        child: Column(children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 10, 8, 6),
            child: Row(children: [
              Expanded(child: Text('Preview: ${widget.spec.name}', style: Theme.of(context).textTheme.titleMedium)),
              SegmentedButton<String>(
                segments: const [
                  ButtonSegment(value: 'desktop', icon: Icon(Icons.desktop_windows_rounded), label: Text('Desktop')),
                  ButtonSegment(value: 'tablet', icon: Icon(Icons.tablet_mac_rounded), label: Text('Tablet')),
                  ButtonSegment(value: 'mobile', icon: Icon(Icons.phone_iphone_rounded), label: Text('Mobile')),
                ],
                selected: {_device},
                onSelectionChanged: (s) => setState(() => _device = s.first),
              ),
              const SizedBox(width: 8),
              TextButton.icon(
                onPressed: () {
                  ref.read(localThemePreviewProvider.notifier).set(widget.spec);
                  Navigator.pop(context);
                  context.go('/home');
                },
                icon: const Icon(Icons.open_in_full_rounded),
                label: const Text('Preview on this device'),
              ),
              IconButton(tooltip: 'Close', onPressed: () => Navigator.pop(context), icon: const Icon(Icons.close_rounded)),
            ]),
          ),
          const Divider(height: 1),
          Expanded(
            child: Container(
              color: const Color(0xFF1F2937),
              padding: const EdgeInsets.all(16),
              child: Center(
                child: FittedBox(
                  child: Container(
                    width: size.width,
                    height: size.height,
                    decoration: BoxDecoration(border: Border.all(color: Colors.black, width: _device == 'desktop' ? 6 : 14), borderRadius: BorderRadius.circular(_device == 'desktop' ? 8 : 36)),
                    clipBehavior: Clip.antiAlias,
                    child: WebFrame(key: ValueKey('$url$_device'), url: url),
                  ),
                ),
              ),
            ),
          ),
        ]),
      ),
    );
  }
}

class _CustomiseDialog extends ConsumerStatefulWidget {
  const _CustomiseDialog({required this.base, required this.live});
  final ThemeSpec base;
  final SiteConfig live;
  @override
  ConsumerState<_CustomiseDialog> createState() => _CustomiseDialogState();
}

class _CustomiseDialogState extends ConsumerState<_CustomiseDialog> {
  late final Map<String, dynamic> _o = Map<String, dynamic>.from(widget.live.themeOverrides(widget.base.id));
  late final _hexes = {
    for (final k in ['primary', 'secondary', 'accent', 'light_background', 'dark_background'])
      k: TextEditingController(text: '${_o[k] ?? _hex(switch (k) {
        'primary' => widget.base.primary,
        'secondary' => widget.base.secondary,
        'accent' => widget.base.accent,
        'light_background' => widget.base.lightBackground,
        _ => widget.base.darkBackground,
      })}'),
  };

  @override
  void dispose() {
    for (final c in _hexes.values) {
      c.dispose();
    }
    super.dispose();
  }

  ThemeSpec get _spec {
    final o = {..._o, for (final e in _hexes.entries) e.key: e.value.text.trim().toUpperCase()};
    return widget.base.withOverrides(o);
  }

  Future<void> _save({bool reset = false}) async {
    final m = _themeMap(widget.live);
    final ov = Map<String, dynamic>.from((m['overrides'] as Map?) ?? const {});
    if (reset) {
      ov.remove(widget.base.id);
    } else {
      for (final e in _hexes.entries) {
        final v = e.value.text.trim().toUpperCase();
        if (RegExp(r'^#[0-9A-F]{6}$').hasMatch(v)) _o[e.key] = v;
      }
      ov[widget.base.id] = _o;
    }
    m['overrides'] = ov;
    await _act(context, () => _saveTheme(ref, m, '${reset ? 'Reset' : 'Customised'} theme ${widget.base.name}'), reset ? 'Theme reset to its defaults' : 'Theme customisation saved');
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final spec = _spec;
    Widget colorField(String k, String label) => SizedBox(
      width: 190,
      child: TextField(
        controller: _hexes[k],
        onChanged: (_) => setState(() {}),
        decoration: InputDecoration(
          labelText: label,
          prefixIcon: Padding(
            padding: const EdgeInsets.all(12),
            child: Container(width: 18, height: 18, decoration: BoxDecoration(color: AppColors.fromHex(_hexes[k]!.text.trim(), fallback: Colors.transparent), shape: BoxShape.circle, border: Border.all(color: Colors.black26))),
          ),
        ),
      ),
    );
    Widget fontField(String k, String label, String current) => SizedBox(
      width: 230,
      child: DropdownButtonFormField<String>(
        initialValue: _o[k] as String? ?? current,
        decoration: InputDecoration(labelText: label),
        items: [for (final f in fontChoices) DropdownMenuItem(value: f, child: Text(f))],
        onChanged: (v) => setState(() => _o[k] = v),
      ),
    );
    return AlertDialog(
      title: Text('Customise ${widget.base.name}'),
      content: SizedBox(
        width: 760,
        child: SingleChildScrollView(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            SizedBox(height: 200, child: ClipRRect(borderRadius: BorderRadius.circular(12), child: ThemeThumbnail(spec: spec))),
            const SizedBox(height: 16),
            Text('Colours', style: Theme.of(context).textTheme.titleSmall),
            const SizedBox(height: 8),
            Wrap(spacing: 12, runSpacing: 12, children: [
              colorField('primary', 'Primary'),
              colorField('secondary', 'Secondary / brand'),
              colorField('accent', 'Accent'),
              colorField('light_background', 'Light background'),
              colorField('dark_background', 'Dark background'),
            ]),
            const SizedBox(height: 16),
            Text('Typography', style: Theme.of(context).textTheme.titleSmall),
            const SizedBox(height: 8),
            Wrap(spacing: 12, runSpacing: 12, children: [
              fontField('display_font', 'Headings font', widget.base.displayFont),
              fontField('body_font', 'Body font', widget.base.bodyFont),
            ]),
            const SizedBox(height: 16),
            Text('Corner radius: ${spec.radius.round()} px', style: Theme.of(context).textTheme.titleSmall),
            Slider(value: spec.radius, min: 0, max: 32, divisions: 32, onChanged: (v) => setState(() => _o['radius'] = v.roundToDouble())),
            Text('Animation speed: ${spec.animationSpeed.toStringAsFixed(2)}×', style: Theme.of(context).textTheme.titleSmall),
            Slider(value: spec.animationSpeed, min: 0.25, max: 3, divisions: 11, onChanged: (v) => setState(() => _o['animation_speed'] = double.parse(v.toStringAsFixed(2)))),
            Text('Layout, navigation and card design are part of the theme; pick another theme for a different layout.', style: Theme.of(context).textTheme.bodySmall?.copyWith(color: AppColors.muted)),
          ]),
        ),
      ),
      actions: [
        TextButton(onPressed: () => _save(reset: true), child: const Text('Reset to default')),
        TextButton(
          onPressed: () {
            ref.read(localThemePreviewProvider.notifier).set(_spec);
            Navigator.pop(context);
            context.go('/home');
          },
          child: const Text('Preview'),
        ),
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
        FilledButton(onPressed: _save, child: const Text('Save & publish')),
      ],
    );
  }
}

class _ScheduleCard extends ConsumerWidget {
  const _ScheduleCard({required this.live});
  final SiteConfig live;

  Future<void> _add(BuildContext context, WidgetRef ref) async {
    var theme = themePresets.first.id;
    var platform = 'both';
    final now = DateTime.now();
    final date = await showDatePicker(context: context, firstDate: now, lastDate: now.add(const Duration(days: 365)), initialDate: now);
    if (date == null || !context.mounted) return;
    final time = await showTimePicker(context: context, initialTime: TimeOfDay.fromDateTime(now.add(const Duration(hours: 1))));
    if (time == null || !context.mounted) return;
    final at = DateTime(date.year, date.month, date.day, time.hour, time.minute);
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, set) => AlertDialog(
          title: Text('Schedule for ${DateFormat('d MMM yyyy, h:mm a').format(at)}'),
          content: Column(mainAxisSize: MainAxisSize.min, children: [
            DropdownButtonFormField<String>(initialValue: theme, decoration: const InputDecoration(labelText: 'Theme'), items: [for (final p in themePresets) DropdownMenuItem(value: p.id, child: Text(p.name))], onChanged: (v) => set(() => theme = v!)),
            const SizedBox(height: 12),
            DropdownButtonFormField<String>(
              initialValue: platform,
              decoration: const InputDecoration(labelText: 'Apply to'),
              items: const [DropdownMenuItem(value: 'both', child: Text('Website + app')), DropdownMenuItem(value: 'web', child: Text('Website')), DropdownMenuItem(value: 'app', child: Text('Mobile app'))],
              onChanged: (v) => set(() => platform = v!),
            ),
          ]),
          actions: [TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')), FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Schedule'))],
        ),
      ),
    );
    if (ok != true || !context.mounted) return;
    final m = _themeMap(live);
    m['schedule'] = [...live.themeSchedule, {'theme': theme, 'platform': platform, 'start_at': at.toUtc().toIso8601String()}];
    await _act(context, () => _saveTheme(ref, m, 'Scheduled theme $theme'), 'Theme change scheduled');
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final items = live.themeSchedule;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Expanded(child: Text('Scheduled theme changes', style: Theme.of(context).textTheme.titleMedium)),
            FilledButton.tonalIcon(onPressed: () => _add(context, ref), icon: const Icon(Icons.schedule_rounded), label: const Text('Schedule a change')),
          ]),
          const SizedBox(height: 4),
          Text('At the chosen time every visitor switches automatically (e.g. a festive theme for Eid). The latest started entry wins over the activated theme; delete it to go back.', style: Theme.of(context).textTheme.bodySmall?.copyWith(color: AppColors.muted)),
          const SizedBox(height: 8),
          if (items.isEmpty) const Padding(padding: EdgeInsets.all(8), child: Text('Nothing scheduled')),
          for (var i = 0; i < items.length; i++)
            ListTile(
              leading: Icon(DateTime.tryParse('${items[i]['start_at']}')?.isBefore(DateTime.now()) == true ? Icons.check_circle_rounded : Icons.schedule_rounded),
              title: Text('${themeById('${items[i]['theme']}').name} → ${items[i]['platform'] == 'both' ? 'website + app' : items[i]['platform']}'),
              subtitle: Text(DateFormat('d MMM yyyy, h:mm a').format(DateTime.tryParse('${items[i]['start_at']}')?.toLocal() ?? DateTime.now())),
              trailing: IconButton(
                tooltip: 'Delete',
                icon: const Icon(Icons.delete_outline_rounded),
                onPressed: () => _act(context, () async {
                  final m = _themeMap(live);
                  m['schedule'] = [...items]..removeAt(i);
                  await _saveTheme(ref, m, 'Removed a scheduled theme change');
                }, 'Scheduled change removed'),
              ),
            ),
        ]),
      ),
    );
  }
}

/// Admin chooses the 3D space home explorer (Galaxy Ring / Planet System /
/// Warp Corridor / off) and where it applies; published live immediately.
class _SpaceHomeCard extends ConsumerWidget {
  const _SpaceHomeCard({required this.live});
  final SiteConfig live;

  Future<void> _save(BuildContext context, WidgetRef ref, {String? mode, String? scope, String? navStyle, String? footerStyle, String? avatar, Map<String, dynamic>? universe}) => _act(context, () async {
    final repo = ref.read(cmsRepositoryProvider);
    final design = Map<String, dynamic>.from(live.design);
    if (mode != null) design['space_home'] = mode;
    if (scope != null) design['space_scope'] = scope;
    if (navStyle != null) design['nav_style'] = navStyle;
    if (footerStyle != null) design['footer_style'] = footerStyle;
    if (avatar != null) design['world_avatar'] = avatar;
    if (universe != null) design['universe'] = {...live.universe, ...universe};
    await repo.saveSection('design', design);
    await repo.publish(note: 'Space ${design['space_home'] ?? 'galaxy'} · nav ${design['nav_style'] ?? 'auto'} · footer ${design['footer_style'] ?? 'auto'}');
  }, 'Updated live for every visitor');

  static const _engineIcon = {SpaceStyle.galaxy: Icons.blur_circular_rounded, SpaceStyle.planets: Icons.public_rounded, SpaceStyle.warp: Icons.rocket_launch_rounded};
  static const _engineName = {SpaceStyle.galaxy: 'Ring engine', SpaceStyle.planets: 'Orbit engine', SpaceStyle.warp: 'Tunnel engine'};

  Widget _grid(BuildContext context, List<Widget> children) => LayoutBuilder(builder: (context, box) {
    final cols = (box.maxWidth / 250).floor().clamp(1, 5);
    final w = (box.maxWidth - (cols - 1) * 12) / cols;
    return Wrap(spacing: 12, runSpacing: 12, children: [for (final c in children) SizedBox(width: w, child: c)]);
  });

  Widget _tile(BuildContext context, {required bool selected, required VoidCallback onTap, required IconData icon, required String title, required String blurb, List<Color> colors = const [], String? tag}) {
    final t = Theme.of(context).textTheme;
    return InkWell(
      borderRadius: BorderRadius.circular(16),
      onTap: selected ? null : onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 250),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: selected ? AppColors.secondary : AppColors.border, width: selected ? 2 : 1),
          gradient: colors.isEmpty ? null : LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [colors[0].withValues(alpha: 0.22), colors[1].withValues(alpha: 0.08)]),
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Icon(icon, color: colors.isEmpty ? AppColors.secondary : colors[0], size: 24),
            const SizedBox(width: 6),
            for (final c in colors) Container(width: 12, height: 12, margin: const EdgeInsets.only(right: 3), decoration: BoxDecoration(color: c, shape: BoxShape.circle)),
            const Spacer(),
            if (selected) const StatusChip('live'),
          ]),
          const SizedBox(height: 6),
          Text(title, style: t.titleSmall),
          if (tag != null) Text(tag, style: t.labelSmall?.copyWith(color: AppColors.secondary)),
          const SizedBox(height: 2),
          Text(blurb, style: t.bodySmall?.copyWith(color: AppColors.muted), maxLines: 3, overflow: TextOverflow.ellipsis),
        ]),
      ),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = Theme.of(context).textTheme;
    final current = live.spaceHome;
    final nav = live.navStyle;
    final foot = live.footerStyle;
    Widget card(String title, String sub, Widget body) => Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(title, style: t.titleMedium),
          Text(sub, style: t.bodySmall?.copyWith(color: AppColors.muted)),
          const SizedBox(height: 12),
          body,
        ]),
      ),
    );
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      card(
        '3D Space style (${spaceVariants.length} styles)',
        'Drives the whole website and app (not this admin console): the home explorer, how every card enters, page transitions, headings and the glow colours. Each style has its own palette and speed on one of three 3D engines.',
        Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          _grid(context, [
            _tile(context, selected: current == 'off', onTap: () => _save(context, ref, mode: 'off'), icon: Icons.grid_view_rounded, title: 'Off – classic', blurb: 'The theme\'s normal section cards and animations.'),
            for (final v in spaceVariants)
              _tile(context, selected: current == v.id, onTap: () => _save(context, ref, mode: v.id), icon: _engineIcon[v.base]!, title: v.name, blurb: v.blurb, colors: v.colors, tag: '${_engineName[v.base]} · speed ${v.speed}×'),
          ]),
          const SizedBox(height: 12),
          Wrap(spacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
            const Text('Home explorer on: '),
            SegmentedButton<String>(
              segments: const [
                ButtonSegment(value: 'aurora', label: Text('3D Interactive themes only')),
                ButtonSegment(value: 'all', label: Text('Every theme')),
              ],
              selected: {live.spaceScope},
              onSelectionChanged: (s) => _save(context, ref, scope: s.first),
            ),
          ]),
          const SizedBox(height: 10),
          Wrap(spacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
            const Text('Robot World character: '),
            SegmentedButton<String>(
              segments: const [
                ButtonSegment(value: 'robot', label: Text('Advanced robot'), icon: Icon(Icons.smart_toy_rounded)),
                ButtonSegment(value: 'human', label: Text('Human'), icon: Icon(Icons.directions_walk_rounded)),
              ],
              selected: {live.worldAvatar},
              onSelectionChanged: (s) => _save(context, ref, avatar: s.first),
            ),
          ]),
        ]),
      ),
      const SizedBox(height: 16),
      card(
        'Universe World – game settings',
        'Controls the 3D game mode for every visitor. Points and coupons are always checked and issued by the server; values are clamped to safe limits.',
        _UniverseSettings(live: live, onSave: (m) => _save(context, ref, universe: m)),
      ),
      const SizedBox(height: 16),
      card(
        'Navbar style (${3 + NavStyle.values.length + spaceVariants.length} styles)',
        'The navigation bar of the website and app. Auto follows the 3D space style; Simple uses the active theme\'s own bar; Classic styles force one bar on every theme; Dock is the slim space dock; every space style turns the navbar into a space panel in that style.',
        _grid(context, [
          _tile(context, selected: nav == 'auto', onTap: () => _save(context, ref, navStyle: 'auto'), icon: Icons.auto_mode_rounded, title: 'Auto', blurb: 'Same as the 3D space style above.'),
          _tile(context, selected: nav == 'simple', onTap: () => _save(context, ref, navStyle: 'simple'), icon: Icons.view_stream_rounded, title: 'Simple (theme default)', blurb: 'The active theme\'s own navigation bar.'),
          for (final n in NavStyle.values)
            _tile(context, selected: nav == 'classic_${n.name}', onTap: () => _save(context, ref, navStyle: 'classic_${n.name}'), icon: Icons.web_asset_rounded, title: 'Classic – ${_navNames[n]}', blurb: 'Simple bar, same on every theme.'),
          _tile(context, selected: nav == 'dock', onTap: () => _save(context, ref, navStyle: 'dock'), icon: Icons.dock_rounded, title: 'Space dock', blurb: 'Slim animated dock; the planet button opens the space navigator.'),
          for (final v in spaceVariants)
            _tile(context, selected: nav == v.id, onTap: () => _save(context, ref, navStyle: v.id), icon: _engineIcon[v.base]!, title: '${v.name} navbar', blurb: 'Menu cards float in the ${v.name} space.', colors: v.colors),
        ]),
      ),
      const SizedBox(height: 16),
      card(
        'Footer style (${2 + spaceVariants.length} styles)',
        'The footer of the website and app. Auto follows the 3D space style; Simple is the classic link-column footer; every space style puts the footer links in that space.',
        _grid(context, [
          _tile(context, selected: foot == 'auto', onTap: () => _save(context, ref, footerStyle: 'auto'), icon: Icons.auto_mode_rounded, title: 'Auto', blurb: 'Same as the 3D space style above.'),
          _tile(context, selected: foot == 'simple', onTap: () => _save(context, ref, footerStyle: 'simple'), icon: Icons.view_stream_rounded, title: 'Simple', blurb: 'Classic footer with link columns.'),
          for (final v in spaceVariants)
            _tile(context, selected: foot == v.id, onTap: () => _save(context, ref, footerStyle: v.id), icon: _engineIcon[v.base]!, title: '${v.name} footer', blurb: 'Footer links float in the ${v.name} space.', colors: v.colors),
        ]),
      ),
    ]);
  }
}

const _navNames = {
  NavStyle.topBar: 'Top bar',
  NavStyle.masthead: 'Newspaper masthead',
  NavStyle.sideRail: 'Side rail',
  NavStyle.floatingPill: 'Floating pill',
  NavStyle.marketplace: 'Marketplace bar',
  NavStyle.overlay: 'Transparent overlay',
};

/// Searchable, filterable gallery of all ${themePresets.length} themes.
class _ThemeGallery extends StatefulWidget {
  const _ThemeGallery({required this.live});
  final SiteConfig live;
  @override
  State<_ThemeGallery> createState() => _ThemeGalleryState();
}

class _ThemeGalleryState extends State<_ThemeGallery> {
  String _q = '';
  String _base = 'all';
  int _limit = 12;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final q = _q.toLowerCase();
    final list = themePresets.where((p) {
      if (_base != 'all' && p.baseId != _base) return false;
      return q.isEmpty || p.name.toLowerCase().contains(q) || p.description.toLowerCase().contains(q);
    }).toList();
    // active ones first
    list.sort((a, b) {
      int rank(ThemeSpec x) => (x.id == widget.live.webTheme || x.id == widget.live.appTheme) ? 0 : 1;
      final r = rank(a).compareTo(rank(b));
      return r != 0 ? r : a.number.compareTo(b.number);
    });
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text('${themePresets.length} themes', style: t.titleMedium),
      Text('Search or filter, then Preview / Activate.', style: t.bodySmall?.copyWith(color: AppColors.muted)),
      const SizedBox(height: 10),
      Wrap(spacing: 12, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
        SizedBox(width: 280, child: TextField(decoration: const InputDecoration(prefixIcon: Icon(Icons.search_rounded), hintText: 'Search themes…', isDense: true), onChanged: (v) => setState(() { _q = v; _limit = 12; }))),
        DropdownButton<String>(
          value: _base,
          items: [const DropdownMenuItem(value: 'all', child: Text('All designs')), for (final b in baseThemes) DropdownMenuItem(value: b.id, child: Text(b.name))],
          onChanged: (v) => setState(() { _base = v!; _limit = 12; }),
        ),
        Text('${list.length} found', style: t.bodySmall?.copyWith(color: AppColors.muted)),
      ]),
      const SizedBox(height: 12),
      LayoutBuilder(builder: (context, box) {
        final cols = (box.maxWidth / 330).floor().clamp(1, 4);
        final w = (box.maxWidth - (cols - 1) * 16) / cols;
        return Wrap(spacing: 16, runSpacing: 16, children: [
          for (final p in list.take(_limit)) SizedBox(width: w, child: _ThemeCard(key: ValueKey(p.id), base: p, live: widget.live)),
        ]);
      }),
      if (list.length > _limit)
        Padding(
          padding: const EdgeInsets.only(top: 12),
          child: Center(child: OutlinedButton.icon(onPressed: () => setState(() => _limit += 12), icon: const Icon(Icons.expand_more_rounded), label: Text('Show more (${list.length - _limit} left)'))),
        ),
    ]);
  }
}

/// Admin → 3D Space, Navbar & Footer: its own page.
class AdminSpaceScreen extends ConsumerWidget {
  const AdminSpaceScreen({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final live = ref.watch(siteConfigProvider).value ?? SiteConfig.empty;
    return AdminPage(children: [_SpaceHomeCard(live: live)]);
  }
}


class _UniverseSettings extends StatefulWidget {
  const _UniverseSettings({required this.live, required this.onSave});
  final SiteConfig live;
  final Future<void> Function(Map<String, dynamic>) onSave;
  @override
  State<_UniverseSettings> createState() => _UniverseSettingsState();
}

class _UniverseSettingsState extends State<_UniverseSettings> {
  late final Map<String, dynamic> u = {
    'event': 'auto', 'quests': true, 'leaderboard': true, 'multiplayer': true,
    'reward_cost': 300, 'reward_percent': 10, 'reward_max_discount': 300, 'points_treasure': 25, 'points_section': 5, 'daily_cap': 150,
    ...widget.live.universe,
  };
  late final Map<String, TextEditingController> _num = {
    for (final k in ['reward_cost', 'reward_percent', 'reward_max_discount', 'points_treasure', 'points_section', 'daily_cap']) k: TextEditingController(text: '${u[k]}'),
  };

  @override
  Widget build(BuildContext context) {
    const labels = {
      'reward_cost': 'Points for one coupon', 'reward_percent': 'Coupon % off (max 30)', 'reward_max_discount': 'Coupon max discount (Rs)',
      'points_treasure': 'Points per hidden star', 'points_section': 'Points per new section', 'daily_cap': 'Max points per day',
    };
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Wrap(spacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
        const Text('Cosmic event: '),
        DropdownButton<String>(
          value: '${u['event']}',
          items: const [
            DropdownMenuItem(value: 'auto', child: Text('Auto (aurora at night, meteor showers by day)')),
            DropdownMenuItem(value: 'none', child: Text('None')),
            DropdownMenuItem(value: 'meteor', child: Text('Meteor shower')),
            DropdownMenuItem(value: 'aurora', child: Text('Aurora')),
            DropdownMenuItem(value: 'gold', child: Text('Golden sale sky (e.g. Eid sale)')),
          ],
          onChanged: (v) => setState(() => u['event'] = v),
        ),
      ]),
      SwitchListTile(contentPadding: EdgeInsets.zero, value: u['quests'] != false, title: const Text('Quests, points & reward coupons'), onChanged: (v) => setState(() => u['quests'] = v)),
      SwitchListTile(contentPadding: EdgeInsets.zero, value: u['leaderboard'] != false, title: const Text('Leaderboard (first names only, opt-out possible)'), onChanged: (v) => setState(() => u['leaderboard'] = v)),
      SwitchListTile(contentPadding: EdgeInsets.zero, value: u['multiplayer'] != false, title: const Text('Multiplayer – see other readers live (emoji only, no chat)'), onChanged: (v) => setState(() => u['multiplayer'] = v)),
      Wrap(spacing: 12, runSpacing: 12, children: [
        for (final e in _num.entries)
          SizedBox(width: 220, child: TextField(controller: e.value, keyboardType: TextInputType.number, decoration: InputDecoration(labelText: labels[e.key], isDense: true))),
      ]),
      const SizedBox(height: 12),
      FilledButton.icon(
        onPressed: () => widget.onSave({...u, for (final e in _num.entries) e.key: int.tryParse(e.value.text.trim()) ?? u[e.key]}),
        icon: const Icon(Icons.publish_rounded),
        label: const Text('Save & publish game settings'),
      ),
    ]);
  }
}
