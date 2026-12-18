import 'dart:convert';

import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/config/site_config.dart';
import '../../../core/services/firebase_providers.dart';
import '../../../core/errors/app_exception.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/common.dart';
import '../../../core/widgets/simple_markdown.dart';
import '../../pages/presentation/site_pages.dart';
import '../data/cms_repository.dart';

Future<void> _act(BuildContext context, Future<void> Function() f, String ok) async {
  try {
    await f();
    if (context.mounted) showAppSnack(context, ok);
  } catch (e) {
    if (context.mounted) showAppSnack(context, AppException.from(e).message, error: true);
  }
}

String _dt(Object? iso) => iso == null ? '—' : DateFormat('d MMM yy, HH:mm').format(DateTime.tryParse('$iso')?.toLocal() ?? DateTime.now());

/// Admin → Site content (CMS). Every tab edits the DRAFT configuration;
/// "Preview" shows the draft on the admin's own screen, "Publish" makes it
/// live for every visitor (website + app) and keeps the previous version
/// for one-click rollback.
class AdminCmsScreen extends ConsumerStatefulWidget {
  const AdminCmsScreen({super.key});
  @override
  ConsumerState<AdminCmsScreen> createState() => _AdminCmsScreenState();
}

class _AdminCmsScreenState extends ConsumerState<AdminCmsScreen> with SingleTickerProviderStateMixin {
  late final TabController _tabs = TabController(length: 9, vsync: this);

  @override
  void dispose() {
    _tabs.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final draftAsync = ref.watch(cmsDraftProvider);
    final live = ref.watch(siteConfigProvider).value ?? SiteConfig.empty;
    final draft = draftAsync.value;
    final dirty = draft != null && draft['updated_at'] != null && '${draft['updated_at']}'.compareTo('${live.raw['published_at'] ?? ''}') > 0;
    return Column(
      children: [
        Material(
          color: dirty ? AppColors.accent.withValues(alpha: 0.18) : Colors.transparent,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 8),
            child: Wrap(
              spacing: 10,
              runSpacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Icon(dirty ? Icons.edit_note_rounded : Icons.cloud_done_rounded, color: dirty ? AppColors.accent : AppColors.success),
                Text(dirty ? 'You have unpublished changes' : 'Live version ${live.version} – published ${_dt(live.raw['published_at'])}', style: const TextStyle(fontWeight: FontWeight.w600)),
                const SizedBox(width: 12),
                OutlinedButton.icon(
                  onPressed: draft == null
                      ? null
                      : () {
                          ref.read(configPreviewProvider.notifier).set(SiteConfig(draft));
                          context.go('/home');
                        },
                  icon: const Icon(Icons.visibility_rounded),
                  label: const Text('Preview draft'),
                ),
                FilledButton.icon(
                  onPressed: () async {
                    final note = TextEditingController();
                    final ok = await showDialog<bool>(
                      context: context,
                      builder: (ctx) => AlertDialog(
                        title: const Text('Publish changes'),
                        content: TextField(controller: note, decoration: const InputDecoration(labelText: 'What changed? (optional)')),
                        actions: [TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')), FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Publish'))],
                      ),
                    );
                    if (ok != true || !context.mounted) return;
                    await _act(context, () async {
                      final v = await ref.read(cmsRepositoryProvider).publish(note: note.text.trim());
                      if (context.mounted) showAppSnack(context, 'Published version $v');
                    }, 'Live on the website and app');
                  },
                  icon: const Icon(Icons.publish_rounded),
                  label: const Text('Publish'),
                ),
                TextButton(onPressed: () => _act(context, () => ref.read(cmsRepositoryProvider).discardDraft(), 'Draft reset to the live version'), child: const Text('Discard draft')),
              ],
            ),
          ),
        ),
        TabBar(
          controller: _tabs,
          isScrollable: true,
          tabAlignment: TabAlignment.start,
          tabs: const [
            Tab(text: 'Branding & splash'),
            Tab(text: 'Words & texts'),
            Tab(text: 'Layout & sections'),
            Tab(text: 'Pages'),
            Tab(text: 'FAQs'),
            Tab(text: 'Contact & social'),
            Tab(text: 'Features & maintenance'),
            Tab(text: 'SEO'),
            Tab(text: 'Versions'),
          ],
        ),
        Expanded(
          child: draftAsync.when(
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (e, _) => ErrorView(error: e, onRetry: () => ref.invalidate(cmsDraftProvider)),
            data: (d) {
              final c = SiteConfig(d);
              return TabBarView(
                controller: _tabs,
                children: [
                  _BrandingTab(c: c),
                  _TextsTab(c: c),
                  _LayoutTab(c: c),
                  _PagesTab(c: c),
                  _FaqTab(c: c),
                  _ContactTab(c: c),
                  _FeaturesTab(c: c),
                  _SeoTab(c: c),
                  const _VersionsTab(),
                ],
              );
            },
          ),
        ),
      ],
    );
  }
}

