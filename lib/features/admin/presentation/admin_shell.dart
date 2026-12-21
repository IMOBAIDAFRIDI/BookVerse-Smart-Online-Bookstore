import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/animations/motion.dart';
import '../../../core/services/firebase_providers.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/theme_controller.dart';
import '../../../core/widgets/common.dart';
import '../../auth/data/auth_repository.dart';
import '../../shell/presentation/app_shell.dart';

class AdminNavItem {
  const AdminNavItem(this.label, this.icon, this.route, {this.superOnly = false});
  final String label;
  final IconData icon;
  final String route;
  final bool superOnly;
}

const adminNav = [
  AdminNavItem('Dashboard', Icons.space_dashboard_rounded, '/admin'),
  AdminNavItem('Books & pricing', Icons.menu_book_rounded, '/admin/books'),
  AdminNavItem('Categories', Icons.category_rounded, '/admin/categories'),
  AdminNavItem('Orders & shipments', Icons.local_shipping_rounded, '/admin/orders'),
  AdminNavItem('Payments', Icons.payments_rounded, '/admin/payments'),
  AdminNavItem('Refunds', Icons.currency_exchange_rounded, '/admin/refunds'),
  AdminNavItem('PDF access', Icons.picture_as_pdf_rounded, '/admin/pdf-access'),
  AdminNavItem('Customers', Icons.people_alt_rounded, '/admin/customers'),
  AdminNavItem('Coupons', Icons.local_offer_rounded, '/admin/coupons'),
  AdminNavItem('Banners & flash sales', Icons.campaign_rounded, '/admin/promotions'),
  AdminNavItem('Reviews', Icons.reviews_rounded, '/admin/reviews'),
  AdminNavItem('Libraries', Icons.local_library_rounded, '/admin/libraries'),
  AdminNavItem('Community & reading', Icons.diversity_3_rounded, '/admin/community'),
  AdminNavItem('Complaints', Icons.support_agent_rounded, '/admin/complaints'),
  AdminNavItem('Emails', Icons.mark_email_read_rounded, '/admin/emails'),
  AdminNavItem('Push notifications', Icons.notifications_active_rounded, '/admin/push'),
  AdminNavItem('Themes', Icons.palette_rounded, '/admin/themes'),
  AdminNavItem('3D Space, Nav & Footer', Icons.rocket_launch_rounded, '/admin/space'),
  AdminNavItem('Site content (CMS)', Icons.web_rounded, '/admin/cms'),
  AdminNavItem('Website address', Icons.public_rounded, '/admin/domain'),
  AdminNavItem('Settings & AI', Icons.settings_rounded, '/admin/settings'),
  AdminNavItem('Audit log', Icons.policy_rounded, '/admin/audit'),
];

/// Responsive admin layout with a collapsible sidebar.
class AdminShell extends ConsumerStatefulWidget {
  const AdminShell({super.key, required this.child, required this.location});
  final Widget child;
  final String location;

  @override
  ConsumerState<AdminShell> createState() => _AdminShellState();
}

class _AdminShellState extends ConsumerState<AdminShell> {
  bool _collapsed = false;

