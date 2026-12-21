import 'package:bookverse/core/animations/space_fx.dart';
import 'package:bookverse/core/config/texts.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/config/env.dart';
import '../../../core/errors/app_exception.dart';
import '../../../core/services/firebase_providers.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/theme_controller.dart';
import '../../../core/utils/money.dart';
import '../../../core/widgets/common.dart';
import '../../../core/widgets/back_aware_app_bar.dart';
import '../../auth/data/auth_repository.dart';
import '../../auth/presentation/auth_widgets.dart';
import '../data/profile_repository.dart';
import 'address_form.dart';

class ProfileScreen extends ConsumerWidget {
  const ProfileScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final signedIn = ref.watch(isSignedInProvider);
    final p = ref.watch(profileProvider).value;
    final stats = ref.watch(statsProvider).value;
    final isAdmin = ref.watch(isAdminProvider);
    Widget tile(IconData i, String t, String route, {String? sub}) => ListTile(
      leading: Icon(i, color: AppColors.secondary),
      title: SpaceText(t),
      subtitle: sub == null ? null : Text(sub),
      trailing: const Icon(Icons.chevron_right_rounded),
      onTap: () => context.push(route),
    );
    return Scaffold(
      body: ListView(
        padding: EdgeInsets.zero,
        children: [
          Container(
            padding: EdgeInsets.fromLTRB(20, MediaQuery.paddingOf(context).top + 20, 20, 24),
            decoration: BoxDecoration(
              gradient: AppColors.brandGradient,
              borderRadius: BorderRadius.vertical(bottom: Radius.circular(30)),
            ),
            child: Column(
              children: [
                Row(
                  children: [
                    CircleAvatar(
                      radius: 34,
                      backgroundColor: Colors.white24,
                      child: _AvatarImage(url: p?.avatarUrl, name: p?.fullName, size: 68, color: Colors.white),
                    ),
                    const SizedBox(width: 16),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            signedIn ? (p?.fullName ?? 'Reader') : 'Guest reader',
                            style: Theme.of(context).textTheme.titleLarge?.copyWith(color: Colors.white),
                          ),
                          Text(signedIn ? (p?.email ?? '') : 'Sign in to sync your books', style: const TextStyle(color: Colors.white70)),
                        ],
                      ),
                    ),
                    if (signedIn)
                      IconButton(
                        tooltip: bvT('Edit profile'),
                        onPressed: () => context.push('/profile/edit'),
                        icon: const Icon(Icons.edit_rounded, color: Colors.white),
                      ),
                  ],
                ),
                if (!signedIn) ...[
                  const SizedBox(height: 16),
                  FilledButton(
                    onPressed: () => context.push('/login'),
                    style: FilledButton.styleFrom(backgroundColor: AppColors.accent, foregroundColor: AppColors.primary),
                    child: Text(bvT('Sign in / Register')),
                  ),
                ],
                if (stats != null) ...[
                  const SizedBox(height: 20),
                  Row(
                    children: [
                      // missing values (guests, new accounts) show 0, never "null"
                      _Stat('🔥 ${stats['streak'] ?? 0}', 'day streak'),
                      _Stat('${stats['books_completed'] ?? 0}', 'books read'),
                      _Stat('${stats['points'] ?? 0}', 'points'),
                      _Stat(Money.pkr(stats['money_saved'] ?? 0).replaceFirst('Rs. ', ''), 'Rs. saved'),
                    ],
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 8),
          if (signedIn) ...[
            tile(Icons.receipt_long_rounded, 'My orders', '/orders'),
            tile(Icons.currency_exchange_rounded, 'My refunds', '/refunds', sub: 'Requests, status and refund history'),
            tile(Icons.support_agent_rounded, 'Support & complaints', '/support'),
            tile(Icons.auto_stories_rounded, 'My Library', '/library'),
            tile(Icons.favorite_rounded, 'Wishlist', '/wishlist'),
            tile(Icons.face_rounded, 'Avatar & reader profile', '/profile/avatar'),
            tile(Icons.people_alt_rounded, 'Friends & chat', '/friends'),
            tile(Icons.groups_rounded, 'Book clubs', '/clubs'),
            tile(Icons.storefront_rounded, '3D Bookstores', '/stores'),
            tile(Icons.flag_rounded, 'Reading goals & stats', '/profile/goals'),
            tile(Icons.emoji_events_rounded, 'Achievements & loyalty', '/profile/achievements'),
            tile(Icons.location_on_rounded, 'Saved addresses', '/profile/addresses'),
            tile(Icons.notifications_rounded, 'Notifications', '/notifications'),
            tile(Icons.security_rounded, 'Security', '/profile/security'),
          ],
          tile(Icons.tune_rounded, 'Settings & privacy', '/profile/settings'),
          tile(Icons.help_outline_rounded, 'Help & FAQ', '/help'),
          tile(Icons.policy_outlined, 'Refund & Return Policy', '/refund-policy'),
          tile(Icons.info_outline_rounded, 'About & policies', '/page/about'),
          if (isAdmin) tile(Icons.dashboard_customize_rounded, 'Admin dashboard', '/admin', sub: 'Administrator access'),
          if (signedIn)
            ListTile(
              leading: Icon(Icons.logout_rounded, color: AppColors.discount),
              title: SpaceText(bvT('Log out'), style: TextStyle(color: AppColors.discount)),
              onTap: () async {
                await ref.read(authRepositoryProvider).signOut();
                if (context.mounted) context.go('/home');
              },
            ),
          const SizedBox(height: 120),
        ],
      ),
    );
  }
}