// ---------------------------------------------------------------- helpers
class _Section extends StatelessWidget {
  const _Section({required this.title, required this.children, this.subtitle});
  final String title;
  final String? subtitle;
  final List<Widget> children;
  @override
  Widget build(BuildContext context) => Card(
    margin: const EdgeInsets.only(bottom: 16),
    child: Padding(
      padding: const EdgeInsets.all(18),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(title, style: Theme.of(context).textTheme.titleMedium),
        if (subtitle != null) Padding(padding: const EdgeInsets.only(top: 2), child: Text(subtitle!, style: Theme.of(context).textTheme.bodySmall?.copyWith(color: AppColors.muted))),
        const SizedBox(height: 14),
        ...children,
      ]),
    ),
  );
}

Widget _field(TextEditingController c, String label, {int lines = 1, String? hint, double width = 420}) => SizedBox(
  width: width,
  child: TextField(controller: c, maxLines: lines, decoration: InputDecoration(labelText: label, hintText: hint)),
);

Widget _saveButton(BuildContext context, WidgetRef ref, String section, Map<String, dynamic> Function() value) => Align(
  alignment: Alignment.centerRight,
  child: FilledButton.tonalIcon(
    onPressed: () => _act(context, () async {
      final repo = ref.read(cmsRepositoryProvider);
      await repo.saveSection(section, value());
      await repo.publish(note: 'Updated $section');
    }, 'Saved and live on the website and app'),
    icon: const Icon(Icons.publish_rounded),
    label: const Text('Save & publish'),
  ),
);

Map<String, TextEditingController> _ctrls(Map<String, dynamic> src, List<String> keys, [Map<String, String> defaults = const {}]) => {for (final k in keys) k: TextEditingController(text: '${src[k] ?? defaults[k] ?? ''}')};

// ---------------------------------------------------------------- Branding
class _BrandingTab extends ConsumerStatefulWidget {
  const _BrandingTab({required this.c});
  final SiteConfig c;
  @override
  ConsumerState<_BrandingTab> createState() => _BrandingTabState();
}

class _BrandingTabState extends ConsumerState<_BrandingTab> {
  late final _b = _ctrls(widget.c.branding, ['app_name', 'tagline', 'description', 'logo_url', 'favicon_url', 'splash_logo_url'], {
    'app_name': 'BookVerse',
    'tagline': 'Every Book Opens a New World.',
    'description': 'Smart Online Bookstore – hard copies and instant PDFs.',
  });
  late bool _splashOn = widget.c.splashEnabled;
  late double _secs = widget.c.splashMs / 1000;
  late String _style = widget.c.splashStyle;
  String? _uploading;

  Future<void> _upload(String key) async {
    final x = await ImagePicker().pickImage(source: ImageSource.gallery, maxWidth: 1024, imageQuality: 90);
    if (x == null) return;
    setState(() => _uploading = key);
    try {
      final url = await ref.read(cmsRepositoryProvider).uploadAsset(await x.readAsBytes(), x.name, x.mimeType ?? 'image/png');
      _b[key]!.text = url;
    } catch (e) {
      if (mounted) showAppSnack(context, AppException.from(e).message, error: true);
    } finally {
      if (mounted) setState(() => _uploading = null);
    }
  }

  Widget _image(String key, String label) => SizedBox(
    width: 420,
    child: Row(children: [
      Container(
        width: 64,
        height: 64,
        decoration: BoxDecoration(borderRadius: BorderRadius.circular(12), border: Border.all(color: AppColors.border)),
        clipBehavior: Clip.antiAlias,
        child: _b[key]!.text.isEmpty ? const Icon(Icons.image_outlined) : Image.network(_b[key]!.text, fit: BoxFit.cover, errorBuilder: (_, _, _) => const Icon(Icons.broken_image_outlined)),
      ),
      const SizedBox(width: 12),
      Expanded(child: Text(label)),
      if (_b[key]!.text.isNotEmpty) IconButton(tooltip: 'Remove', onPressed: () => setState(() => _b[key]!.text = ''), icon: const Icon(Icons.close_rounded)),
      OutlinedButton.icon(
        onPressed: _uploading != null ? null : () => _upload(key),
        icon: _uploading == key ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(Icons.upload_rounded),
        label: const Text('Upload'),
      ),
    ]),
  );