  Future<void> _signOut() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Sign out?'),
        content: const Text('You will leave the admin console on this device.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Sign out')),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    await ref.read(authRepositoryProvider).signOut();
    if (mounted) context.go('/login');
  }

  @override
  Widget build(BuildContext context) {
    final roles = ref.watch(rolesProvider);
    if (roles.isLoading) return const Scaffold(body: Center(child: CircularProgressIndicator()));
    if (!ref.watch(isAdminProvider)) {
      return Scaffold(
        body: EmptyState(
          icon: Icons.admin_panel_settings_outlined,
          title: 'Administrators only',
          message: 'Your account does not have admin access.',
          actionLabel: 'Back to store',
          onAction: () => context.go('/home'),
        ),
      );
    }
    final wide = MediaQuery.sizeOf(context).width >= 1000;
    final current = adminNav.lastWhere((n) => widget.location == n.route || widget.location.startsWith('${n.route}/'), orElse: () => adminNav.first);
    final sidebar = _Sidebar(
      onSignOut: _signOut,
      collapsed: wide && _collapsed,
      current: current,
      isSuper: ref.watch(isSuperAdminProvider),
      onNavigate: (r) {
        if (!wide) Navigator.of(context).maybePop();
        context.go(r);
      },
    );
    return Scaffold(
      drawer: wide ? null : Drawer(child: sidebar),
      appBar: AppBar(
        leading: wide
            ? IconButton(tooltip: 'Collapse sidebar', onPressed: () => setState(() => _collapsed = !_collapsed), icon: const Icon(Icons.menu_open_rounded))
            : null,
        title: Text(current.label),
        actions: [
          IconButton(
            tooltip: 'Toggle theme',
            onPressed: () {
              final dark = Theme.of(context).brightness == Brightness.dark;
              ref.read(themeModeProvider.notifier).set(dark ? ThemeMode.light : ThemeMode.dark);
            },
            icon: const Icon(Icons.dark_mode_outlined),
          ),
          TextButton.icon(onPressed: () => context.go('/home'), icon: const Icon(Icons.storefront_rounded), label: const Text('Store')),
          PopupMenuButton<String>(
            tooltip: 'Account',
            icon: const Icon(Icons.account_circle_rounded),
            onSelected: (v) {
              if (v == 'signout') _signOut();
            },
            itemBuilder: (_) => [
              PopupMenuItem<String>(enabled: false, child: Text(ref.read(currentUserProvider)?.email ?? 'Administrator')),
              const PopupMenuDivider(),
              PopupMenuItem<String>(
                value: 'signout',
                child: ListTile(contentPadding: EdgeInsets.zero, leading: Icon(Icons.logout_rounded, color: AppColors.discount), title: Text('Sign out')),
              ),
            ],
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: Row(
        children: [
          if (wide) sidebar,
          Expanded(child: widget.child),
        ],
      ),
    );
  }
}

class _Sidebar extends StatelessWidget {
  const _Sidebar({required this.collapsed, required this.current, required this.onNavigate, required this.isSuper, required this.onSignOut});
  final VoidCallback onSignOut;
  final bool collapsed;
  final AdminNavItem current;
  final ValueChanged<String> onNavigate;
  final bool isSuper;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return AnimatedContainer(
      duration: Motion.of(context, Motion.normal),
      curve: Motion.emphasized,
      width: collapsed ? 76 : 260,
      decoration: BoxDecoration(color: dark ? AppColors.darkSurface : AppColors.primary),
      child: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.all(18),
              child: collapsed ? Icon(Icons.auto_stories_rounded, color: AppColors.accent) : const BrandLogo(size: 18, light: true),
            ),
            if (!collapsed)
              const Padding(
                padding: EdgeInsets.only(left: 20, bottom: 8),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: Text('ADMIN CONSOLE', style: TextStyle(color: Colors.white38, fontSize: 11, letterSpacing: 1.4)),
                ),
              ),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.symmetric(horizontal: 10),
                children: [
                  for (final n in adminNav)
                    if (!n.superOnly || isSuper)
                      Tooltip(
                        message: collapsed ? n.label : '',
                        child: Padding(
                          padding: const EdgeInsets.symmetric(vertical: 2),
                          child: Material(
                            color: n == current ? AppColors.secondary : Colors.transparent,
                            borderRadius: BorderRadius.circular(12),
                            child: InkWell(
                              borderRadius: BorderRadius.circular(12),
                              onTap: () => onNavigate(n.route),
                              child: Padding(
                                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                                child: Row(
                                  children: [
                                    Icon(n.icon, color: n == current ? Colors.white : Colors.white70, size: 21),
                                    if (!collapsed) ...[
                                      const SizedBox(width: 14),
                                      Expanded(
                                        child: Text(
                                          n.label,
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(color: n == current ? Colors.white : Colors.white70, fontWeight: FontWeight.w600),
                                        ),
                                      ),
                                    ],
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                ],
              ),
            ),
            const Divider(color: Colors.white24, height: 1),
            Tooltip(
              message: collapsed ? 'Sign out' : '',
              child: ListTile(
                contentPadding: EdgeInsets.symmetric(horizontal: collapsed ? 26 : 24),
                leading: const Icon(Icons.logout_rounded, color: Color(0xFFFCA5A5)),
                title: collapsed ? null : const Text('Sign out', style: TextStyle(color: Color(0xFFFCA5A5), fontWeight: FontWeight.w700)),
                onTap: onSignOut,
              ),
            ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
  }
}

/// Reusable responsive data table with search, filter chips and export.
class AdminTable extends StatelessWidget {
  const AdminTable({super.key, required this.columns, required this.rows, this.onRowTap, this.header, this.empty = 'Nothing here yet'});
  final List<String> columns;
  final List<List<Widget>> rows;
  final void Function(int index)? onRowTap;
  final Widget? header;
  final String empty;

  @override
  Widget build(BuildContext context) {
    return Card(
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ?header,
          if (rows.isEmpty)
            Padding(
              padding: const EdgeInsets.all(40),
              child: Center(
                child: Text(empty, style: TextStyle(color: AppColors.muted)),
              ),
            )
          else
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: DataTable(
                showCheckboxColumn: false,
                headingRowColor: WidgetStatePropertyAll(AppColors.secondary.withValues(alpha: 0.06)),
                columns: [
                  for (final c in columns)
                    DataColumn(
                      label: Text(c, style: const TextStyle(fontWeight: FontWeight.w800)),
                    ),
                ],
                rows: [
                  for (var i = 0; i < rows.length; i++)
                    DataRow(onSelectChanged: onRowTap == null ? null : (_) => onRowTap!(i), cells: [for (final c in rows[i]) DataCell(c)]),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class StatusChip extends StatelessWidget {
  const StatusChip(this.text, {super.key, this.color});
  final String text;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final c =
        color ??
        switch (text) {
          'verified' || 'delivered' || 'sent' || 'published' || 'approved' || 'demo' => AppColors.success,
          'failed' || 'cancelled' || 'rejected' || 'hidden' || 'unverified' => AppColors.discount,
          'pending' || 'queued' || 'payment_pending' => const Color(0xFFF59E0B),
          _ => AppColors.secondary,
        };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
      decoration: BoxDecoration(color: c.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(20)),
      child: Text(
        text.replaceAll('_', ' '),
        style: TextStyle(color: c, fontWeight: FontWeight.w700, fontSize: 12),
      ),
    );
  }
}

class AdminPage extends StatelessWidget {
  const AdminPage({super.key, required this.children, this.actions = const []});
  final List<Widget> children;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) => ListView(
    padding: const EdgeInsets.all(20),
    children: [
      if (actions.isNotEmpty)
        Padding(
          padding: const EdgeInsets.only(bottom: 14),
          child: Wrap(spacing: 10, runSpacing: 10, alignment: WrapAlignment.end, children: actions),
        ),
      ...children,
    ],
  );
}