class _Stat extends StatelessWidget {
  const _Stat(this.value, this.label);
  final String value;
  final String label;

  @override
  Widget build(BuildContext context) => Expanded(
    child: Column(
      children: [
        FittedBox(
          child: Text(
            value,
            style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 18),
          ),
        ),
        Text(label, style: const TextStyle(color: Colors.white70, fontSize: 11.5)),
      ],
    ),
  );
}

class EditProfileScreen extends ConsumerStatefulWidget {
  const EditProfileScreen({super.key});

  @override
  ConsumerState<EditProfileScreen> createState() => _EditProfileScreenState();
}

class _EditProfileScreenState extends ConsumerState<EditProfileScreen> {
  final _name = TextEditingController();
  final _phone = TextEditingController();
  DateTime? _dob;
  bool _loaded = false;
  bool _busy = false;

  @override
  Widget build(BuildContext context) {
    final p = ref.watch(profileProvider).value;
    if (p != null && !_loaded) {
      _loaded = true;
      _name.text = p.fullName ?? '';
      _phone.text = p.phone ?? '';
      _dob = p.dateOfBirth == null ? null : DateTime.tryParse(p.dateOfBirth!);
    }
    return Scaffold(
      appBar: BackAwareAppBar(title: SpaceText(bvT('Edit profile')), fallback: '/profile'),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          Center(
            child: Stack(
              children: [
                CircleAvatar(radius: 52, child: _AvatarImage(url: p?.avatarUrl, name: p?.fullName, size: 104)),
                Positioned(
                  right: 0,
                  bottom: 0,
                  child: IconButton.filled(
                    tooltip: bvT('Change photo'),
                    onPressed: () async {
                      final img = await ImagePicker().pickImage(source: ImageSource.gallery, maxWidth: 600, imageQuality: 80);
                      if (img == null) return;
                      try {
                        final ext = img.name.split('.').last.toLowerCase().replaceAll('jpg', 'jpeg');
                        await ref.read(profileRepositoryProvider).uploadAvatar(await img.readAsBytes(), ext);
                        ref.invalidate(profileProvider);
                      } catch (e) {
                        if (context.mounted) showAppSnack(context, AppException.from(e).message, error: true);
                      }
                    },
                    icon: const Icon(Icons.camera_alt_rounded),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 24),
          TextField(
            controller: _name,
            decoration: InputDecoration(labelText: bvT('Full name')),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _phone,
            keyboardType: TextInputType.phone,
            decoration: InputDecoration(labelText: bvT('Mobile number')),
          ),
          const SizedBox(height: 12),
          ListTile(
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
              side: BorderSide(color: AppColors.border),
            ),
            leading: const Icon(Icons.cake_rounded),
            title: SpaceText(_dob == null ? 'Birthday (for a birthday discount)' : DateFormat.yMMMMd().format(_dob!)),
            onTap: () async {
              final d = await showDatePicker(context: context, firstDate: DateTime(1920), lastDate: DateTime.now(), initialDate: _dob ?? DateTime(2000));
              if (d != null) setState(() => _dob = d);
            },
          ),
          const SizedBox(height: 24),
          FilledButton(
            onPressed: _busy
                ? null
                : () async {
                    setState(() => _busy = true);
                    try {
                      await ref.read(profileRepositoryProvider).update({
                        'full_name': _name.text.trim(),
                        'phone': _phone.text.trim().isEmpty ? null : _phone.text.trim(),
                        'date_of_birth': _dob?.toIso8601String().substring(0, 10),
                      });
                      ref.invalidate(profileProvider);
                      if (context.mounted) {
                        showAppSnack(context, 'Profile updated');
                        context.pop();
                      }
                    } catch (e) {
                      if (context.mounted) showAppSnack(context, AppException.from(e).message, error: true);
                    } finally {
                      if (mounted) setState(() => _busy = false);
                    }
                  },
            child: Text(bvT('Save changes')),
          ),
        ],
      ),
    );
  }
}

class AddressesScreen extends ConsumerWidget {
  const AddressesScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) => Scaffold(
    appBar: BackAwareAppBar(title: SpaceText(bvT('Saved addresses')), fallback: '/profile'),
    floatingActionButton: FloatingActionButton.extended(
      onPressed: () => showAddressForm(context),
      icon: const Icon(Icons.add),
      label: Text(bvT('Add address')),
    ),
    body: ref
        .watch(addressesProvider)
        .when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (e, _) => ErrorView(error: e, onRetry: () => ref.invalidate(addressesProvider)),
          data: (list) => list.isEmpty
              ? EmptyState(icon: Icons.location_off_outlined, title: bvT('No saved addresses'), message: bvT('Add an address for faster checkout.'))
              : ListView(
                  padding: const EdgeInsets.all(16),
                  children: [
                    for (final a in list)
                      Card(
                        margin: const EdgeInsets.only(bottom: 10),
                        child: ListTile(
                          leading: Icon(a.isDefault ? Icons.home_rounded : Icons.location_on_outlined, color: AppColors.secondary),
                          title: SpaceText('${a.label}${a.isDefault ? ' · Default' : ''}'),
                          subtitle: Text(bvT('${a.recipient}, ${a.phone}\n${a.oneLine}')),
                          isThreeLine: true,
                          trailing: PopupMenuButton<String>(
                            onSelected: (v) async {
                              if (v == 'edit') await showAddressForm(context, existing: a);
                              if (v == 'delete') {
                                await ref.read(profileRepositoryProvider).deleteAddress(a.id);
                                ref.invalidate(addressesProvider);
                              }
                            },
                            itemBuilder: (_) => [
                              PopupMenuItem(value: 'edit', child: Text(bvT('Edit'))),
                              PopupMenuItem(value: 'delete', child: Text(bvT('Delete'))),
                            ],
                          ),
                        ),
                      ),
                  ],
                ),
        ),
  );
}