  @override
  Widget build(BuildContext context) => ListView(
    padding: const EdgeInsets.all(20),
    children: [
      _Section(title: 'Brand', subtitle: 'Shown in the navigation, splash screen, emails of the app and the browser tab', children: [
        Wrap(spacing: 16, runSpacing: 16, children: [
          _field(_b['app_name']!, 'Website / app name'),
          _field(_b['tagline']!, 'Tagline'),
          _field(_b['description']!, 'Brand description', lines: 2, width: 856),
          _image('logo_url', 'Logo (square PNG/JPG)'),
          _image('favicon_url', 'Website favicon'),
          _image('splash_logo_url', 'Splash screen logo (optional, uses the logo otherwise)'),
        ]),
        const SizedBox(height: 12),
        Align(
          alignment: Alignment.centerRight,
          child: FilledButton.tonalIcon(
            icon: const Icon(Icons.publish_rounded),
            label: const Text('Save & publish'),
            onPressed: () async {
              final before = widget.c.appName;
              final value = {for (final e in _b.entries) e.key: e.value.text.trim()};
              await _act(context, () async {
                final repo = ref.read(cmsRepositoryProvider);
                await repo.saveSection('branding', value);
                await repo.publish(note: 'Updated branding');
              }, 'Saved and live on the website and app');
              final name = value['app_name'] ?? '';
              if (name.isEmpty || name == before || !context.mounted) return;
              // the name changed → offer to move the web address to match it
              final fns = ref.read(functionsProvider);
              Map preview;
              try {
                preview = await callFn(fns, 'adminDomainFromTitle', {'title': name, 'preview': true}) as Map;
              } catch (_) {
                return; // no matching free address – the admin can pick one in Website address
              }
              if (preview['unchanged'] == true || !context.mounted) return;
              final ok = await showDialog<bool>(
                context: context,
                builder: (c) => AlertDialog(
                  title: const Text('Change the website address too?'),
                  content: Text('The store is now called “$name”.\n\n${preview['current_url']}  →  ${preview['proposed_url']}\n\nThe current address keeps working and forwards visitors to the same pages once the new one works over HTTPS.'),
                  actions: [
                    TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Keep current address')),
                    FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Change address')),
                  ],
                ),
              );
              if (ok != true || !context.mounted) return;
              await _act(context, () => callFn(fns, 'adminDomainFromTitle', {'title': name}), 'New address is being set up – it switches automatically when ready (Admin → Website address)');
            },
          ),
        ),
      ]),
      _Section(title: 'Splash screen', subtitle: 'Animated intro on every launch of the website and app', children: [
        SwitchListTile(contentPadding: EdgeInsets.zero, value: _splashOn, onChanged: (v) => setState(() => _splashOn = v), title: const Text('Show the splash screen')),
        Text('Duration: ${_secs.toStringAsFixed(1)} seconds'),
        Slider(value: _secs, min: 1, max: 10, divisions: 18, onChanged: (v) => setState(() => _secs = v)),
        DropdownButtonFormField<String>(
          initialValue: _style,
          decoration: const InputDecoration(labelText: 'Animation style'),
          items: const [
            DropdownMenuItem(value: 'cinematic', child: Text('Cinematic – opening book, pages, particles and glow')),
            DropdownMenuItem(value: 'minimal', child: Text('Minimal – logo and tagline only')),
          ],
          onChanged: (v) => setState(() => _style = v ?? 'cinematic'),
        ),
        const SizedBox(height: 12),
        _saveButton(context, ref, 'splash', () => {'enabled': _splashOn, 'duration_ms': (_secs * 1000).round(), 'style': _style}),
      ]),
      _Section(title: 'Colours, fonts and themes', children: [
        const Text('Brand colours, fonts, corner radius and animation speed are set per theme.'),
        const SizedBox(height: 8),
        FilledButton.tonalIcon(onPressed: () => context.go('/admin/themes'), icon: const Icon(Icons.palette_rounded), label: const Text('Open Theme Manager')),
      ]),
    ],
  );
}

// ---------------------------------------------------------------- Layout
class _LayoutTab extends ConsumerStatefulWidget {
  const _LayoutTab({required this.c});
  final SiteConfig c;
  @override
  ConsumerState<_LayoutTab> createState() => _LayoutTabState();
}

