import 'package:bookverse/core/animations/space_fx.dart';
import 'package:bookverse/core/config/texts.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/config/site_config.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/back_aware_app_bar.dart';
import '../../../core/widgets/simple_markdown.dart';
import '../../refunds/presentation/refund_screens.dart';
import '../../home/presentation/space_home.dart';
import '../../shell/presentation/space_dock.dart' show SpaceBackdrop;

/// Static pages managed in Admin → CMS → Pages. Each has a sensible default
/// so the site is complete before anything is edited.
const sitePageIds = ['about', 'contact', 'privacy', 'terms', 'refund'];

String defaultPageTitle(String id) => switch (id) {
  'about' => 'About Us',
  'contact' => 'Contact Us',
  'privacy' => 'Privacy Policy',
  'terms' => 'Terms & Conditions',
  'refund' => 'Refund & Return Policy',
  _ => id,
};

String defaultPageBody(String id, SiteConfig c) => switch (id) {
  'about' => '''
# About ${c.appName}

${c.appName} is a smart online bookstore built for readers in Pakistan. Every book can be bought as a **hard copy** delivered to your door or as an **instant PDF** – and the PDF always costs exactly half of the hard copy price.

## What we offer
- Real books across study fields, stories and famous authors
- Genuine discounts only – original and selling prices are shown honestly
- Secure payments with JazzCash, Easypaisa, cards, bank transfer and Cash on Delivery
- A built-in reader with bookmarks, reading modes and progress tracking
- An AI book assistant that recommends books from our catalogue

## Our promise
${c.tagline}
''',
  'contact' => '''
# Contact Us

We are happy to help with orders, payments, refunds and book requests.

- **Email:** ${c.contactEmail}
${c.contactPhone.isEmpty ? '' : '- **Phone:** ${c.contactPhone}\n'}- **Address:** ${c.contactAddress}

Customer support replies within one working day. For an order, please mention your order number (for example BV-2026-001006).
''',
  'privacy' => '''
# Privacy Policy

## Information we collect
- Account details: name, email address, phone number and delivery addresses
- Orders, payments status and your digital library
- Reading progress, bookmarks and preferences you save in the app

## How we use it
- To process orders, deliveries, refunds and payment verification
- To send order emails and notifications you can switch off in Settings
- To recommend books; the AI assistant only sees the catalogue and your question

## What we never do
- We never store full card numbers, CVV, wallet PINs or OTPs
- We never sell your personal information

## Your choices
You can edit your profile, download your data on request, or delete your account from **Settings & privacy**. Contact ${c.contactEmail} for any privacy question.
''',
  'terms' => '''
# Terms & Conditions

1. Prices are shown in Pakistani Rupees and verified again by our server at checkout.
2. A PDF is licensed for your personal reading only and may not be shared or resold.
3. Hard copies are delivered to the address you choose; delivery times are estimates.
4. Payments are confirmed only after the payment provider verifies them.
5. Refunds and returns follow our Refund & Return Policy.
6. Accounts used for fraud or abuse may be blocked.
7. These terms are governed by the laws of Pakistan.
''',
  'refund' => defaultRefundPolicy(c),
  _ => '',
};

class SitePageScreen extends ConsumerWidget {
  const SitePageScreen({super.key, required this.id});
  final String id;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (id == 'refund') return const RefundPolicyScreen();
    final c = ref.watch(configProvider);
    final body = c.page(id) ?? defaultPageBody(id, c);
    return Scaffold(
      appBar: BackAwareAppBar(title: SpaceText(c.pageTitle(id) ?? defaultPageTitle(id))),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 820),
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 40),
            children: [
              Card(child: Padding(padding: const EdgeInsets.all(22), child: SimpleMarkdown(body.isEmpty ? 'This page is being prepared.' : body))),
              if (id == 'contact') ...[const SizedBox(height: 16), const SocialLinks()],
            ],
          ),
        ),
      ),
    );
  }
}

const defaultFaqs = [
  {'q': 'Is the PDF really half the price?', 'a': 'Yes. The PDF of every book always costs exactly 50% of its hard copy price.'},
  {'q': 'How do I read a PDF I bought?', 'a': 'Open My Library and tap the book. You can also download it to read offline.'},
  {'q': 'Which payment methods are accepted?', 'a': 'JazzCash, Easypaisa, debit/credit cards, bank transfer and Cash on Delivery (for hard copies).'},
  {'q': 'Can I get a refund?', 'a': 'PDFs can be refunded only for missing pages, incomplete content or a corrupted file. Hard copies can be returned after delivery. Deductions apply – see the Refund & Return Policy.'},
  {'q': 'How long does delivery take?', 'a': 'Usually 3–5 working days inside Pakistan. You can track the order from My orders.'},
];