class SecurityScreen extends ConsumerStatefulWidget {
  const SecurityScreen({super.key});

  @override
  ConsumerState<SecurityScreen> createState() => _SecurityScreenState();
}

class _SecurityScreenState extends ConsumerState<SecurityScreen> {
  final _form = GlobalKey<FormState>();
  final _current = TextEditingController();
  final _next = TextEditingController();
  bool _busy = false;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: BackAwareAppBar(title: SpaceText(bvT('Security')), fallback: '/profile'),
    body: ListView(
      padding: const EdgeInsets.all(20),
      children: [
        Text(bvT('Change password'), style: Theme.of(context).textTheme.titleMedium),
        const SizedBox(height: 12),
        Form(
          key: _form,
          child: Column(
            children: [
              ShakeField(
                controller: _current,
                label: bvT('Current password'),
                obscure: true,
                icon: Icons.lock_outline,
                validator: (v) => (v ?? '').isEmpty ? 'Required' : null,
              ),
              const SizedBox(height: 12),
              ShakeField(
                controller: _next,
                label: bvT('New password'),
                obscure: true,
                icon: Icons.lock_reset,
                validator: validatePassword,
                onChanged: (_) => setState(() {}),
              ),
              PasswordStrengthBar(password: _next.text),
            ],
          ),
        ),
        const SizedBox(height: 16),
        FilledButton(
          onPressed: _busy
              ? null
              : () async {
                  if (!_form.currentState!.validate()) return;
                  setState(() => _busy = true);
                  try {
                    await ref.read(authRepositoryProvider).changePassword(current: _current.text, next: _next.text);
                    _current.clear();
                    _next.clear();
                    if (context.mounted) showAppSnack(context, 'Password changed – a confirmation email is on its way');
                  } catch (e) {
                    if (context.mounted) showAppSnack(context, AppException.from(e).message, error: true);
                  } finally {
                    if (mounted) setState(() => _busy = false);
                  }
                },
          child: Text(bvT('Update password')),
        ),
        const SizedBox(height: 36),
        const Divider(),
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: const Icon(Icons.devices_rounded),
          title: SpaceText(bvT('Sign out of all devices')),
          onTap: () async {
            await ref.read(authRepositoryProvider).signOutEverywhere();
            if (context.mounted) context.go('/login');
          },
        ),
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: Icon(Icons.delete_forever_rounded, color: AppColors.discount),
          title: SpaceText(bvT('Delete my account'), style: TextStyle(color: AppColors.discount)),
          subtitle: Text(bvT('Removes your profile, addresses, library access and reading data. Order records are kept anonymously for accounting.')),
          onTap: () async {
            final ok = await showDialog<bool>(
              context: context,
              builder: (ctx) => AlertDialog(
                title: SpaceText(bvT('Delete account permanently?')),
                content: Text(bvT('You will lose access to all PDFs you purchased. This cannot be undone.')),
                actions: [
                  TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(bvT('Keep account'))),
                  FilledButton(
                    style: FilledButton.styleFrom(backgroundColor: AppColors.discount),
                    onPressed: () => Navigator.pop(ctx, true),
                    child: Text(bvT('Delete')),
                  ),
                ],
              ),
            );
            if (ok != true) return;
            try {
              await ref.read(authRepositoryProvider).deleteAccount();
              if (context.mounted) context.go('/home');
            } catch (e) {
              if (context.mounted) showAppSnack(context, AppException.from(e).message, error: true);
            }
          },
        ),
      ],
    ),
  );
}