class _LayoutTabState extends ConsumerState<_LayoutTab> {
  static const _all = {'field': 'Browse by field', 'genre': 'Stories', 'author': 'Famous authors', 'footer': 'Site footer'};
  late List<String> _order = [
    ...widget.c.homeSectionOrder.where(_all.containsKey),
    ..._all.keys.where((k) => !widget.c.homeSectionOrder.contains(k)),
  ];
  late final Set<String> _hidden = ((widget.c.design['hidden_sections'] as List?) ?? const []).map((e) => '$e').toSet();
  late double _speed = widget.c.animationSpeed;
  late final _footerText = TextEditingController(text: '${widget.c.design['footer_text'] ?? ''}');
  late final _footerColor = TextEditingController(text: '${widget.c.design['footer_color'] ?? '#0B1120'}');

  @override
  Widget build(BuildContext context) => ListView(
    padding: const EdgeInsets.all(20),
    children: [
      _Section(title: 'Home page sections', subtitle: 'Drag to reorder, switch off to hide. Works with every theme.', children: [
        SizedBox(
          height: 64.0 * _order.length,
          child: ReorderableListView(
            buildDefaultDragHandles: true,
            physics: const NeverScrollableScrollPhysics(),
            onReorderItem: (a, b) => setState(() {
              final l = [..._order];
              l.insert(b, l.removeAt(a));
              _order = l;
            }),
            children: [
              for (final k in _order)
                ListTile(
                  key: ValueKey(k),
                  leading: const Icon(Icons.drag_indicator_rounded),
                  title: Text(_all[k]!),
                  trailing: Switch(value: !_hidden.contains(k), onChanged: (v) => setState(() => v ? _hidden.remove(k) : _hidden.add(k))),
                ),
            ],
          ),
        ),
      ]),
      _Section(title: 'Animations', children: [
        Text('Global animation speed: ${_speed.toStringAsFixed(2)}× (card flips, transitions)'),
        Slider(value: _speed, min: 0.25, max: 3, divisions: 11, onChanged: (v) => setState(() => _speed = double.parse(v.toStringAsFixed(2)))),
      ]),
      _Section(title: 'Footer', children: [
        Wrap(spacing: 16, runSpacing: 16, children: [
          _field(_footerText, 'Footer text', hint: '© 2026 BookVerse. All rights reserved.'),
          _field(_footerColor, 'Footer background (#RRGGBB)', width: 220),
        ]),
      ]),
      _saveButton(context, ref, 'design', () => {
        ...widget.c.design,
        'home_sections': _order,
        'hidden_sections': _hidden.toList(),
        'animation_speed': _speed,
        'footer_text': _footerText.text.trim(),
        'footer_color': RegExp(r'^#[0-9A-Fa-f]{6}$').hasMatch(_footerColor.text.trim()) ? _footerColor.text.trim() : '#0B1120',
      }),
    ],
  );
}

// ---------------------------------------------------------------- Pages
class _PagesTab extends ConsumerStatefulWidget {
  const _PagesTab({required this.c});
  final SiteConfig c;
  @override
  ConsumerState<_PagesTab> createState() => _PagesTabState();
}

class _PagesTabState extends ConsumerState<_PagesTab> {
  String _id = 'about';
  late final Map<String, (TextEditingController, TextEditingController)> _p = {
    for (final id in sitePageIds)
      id: (TextEditingController(text: widget.c.pageTitle(id) ?? defaultPageTitle(id)), TextEditingController(text: widget.c.page(id) ?? defaultPageBody(id, widget.c))),
  };

  @override
  Widget build(BuildContext context) {
    final (title, body) = _p[_id]!;
    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        Wrap(spacing: 8, children: [for (final id in sitePageIds) ChoiceChip(label: Text(defaultPageTitle(id)), selected: _id == id, onSelected: (_) => setState(() => _id = id))]),
        const SizedBox(height: 14),
        _Section(
          title: 'Edit page',
          subtitle: 'Formatting: # Heading, ## Sub-heading, - bullet, 1. numbered, **bold**',
          children: [
            _field(title, 'Page title', width: 600),
            const SizedBox(height: 12),
            LayoutBuilder(builder: (context, box) {
              final editor = TextField(controller: body, maxLines: 22, onChanged: (_) => setState(() {}), style: const TextStyle(fontFamily: 'monospace', fontSize: 13), decoration: const InputDecoration(labelText: 'Content'));
              final preview = Container(
                height: 470,
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(border: Border.all(color: AppColors.border), borderRadius: BorderRadius.circular(12)),
                child: SingleChildScrollView(child: SimpleMarkdown(body.text)),
              );
              return box.maxWidth > 900 ? Row(crossAxisAlignment: CrossAxisAlignment.start, children: [Expanded(child: editor), const SizedBox(width: 16), Expanded(child: preview)]) : Column(children: [editor, const SizedBox(height: 12), preview]);
            }),
            const SizedBox(height: 12),
            Row(children: [
              TextButton(
                onPressed: () => setState(() {
                  title.text = defaultPageTitle(_id);
                  body.text = defaultPageBody(_id, widget.c);
                }),
                child: const Text('Restore default text'),
              ),
              const Spacer(),
              _saveButton(context, ref, 'pages', () => {for (final e in _p.entries) e.key: {'title': e.value.$1.text.trim(), 'body': e.value.$2.text}}),
            ]),
          ],
        ),
      ],
    );
  }
}