class FaqScreen extends ConsumerWidget {
  const FaqScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = ref.watch(configProvider);
    final faqs = c.faqs.isNotEmpty ? c.faqs : defaultFaqs;
    return Scaffold(
      appBar: BackAwareAppBar(title: SpaceText(bvT('Frequently asked questions'))),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 820),
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 40),
            children: [
              for (final f in faqs)
                Card(
                  margin: const EdgeInsets.only(bottom: 10),
                  child: ExpansionTile(
                    shape: const Border(),
                    title: SpaceText('${f['q']}', style: Theme.of(context).textTheme.titleSmall),
                    childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                    children: [Align(alignment: Alignment.centerLeft, child: Text('${f['a']}'))],
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class SocialLinks extends ConsumerWidget {
  const SocialLinks({super.key, this.color});
  final Color? color;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(configProvider).social;
    const icons = {
      'facebook': Icons.facebook_rounded,
      'instagram': Icons.camera_alt_rounded,
      'x': Icons.alternate_email_rounded,
      'youtube': Icons.smart_display_rounded,
      'whatsapp': Icons.chat_rounded,
      'linkedin': Icons.work_rounded,
    };
    final links = [for (final e in icons.entries) if ('${s[e.key] ?? ''}'.startsWith('http')) (e.key, e.value, '${s[e.key]}')];
    if (links.isEmpty) return const SizedBox();
    return Wrap(
      spacing: 6,
      children: [
        for (final (name, icon, url) in links)
          IconButton(tooltip: name[0].toUpperCase() + name.substring(1), color: color, icon: Icon(icon), onPressed: () => launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication)),
      ],
    );
  }
}

/// Site footer (bottom of the home page): pages, help, contact and social links.
class SiteFooter extends ConsumerWidget {
  const SiteFooter({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = ref.watch(configProvider);
    if (!c.sectionVisible('footer')) return const SizedBox();
    // Admin → Themes → Footer style: auto follows the 3D space style, simple is
    // the classic footer, galaxy / planets / warp force that space footer.
    final space = switch (c.footerStyle) {
      'simple' => null,
      'auto' => spaceStyle.value,
      final v => spaceStyleFrom(v) ?? spaceStyle.value,
    };
    if (space != null) return _SpaceFooter(c: c, mode: SpaceMode.values[space.index], style: space, variant: spaceVariantById(c.footerStyle));
    final t = Theme.of(context).textTheme;
    final fg = Colors.white.withValues(alpha: 0.85);
    Widget link(String label, String route) => InkWell(
      onTap: () => context.push(route),
      child: Padding(padding: const EdgeInsets.symmetric(vertical: 5), child: Text(label, style: t.bodyMedium?.copyWith(color: fg))),
    );
    Widget col(String title, List<Widget> children) => SizedBox(
      width: 200,
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(title, style: t.titleSmall?.copyWith(color: Colors.white)), const SizedBox(height: 8), ...children]),
    );
    final footerText = '${c.design['footer_text'] ?? '© ${DateTime.now().year} ${c.appName}. All rights reserved.'}';
    return Container(
      margin: const EdgeInsets.only(top: 32),
      padding: const EdgeInsets.fromLTRB(24, 32, 24, 28),
      decoration: BoxDecoration(color: AppColors.fromHex(c.design['footer_color'] as String?, fallback: const Color(0xFF0B1120))),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1100),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Wrap(
                spacing: 32,
                runSpacing: 24,
                children: [
                  SizedBox(
                    width: 260,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(c.appName, style: t.titleLarge?.copyWith(color: Colors.white)),
                        const SizedBox(height: 6),
                        Text(c.description, style: t.bodySmall?.copyWith(color: fg)),
                        const SizedBox(height: 8),
                        SocialLinks(color: Colors.white),
                      ],
                    ),
                  ),
                  col(c.appName, [link('About Us', '/page/about'), link('Contact Us', '/page/contact'), link('FAQ', '/faq'), link('Support & complaints', '/support')]),
                  col('Policies', [link('Refund & Return Policy', '/refund-policy'), link('Privacy Policy', '/page/privacy'), link('Terms & Conditions', '/page/terms')]),
                  col('Contact', [
                    Text(c.contactEmail, style: t.bodyMedium?.copyWith(color: fg)),
                    if (c.contactPhone.isNotEmpty) Text(c.contactPhone, style: t.bodyMedium?.copyWith(color: fg)),
                    Text(c.contactAddress, style: t.bodyMedium?.copyWith(color: fg)),
                  ]),
                ],
              ),
              const Divider(height: 36, color: Colors.white24),
              Text(footerText, style: t.bodySmall?.copyWith(color: Colors.white60)),
            ],
          ),
        ),
      ),
    );
  }
}