class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final mode = ref.watch(themeModeProvider);
    final p = ref.watch(profileProvider).value;
    return Scaffold(
      appBar: BackAwareAppBar(title: SpaceText(bvT('Settings & privacy')), fallback: '/profile'),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text(bvT('Appearance'), style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 8),
          Builder(
            builder: (bctx) {
              return SegmentedButton<ThemeMode>(
                segments: [
                  ButtonSegment(value: ThemeMode.light, icon: Icon(Icons.light_mode_rounded), label: Text(bvT('Light'))),
                  ButtonSegment(value: ThemeMode.dark, icon: Icon(Icons.dark_mode_rounded), label: Text(bvT('Dark'))),
                  ButtonSegment(value: ThemeMode.system, icon: Icon(Icons.brightness_auto_rounded), label: Text(bvT('System'))),
                ],
                selected: {mode},
                onSelectionChanged: (s) {
                  final box = bctx.findRenderObject() as RenderBox?;
                  final origin = box == null ? Offset.zero : box.localToGlobal(box.size.center(Offset.zero));
                  final scope = ThemeRevealScope.of(context);
                  if (scope != null) {
                    scope.reveal(origin, () => ref.read(themeModeProvider.notifier).set(s.first));
                  } else {
                    ref.read(themeModeProvider.notifier).set(s.first);
                  }
                },
              );
            },
          ),
          const SizedBox(height: 24),
          if (p != null) ...[
            Text(bvT('Privacy'), style: Theme.of(context).textTheme.titleMedium),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: SpaceText(bvT('Promotional emails')),
              subtitle: Text(bvT('Offers, abandoned-cart reminders and birthday discounts. Order and security emails are always sent.')),
              value: p.marketingOptIn,
              onChanged: (v) async {
                await ref.read(profileRepositoryProvider).update({'marketing_opt_in': v});
                ref.invalidate(profileProvider);
              },
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: SpaceText(bvT('Friend & book club emails')),
              subtitle: Text(bvT('Friend requests, new club members and new editions of books you own.')),
              value: p.socialEmails,
              onChanged: (v) async {
                await ref.read(profileRepositoryProvider).update({'email_social': v});
                ref.invalidate(profileProvider);
              },
            ),
          ],
          const SizedBox(height: 12),
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.info_outline),
            title: SpaceText(bvT('About BookVerse')),
            subtitle: Text(bvT('Version 1.0.0 · Aptech eProject')),
          ),
        ],
      ),
    );
  }
}