// ---------------------------------------------------------------- FAQs
class _FaqTab extends ConsumerStatefulWidget {
  const _FaqTab({required this.c});
  final SiteConfig c;
  @override
  ConsumerState<_FaqTab> createState() => _FaqTabState();
}

class _FaqTabState extends ConsumerState<_FaqTab> {
  late final List<(TextEditingController, TextEditingController)> _f = [
    for (final f in (widget.c.faqs.isNotEmpty ? widget.c.faqs : defaultFaqs)) (TextEditingController(text: '${f['q']}'), TextEditingController(text: '${f['a']}')),
  ];

  @override
  Widget build(BuildContext context) => ListView(
    padding: const EdgeInsets.all(20),
    children: [
      _Section(title: 'Frequently asked questions', subtitle: 'Shown on /faq, in the footer and in Help', children: [
        for (var i = 0; i < _f.length; i++)
          Padding(
            padding: const EdgeInsets.only(bottom: 14),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Expanded(
                child: Column(children: [
                  TextField(controller: _f[i].$1, decoration: InputDecoration(labelText: 'Question ${i + 1}')),
                  const SizedBox(height: 6),
                  TextField(controller: _f[i].$2, maxLines: 3, decoration: const InputDecoration(labelText: 'Answer')),
                ]),
              ),
              Column(children: [
                IconButton(tooltip: 'Move up', onPressed: i == 0 ? null : () => setState(() => _f.insert(i - 1, _f.removeAt(i))), icon: const Icon(Icons.arrow_upward_rounded)),
                IconButton(tooltip: 'Delete', onPressed: () => setState(() => _f.removeAt(i)), icon: const Icon(Icons.delete_outline_rounded)),
              ]),
            ]),
          ),
        OutlinedButton.icon(onPressed: () => setState(() => _f.add((TextEditingController(), TextEditingController()))), icon: const Icon(Icons.add_rounded), label: const Text('Add question')),
        const SizedBox(height: 12),
        Builder(builder: (context) {
          final list = [for (final f in _f) if (f.$1.text.trim().isNotEmpty) {'q': f.$1.text.trim(), 'a': f.$2.text.trim()}];
          return Align(
            alignment: Alignment.centerRight,
            child: FilledButton.tonalIcon(
              onPressed: () => _act(context, () => ref.read(cmsRepositoryProvider).saveSection('faqs', [for (final f in _f) if (f.$1.text.trim().isNotEmpty) {'q': f.$1.text.trim(), 'a': f.$2.text.trim()}]), 'Saved ${list.length} questions to draft'),
              icon: const Icon(Icons.save_rounded),
              label: const Text('Save to draft'),
            ),
          );
        }),
      ]),
    ],
  );
}

// ---------------------------------------------------------------- Contact & social
class _ContactTab extends ConsumerStatefulWidget {
  const _ContactTab({required this.c});
  final SiteConfig c;
  @override
  ConsumerState<_ContactTab> createState() => _ContactTabState();
}

class _ContactTabState extends ConsumerState<_ContactTab> {
  late final _contact = _ctrls(widget.c.contact, ['email', 'phone', 'address', 'hours'], {'email': 'bookverse.co.pk@gmail.com', 'address': 'Karachi, Pakistan'});
  late final _social = _ctrls(widget.c.social, ['facebook', 'instagram', 'x', 'youtube', 'whatsapp', 'linkedin']);

  @override
  Widget build(BuildContext context) => ListView(
    padding: const EdgeInsets.all(20),
    children: [
      _Section(title: 'Contact information', children: [
        Wrap(spacing: 16, runSpacing: 16, children: [
          _field(_contact['email']!, 'Support email'),
          _field(_contact['phone']!, 'Phone / WhatsApp number'),
          _field(_contact['address']!, 'Address'),
          _field(_contact['hours']!, 'Support hours', hint: 'Mon–Sat, 10am–6pm'),
        ]),
        const SizedBox(height: 12),
        _saveButton(context, ref, 'contact', () => {for (final e in _contact.entries) e.key: e.value.text.trim()}),
      ]),
      _Section(title: 'Social media links', subtitle: 'Full https:// links. Empty links are hidden.', children: [
        Wrap(spacing: 16, runSpacing: 16, children: [for (final e in _social.entries) _field(e.value, e.key[0].toUpperCase() + e.key.substring(1), hint: 'https://')]),
        const SizedBox(height: 12),
        _saveButton(context, ref, 'social', () => {for (final e in _social.entries) e.key: e.value.text.trim()}),
      ]),
    ],
  );
}