/// Footer inside the 3D space: its links float as cards in the same
/// explorer the admin chose (galaxy ring, planets with moon links, warp tunnel).
class _SpaceFooter extends StatelessWidget {
  const _SpaceFooter({required this.c, required this.mode, required this.style, this.variant});
  final SiteConfig c;
  final SpaceMode mode;
  final SpaceStyle style;
  final SpaceVariant? variant;

  @override
  Widget build(BuildContext context) {
    SpaceItem link(String name, String sub, IconData icon, Color color, String route) =>
        SpaceItem(name: bvT(name), kindLabel: c.appName.toUpperCase(), sub: bvT(sub), covers: const [], color: color, icon: icon, open: (ctx) => ctx.push(route));
    SpaceItem url(String name, IconData icon, Color color, String href) =>
        SpaceItem(name: name, kindLabel: 'FOLLOW US', sub: 'Open', covers: const [], color: color, icon: icon, open: (_) => launchUrl(Uri.parse(href), mode: LaunchMode.externalApplication));
    final social = c.social;
    final groups = [
      SpaceGroup('bv', c.appName, Icons.auto_stories_rounded, [
        link('About Us', 'Who we are', Icons.info_rounded, const Color(0xFF6366F1), '/page/about'),
        link('Contact Us', c.contactEmail, Icons.mail_rounded, const Color(0xFF0EA5E9), '/page/contact'),
        link('FAQ', 'Quick answers', Icons.help_rounded, const Color(0xFF10B981), '/faq'),
        link('Support', 'Complaints & help', Icons.support_agent_rounded, const Color(0xFFF59E0B), '/support'),
      ]),
      SpaceGroup('pol', 'Policies', Icons.policy_rounded, [
        link('Refund & Return', '${c.pdfDeduction.round()}% / ${c.hardDeduction.round()}% deduction', Icons.currency_exchange_rounded, const Color(0xFFEC4899), '/refund-policy'),
        link('Privacy Policy', 'Your data', Icons.lock_rounded, const Color(0xFF8B5CF6), '/page/privacy'),
        link('Terms & Conditions', 'The rules', Icons.gavel_rounded, const Color(0xFF64748B), '/page/terms'),
      ]),
      SpaceGroup('social', 'Follow', Icons.public_rounded, [
        for (final e in const {'facebook': (Icons.facebook_rounded, Color(0xFF1877F2)), 'instagram': (Icons.camera_alt_rounded, Color(0xFFE1306C)), 'x': (Icons.alternate_email_rounded, Color(0xFF111827)), 'youtube': (Icons.smart_display_rounded, Color(0xFFFF0000)), 'whatsapp': (Icons.chat_rounded, Color(0xFF25D366)), 'linkedin': (Icons.work_rounded, Color(0xFF0A66C2))}.entries)
          if ('${social[e.key] ?? ''}'.startsWith('http')) url(e.key[0].toUpperCase() + e.key.substring(1), e.value.$1, e.value.$2, '${social[e.key]}'),
        link('Write to us', c.contactPhone.isEmpty ? c.contactAddress : c.contactPhone, Icons.location_on_rounded, const Color(0xFF14B8A6), '/page/contact'),
      ]),
    ];
    final t = Theme.of(context).textTheme;
    final footerText = '${c.design['footer_text'] ?? '© ${DateTime.now().year} ${c.appName}. All rights reserved.'}';
    return Container(
      margin: const EdgeInsets.only(top: 32),
      padding: const EdgeInsets.fromLTRB(12, 26, 12, 22),
      decoration: BoxDecoration(
        gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Colors.transparent, const Color(0xCC070A16), const Color(0xF2070A16)]),
      ),
      child: Stack(children: [
        Positioned.fill(child: Opacity(opacity: 0.5, child: SpaceBackdrop(style: style, variant: variant))),
        Column(children: [
        SpaceText(c.appName, style: t.headlineSmall?.copyWith(color: Colors.white, fontWeight: FontWeight.w800)),
        const SizedBox(height: 4),
        Text(c.tagline, style: t.bodySmall?.copyWith(color: Colors.white70)),
        const SizedBox(height: 10),
        SpaceExplorer(groups: groups, mode: mode, height: 300, hint: false, enterLabel: 'Open'),
        const SizedBox(height: 12),
        Text(footerText, style: t.bodySmall?.copyWith(color: Colors.white60)),
      ]),
      ]),
    );
  }
}