class GoalsScreen extends ConsumerWidget {
  const GoalsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final stats = ref.watch(statsProvider);
    final goals = ref.watch(goalsProvider).value ?? const [];
    return Scaffold(
      appBar: BackAwareAppBar(title: SpaceText(bvT('Reading goals & stats')), fallback: '/profile'),
      body: stats.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => ErrorView(error: e, onRetry: () => ref.invalidate(statsProvider)),
        data: (s) {
          final days = ((s['last_7_days'] as List?) ?? const []).cast<Map>();
          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Row(
                children: [
                  _MetricCard('🔥', '${s['streak']}', 'Day streak'),
                  _MetricCard('⏱', '${s['total_minutes']}', 'Minutes read'),
                  _MetricCard('📚', '${s['books_completed']}', 'Books finished'),
                ],
              ),
              const SizedBox(height: 16),
              Card(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(12, 18, 18, 8),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Padding(
                        padding: EdgeInsets.only(left: 8, bottom: 12),
                        child: Text(bvT('Minutes read – last 7 days'), style: TextStyle(fontWeight: FontWeight.w700)),
                      ),
                      SizedBox(
                        height: 180,
                        child: BarChart(
                          BarChartData(
                            gridData: const FlGridData(show: false),
                            borderData: FlBorderData(show: false),
                            titlesData: FlTitlesData(
                              topTitles: const AxisTitles(),
                              rightTitles: const AxisTitles(),
                              leftTitles: const AxisTitles(sideTitles: SideTitles(showTitles: true, reservedSize: 30)),
                              bottomTitles: AxisTitles(
                                sideTitles: SideTitles(
                                  showTitles: true,
                                  getTitlesWidget: (v, _) => Text(
                                    v.toInt() < days.length ? DateFormat.E().format(DateTime.parse(days[v.toInt()]['day'] as String)) : '',
                                    style: const TextStyle(fontSize: 11),
                                  ),
                                ),
                              ),
                            ),
                            barGroups: [
                              for (var i = 0; i < days.length; i++)
                                BarChartGroupData(
                                  x: i,
                                  barRods: [
                                    BarChartRodData(
                                      toY: (days[i]['minutes'] as num).toDouble(),
                                      width: 18,
                                      color: AppColors.secondary,
                                      borderRadius: BorderRadius.circular(6),
                                    ),
                                  ],
                                ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Text(bvT('Your goals'), style: Theme.of(context).textTheme.titleMedium),
              for (final (period, label, def) in const [('daily', 'Daily minutes', 20), ('weekly', 'Weekly minutes', 120), ('monthly', 'Monthly books', 2)])
                Builder(
                  builder: (context) {
                    final g = goals.where((x) => x['period'] == period).firstOrNull;
                    final target = (g?['target'] as int?) ?? def;
                    final done = switch (period) {
                      'daily' => s['minutes_today'],
                      'weekly' => s['minutes_week'],
                      _ => s['books_completed'],
                    } as num;
                    return Card(
                      margin: const EdgeInsets.only(top: 10),
                      child: ListTile(
                        title: SpaceText(label),
                        subtitle: Padding(
                          padding: const EdgeInsets.only(top: 6),
                          child: LinearProgressIndicator(
                            value: (done / target).clamp(0, 1).toDouble(),
                            minHeight: 6,
                            color: AppColors.success,
                            borderRadius: BorderRadius.circular(4),
                          ),
                        ),
                        trailing: TextButton(
                          child: Text(bvT('$done / $target')),
                          onPressed: () async {
                            final c = TextEditingController(text: '$target');
                            final v = await showDialog<int>(
                              context: context,
                              builder: (ctx) => AlertDialog(
                                title: SpaceText(bvT('Set $label goal')),
                                content: TextField(controller: c, keyboardType: TextInputType.number),
                                actions: [FilledButton(onPressed: () => Navigator.pop(ctx, int.tryParse(c.text)), child: Text(bvT('Save')))],
                              ),
                            );
                            if (v == null || v <= 0) return;
                            await ref.read(profileRepositoryProvider).setGoal(period, period == 'monthly' ? 'books' : 'minutes', v);
                            ref.invalidate(goalsProvider);
                          },
                        ),
                      ),
                    );
                  },
                ),
            ],
          );
        },
      ),
    );
  }
}

class _MetricCard extends StatelessWidget {
  const _MetricCard(this.emoji, this.value, this.label);
  final String emoji;
  final String value;
  final String label;

  @override
  Widget build(BuildContext context) => SpaceEntrance(child: Expanded(
    child: Card(
      margin: const EdgeInsets.symmetric(horizontal: 4),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 16),
        child: Column(
          children: [
            Text(emoji, style: const TextStyle(fontSize: 24)),
            Text(value, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800)),
            Text(label, style: TextStyle(color: AppColors.muted, fontSize: 12)),
          ],
        ),
      ),
    ),
  ));
}