// ---------------------------------------------------------------- Features & maintenance
class _FeaturesTab extends ConsumerStatefulWidget {
  const _FeaturesTab({required this.c});
  final SiteConfig c;
  @override
  ConsumerState<_FeaturesTab> createState() => _FeaturesTabState();
}

class _FeaturesTabState extends ConsumerState<_FeaturesTab> {
  static const _features = {
    'assistant': ('AI book assistant', 'Chat assistant and its home card'),
    'reviews': ('Ratings & reviews', 'Review section on book pages'),
    'wishlist': ('Wishlist', 'Heart buttons and the wishlist page'),
    'coupons': ('Coupons', 'Coupon field in the cart'),
    'voice_search': ('Voice & barcode search', 'Microphone and ISBN scanner buttons'),
    'ambient_motion': ('3D ambient background', 'Floating 3D particles and books behind every page'),
  };
  late final Map<String, bool> _on = {for (final k in _features.keys) k: widget.c.feature(k)};
  late bool _maint = widget.c.maintenanceOn;
  late final _msg = TextEditingController(text: widget.c.maintenanceMessage);

  @override
  Widget build(BuildContext context) => ListView(
    padding: const EdgeInsets.all(20),
    children: [
      _Section(title: 'Features', subtitle: 'Switch individual features on or off for every visitor', children: [
        for (final e in _features.entries)
          SwitchListTile(contentPadding: EdgeInsets.zero, value: _on[e.key]!, onChanged: (v) => setState(() => _on[e.key] = v), title: Text(e.value.$1), subtitle: Text(e.value.$2)),
        _saveButton(context, ref, 'features', () => Map<String, dynamic>.from(_on)),
      ]),
      _Section(title: 'Maintenance mode', subtitle: 'Visitors see a maintenance page; administrators can still sign in and use everything', children: [
        SwitchListTile(contentPadding: EdgeInsets.zero, value: _maint, onChanged: (v) => setState(() => _maint = v), title: Text(_maint ? 'Maintenance mode ON (after publishing)' : 'Maintenance mode off')),
        _field(_msg, 'Message for visitors', lines: 2, width: 700),
        const SizedBox(height: 12),
        _saveButton(context, ref, 'maintenance', () => {'enabled': _maint, 'message': _msg.text.trim()}),
      ]),
      _Section(title: 'Delivery charges, payment methods, push & emails', children: [
        Wrap(spacing: 10, runSpacing: 10, children: [
          OutlinedButton.icon(onPressed: () => context.go('/admin/settings'), icon: const Icon(Icons.local_shipping_rounded), label: const Text('Delivery charges & business settings')),
          OutlinedButton.icon(onPressed: () => context.go('/admin/payments'), icon: const Icon(Icons.payments_rounded), label: const Text('Payment methods')),
          OutlinedButton.icon(onPressed: () => context.go('/admin/emails'), icon: const Icon(Icons.mark_email_read_rounded), label: const Text('Email templates & SMTP status')),
          OutlinedButton.icon(onPressed: () => context.go('/admin/push'), icon: const Icon(Icons.notifications_active_rounded), label: const Text('Send push notification')),
        ]),
        const SizedBox(height: 8),
        Text('SMTP and payment passwords stay in Cloud Secret Manager and are never shown or edited in the browser.', style: Theme.of(context).textTheme.bodySmall?.copyWith(color: AppColors.muted)),
      ]),
    ],
  );
}

// ---------------------------------------------------------------- SEO
class _SeoTab extends ConsumerStatefulWidget {
  const _SeoTab({required this.c});
  final SiteConfig c;
  @override
  ConsumerState<_SeoTab> createState() => _SeoTabState();
}

class _SeoTabState extends ConsumerState<_SeoTab> {
  late final _s = _ctrls(widget.c.seo, ['title', 'description', 'keywords', 'og_image'], {
    'title': 'BookVerse – Smart Online Bookstore',
    'description': 'Buy real books in Pakistan as hard copies or instant PDFs at half price. JazzCash, Easypaisa, cards and Cash on Delivery.',
    'keywords': 'books, online bookstore, Pakistan, PDF books, programming books, novels',
  });

  @override
  Widget build(BuildContext context) => ListView(
    padding: const EdgeInsets.all(20),
    children: [
      _Section(title: 'Search engine settings (website)', subtitle: 'Browser tab title, meta description, keywords and share image', children: [
        Wrap(spacing: 16, runSpacing: 16, children: [
          _field(_s['title']!, 'Page title', width: 700),
          _field(_s['description']!, 'Meta description (150–160 characters)', lines: 3, width: 700),
          _field(_s['keywords']!, 'Keywords (comma separated)', width: 700),
          _field(_s['og_image']!, 'Share image URL (Open Graph)', width: 700, hint: 'https://…'),
        ]),
        const SizedBox(height: 10),
        Text('Google preview', style: Theme.of(context).textTheme.labelLarge),
        const SizedBox(height: 6),
        Container(
          width: 700,
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(10), border: Border.all(color: AppColors.border)),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Text('bookverse-1214-13658.web.app', style: TextStyle(color: Color(0xFF202124), fontSize: 12)),
            Text(_s['title']!.text, style: const TextStyle(color: Color(0xFF1A0DAB), fontSize: 18)),
            Text(_s['description']!.text, maxLines: 2, style: const TextStyle(color: Color(0xFF4D5156), fontSize: 13)),
          ]),
        ),
        const SizedBox(height: 12),
        _saveButton(context, ref, 'seo', () => {for (final e in _s.entries) e.key: e.value.text.trim()}),
      ]),
    ],
  );
}

// ---------------------------------------------------------------- Versions
class _VersionsTab extends ConsumerWidget {
  const _VersionsTab();
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final h = ref.watch(cmsHistoryProvider);
    return h.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (e, _) => ErrorView(error: e, onRetry: () => ref.invalidate(cmsHistoryProvider)),
      data: (list) => ListView(
        padding: const EdgeInsets.all(20),
        children: [
          Text('Every publish keeps the previous version here. Restore makes it live again immediately (rollback).', style: TextStyle(color: AppColors.muted)),
          const SizedBox(height: 12),
          if (list.isEmpty) const Padding(padding: EdgeInsets.all(20), child: Text('No earlier versions yet')),
          for (final v in list)
            Card(
              child: ListTile(
                leading: CircleAvatar(child: Text('${v['version'] ?? '–'}')),
                title: Text('${v['publish_note'] ?? 'Version ${v['version'] ?? ''}'}'),
                subtitle: Text('Published ${_dt(v['published_at'])} · replaced ${_dt(v['archived_at'])} (${v['reason'] ?? ''})'),
                trailing: OutlinedButton.icon(
                  onPressed: () async {
                    final ok = await showDialog<bool>(
                      context: context,
                      builder: (ctx) => AlertDialog(
                        title: Text('Restore version ${v['version'] ?? ''}?'),
                        content: const Text('The website and app switch back to this version straight away. The current version is kept in this list.'),
                        actions: [TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')), FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Restore'))],
                      ),
                    );
                    if (ok == true && context.mounted) await _act(context, () => ref.read(cmsRepositoryProvider).rollback(v['id'] as String), 'Version restored');
                  },
                  icon: const Icon(Icons.restore_rounded),
                  label: const Text('Restore'),
                ),
              ),
            ),
        ],
      ),
    );
  }
}


// ---------------------------------------------------------------- Words & texts
/// Every word of the website and app can be changed here: swap a word
/// everywhere (e.g. "Book" → "Novel") or rewrite any single text. Changes are
/// published at once and every visitor's screen updates live.
class _TextsTab extends ConsumerStatefulWidget {
  const _TextsTab({required this.c});
  final SiteConfig c;
  @override
  ConsumerState<_TextsTab> createState() => _TextsTabState();
}

class _TextsTabState extends ConsumerState<_TextsTab> {
  List<({String t, String a})> _all = const [];
  late final Map<String, TextEditingController> _edit = {for (final e in widget.c.texts.entries) e.key: TextEditingController(text: e.value)};
  late final List<(TextEditingController, TextEditingController)> _words = [
    for (final e in widget.c.words.entries) (TextEditingController(text: e.key), TextEditingController(text: e.value)),
  ];
  String _q = '';
  String _area = 'all';
  bool _changedOnly = false;

  @override
  void initState() {
    super.initState();
    rootBundle.loadString('assets/texts/strings.json').then((raw) {
      final list = (jsonDecode(raw) as List).cast<Map>().map((m) => (t: '${m['t']}', a: '${m['a']}')).toList();
      if (mounted) setState(() => _all = list);
    });
  }