class AchievementsScreen extends ConsumerWidget {
  const AchievementsScreen({super.key});

  static const _icons = <String, IconData>{
    'shopping_bag': Icons.shopping_bag_rounded,
    'auto_stories': Icons.auto_stories_rounded,
    'menu_book': Icons.menu_book_rounded,
    'local_fire_department': Icons.local_fire_department_rounded,
    'whatshot': Icons.whatshot_rounded,
    'schedule': Icons.schedule_rounded,
    'rate_review': Icons.rate_review_rounded,
    'collections_bookmark': Icons.collections_bookmark_rounded,
  };

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final stats = ref.watch(statsProvider).value;
    final ledger = ref.watch(_loyaltyProvider).value ?? const [];
    final ach = ((stats?['achievements'] as List?) ?? const []).cast<Map>();
    return Scaffold(
      appBar: BackAwareAppBar(title: SpaceText(bvT('Achievements & loyalty')), fallback: '/profile'),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(gradient: AppColors.brandGradient, borderRadius: BorderRadius.circular(22)),
            child: Row(
              children: [
                Icon(Icons.stars_rounded, color: AppColors.accent, size: 44),
                const SizedBox(width: 14),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${stats?['points'] ?? 0} points',
                      style: const TextStyle(color: Colors.white, fontSize: 24, fontWeight: FontWeight.w800),
                    ),
                    Text(bvT('1 point per Rs. 100 spent · bonus points for achievements'), style: TextStyle(color: Colors.white70, fontSize: 12)),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          GridView.count(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            crossAxisCount: MediaQuery.sizeOf(context).width > 700 ? 4 : 2,
            childAspectRatio: 1.05,
            crossAxisSpacing: 10,
            mainAxisSpacing: 10,
            children: [
              for (final a in ach)
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Opacity(
                      opacity: a['unlocked_at'] == null ? 0.4 : 1,
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(_icons[a['icon']] ?? Icons.emoji_events_rounded, size: 36, color: a['unlocked_at'] == null ? AppColors.muted : AppColors.accent),
                          const SizedBox(height: 6),
                          Text(a['title'] as String, style: const TextStyle(fontWeight: FontWeight.w800)),
                          Text(
                            a['description'] as String,
                            textAlign: TextAlign.center,
                            style: TextStyle(fontSize: 11.5, color: AppColors.muted),
                          ),
                          Text(
                            '+${a['points']} pts',
                            style: TextStyle(fontSize: 11.5, color: AppColors.secondary, fontWeight: FontWeight.w700),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 16),
          Text(bvT('Points history'), style: Theme.of(context).textTheme.titleMedium),
          for (final l in ledger)
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: SpaceText(l['reason'] as String),
              subtitle: Text(DateFormat.yMMMd().format(DateTime.parse(l['created_at'] as String))),
              trailing: Text(
                '${(l['points'] as int) > 0 ? '+' : ''}${l['points']}',
                style: TextStyle(fontWeight: FontWeight.w800, color: (l['points'] as int) > 0 ? AppColors.success : AppColors.discount),
              ),
            ),
        ],
      ),
    );
  }
}

final _loyaltyProvider = FutureProvider((ref) {
  ref.watch(currentUserProvider);
  return ref.watch(profileRepositoryProvider).loyalty();
});