  TextEditingController _ctrl(String k) => _edit.putIfAbsent(k, TextEditingController.new);

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final areas = {'all', ..._all.map((e) => e.a)}.toList();
    final q = _q.toLowerCase();
    final shown = _all.where((e) {
      if (_area != 'all' && e.a != _area) return false;
      if (_changedOnly && (_edit[e.t]?.text.trim().isEmpty ?? true)) return false;
      return q.isEmpty || e.t.toLowerCase().contains(q) || (_edit[e.t]?.text.toLowerCase().contains(q) ?? false);
    }).toList();
    return ListView(padding: const EdgeInsets.all(16), children: [
      Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('Replace a word everywhere', style: t.titleMedium),
            Text('Every place the word appears on the website and app changes (case-sensitive). The store name itself is changed in Branding.', style: t.bodySmall?.copyWith(color: AppColors.muted)),
            const SizedBox(height: 8),
            for (final (i, w) in _words.indexed)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Row(children: [
                  Expanded(child: TextField(controller: w.$1, decoration: const InputDecoration(labelText: 'Word / phrase', isDense: true))),
                  const Padding(padding: EdgeInsets.symmetric(horizontal: 8), child: Icon(Icons.arrow_forward_rounded)),
                  Expanded(child: TextField(controller: w.$2, decoration: const InputDecoration(labelText: 'Replace with', isDense: true))),
                  IconButton(tooltip: 'Remove', onPressed: () => setState(() => _words.removeAt(i)), icon: const Icon(Icons.close_rounded)),
                ]),
              ),
            Row(children: [
              TextButton.icon(onPressed: () => setState(() => _words.add((TextEditingController(), TextEditingController()))), icon: const Icon(Icons.add_rounded), label: const Text('Add word')),
              const Spacer(),
              _saveButton(context, ref, 'words', () => {for (final w in _words) if (w.$1.text.trim().isNotEmpty) w.$1.text: w.$2.text}),
            ]),
          ]),
        ),
      ),
      const SizedBox(height: 12),
      Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('Every text of the website & app (${_all.length})', style: t.titleMedium),
            Text('Type a new wording next to any text – buttons, headings, messages, menu, footer. Leave empty to keep the original.', style: t.bodySmall?.copyWith(color: AppColors.muted)),
            const SizedBox(height: 10),
            Wrap(spacing: 12, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
              SizedBox(width: 320, child: TextField(decoration: const InputDecoration(prefixIcon: Icon(Icons.search_rounded), hintText: 'Search a text…', isDense: true), onChanged: (v) => setState(() => _q = v))),
              DropdownButton<String>(
                value: areas.contains(_area) ? _area : 'all',
                items: [for (final a in areas) DropdownMenuItem(value: a, child: Text(a == 'all' ? 'All pages' : a))],
                onChanged: (v) => setState(() => _area = v ?? 'all'),
              ),
              FilterChip(label: const Text('Changed only'), selected: _changedOnly, onSelected: (v) => setState(() => _changedOnly = v)),
              _saveButton(context, ref, 'texts', () => {for (final e in _edit.entries) if (e.value.text.trim().isNotEmpty) e.key: e.value.text}),
            ]),
            const SizedBox(height: 8),
            if (_all.isEmpty) const Padding(padding: EdgeInsets.all(24), child: Center(child: CircularProgressIndicator())),
            for (final e in shown.take(150))
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: LayoutBuilder(builder: (context, box) {
                  final orig = Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(e.a, style: t.labelSmall?.copyWith(color: AppColors.secondary)),
                    SelectableText(e.t, style: t.bodyMedium),
                  ]);
                  final field = TextField(controller: _ctrl(e.t), minLines: 1, maxLines: 4, decoration: const InputDecoration(hintText: 'New wording (optional)', isDense: true), onChanged: (_) => _changedOnly ? setState(() {}) : null);
                  return box.maxWidth > 700
                      ? Row(crossAxisAlignment: CrossAxisAlignment.start, children: [Expanded(child: orig), const SizedBox(width: 12), Expanded(child: field)])
                      : Column(crossAxisAlignment: CrossAxisAlignment.start, children: [orig, const SizedBox(height: 4), field]);
                }),
              ),
            if (shown.length > 150) Padding(padding: const EdgeInsets.only(top: 8), child: Text('Showing 150 of ${shown.length} – search to find the rest.', style: t.bodySmall?.copyWith(color: AppColors.muted))),
          ]),
        ),
      ),
    ]);
  }
}