class NotificationsScreen extends ConsumerWidget {
  const NotificationsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    IconData icon(String t) => switch (t) {
      'order' => Icons.local_shipping_rounded,
      'library' => Icons.auto_stories_rounded,
      'price_drop' => Icons.trending_down_rounded,
      'stock' => Icons.inventory_2_rounded,
      'promo' => Icons.local_offer_rounded,
      _ => Icons.notifications_rounded,
    };
    return Scaffold(
      appBar: AppBar(
        leading: backFallbackLeading(context, '/home'),
        title: SpaceText(bvT('Notifications')),
        actions: [TextButton(onPressed: () => ref.read(profileRepositoryProvider).markRead(null), child: Text(bvT('Mark all read')))],
      ),
      body: ref
          .watch(notificationsProvider)
          .when(
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (e, _) => ErrorView(error: e, onRetry: () => ref.invalidate(notificationsProvider)),
            data: (list) => list.isEmpty
                ? EmptyState(
                    icon: Icons.notifications_none_rounded,
                    title: bvT("You're all caught up"),
                    message: bvT('Order updates, price drops and new library books will show up here.'),
                  )
                : ListView.separated(
                    itemCount: list.length,
                    separatorBuilder: (_, _) => const Divider(),
                    itemBuilder: (_, i) {
                      final n = list[i];
                      return ListTile(
                        tileColor: n.isRead ? null : AppColors.secondary.withValues(alpha: 0.05),
                        leading: CircleAvatar(
                          backgroundColor: AppColors.secondary.withValues(alpha: 0.12),
                          child: Icon(icon(n.type), color: AppColors.secondary),
                        ),
                        title: SpaceText(n.title, style: TextStyle(fontWeight: n.isRead ? FontWeight.w500 : FontWeight.w800)),
                        subtitle: Text(bvT('${n.body}\n${DateFormat.MMMd().add_jm().format(n.createdAt)}')),
                        isThreeLine: true,
                        onTap: () {
                          ref.read(profileRepositoryProvider).markRead(n.id);
                          if (n.route != null) context.push(n.route!);
                        },
                      );
                    },
                  ),
          ),
    );
  }
}

class HelpScreen extends StatelessWidget {
  const HelpScreen({super.key});

  static const faqs = [
    ('How is the PDF price calculated?', 'Every PDF costs exactly 50% of the hard copy selling price. Discounts apply equally to both formats.'),
    ('When can I read a PDF I bought?', 'Immediately after your online payment is verified. It is added to My Library automatically.'),
    ('Can I pay cash on delivery?', 'Yes, for hard copies. PDFs require online payment (JazzCash, EasyPaisa or card).'),
    ('How much is delivery?', 'Rs. 250 for hard copies, free above Rs. 5,000. PDFs never have delivery charges.'),
    ('Can I share my PDF?', 'PDFs are licensed to your account and watermarked. Access links expire after a few minutes.'),
    ('How do refunds work?', 'Request a refund from the order page. Refunded PDFs are removed from your library.'),
    ('Are the discounts real?', 'Discounts are only shown against a verified original price. Demo-store prices are clearly labelled.'),
  ];

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: BackAwareAppBar(title: SpaceText(bvT('Help & FAQ')), fallback: '/profile'),
    body: ListView(
      padding: const EdgeInsets.all(16),
      children: [
        for (final (q, a) in faqs)
          Card(
            margin: const EdgeInsets.only(bottom: 8),
            child: ExpansionTile(title: SpaceText(q), childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16), children: [Text(a)]),
          ),
        const SizedBox(height: 16),
        ListTile(
          leading: const Icon(Icons.mail_outline_rounded),
          title: SpaceText(bvT('Contact support')),
          subtitle: const Text(Env.supportEmail),
          onTap: () => launchUrl(Uri.parse('mailto:${Env.supportEmail}')),
        ),
      ],
    ),
  );
}


/// Profile photo with a fallback: the person's initials (or an icon) when there
/// is no photo or it cannot be loaded (e.g. an expired Google photo link).
class _AvatarImage extends StatelessWidget {
  const _AvatarImage({this.url, this.name, required this.size, this.color});
  final String? url;
  final String? name;
  final double size;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final parts = (name ?? '').trim().split(RegExp(r'\s+')).where((w) => w.isNotEmpty).toList();
    final initials = parts.take(2).map((w) => w[0].toUpperCase()).join();
    final fallback = initials.isEmpty
        ? Icon(Icons.person_rounded, size: size * 0.52, color: color)
        : Text(initials, style: TextStyle(fontSize: size * 0.36, fontWeight: FontWeight.w800, color: color));
    if (url == null || url!.isEmpty) return fallback;
    return ClipOval(
      child: Image.network(url!, width: size, height: size, fit: BoxFit.cover, errorBuilder: (_, _, _) => Center(child: fallback)),
    );
  }
}
