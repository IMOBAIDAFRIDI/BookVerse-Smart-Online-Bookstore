import 'package:fl_chart/fl_chart.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/utils/money.dart';
import '../../../core/widgets/book_cover.dart';
import '../../../core/widgets/common.dart';
import '../data/admin_repository.dart';
import 'export_utils.dart';

class AdminDashboardScreen extends ConsumerStatefulWidget {
  const AdminDashboardScreen({super.key});

  @override
  ConsumerState<AdminDashboardScreen> createState() => _AdminDashboardScreenState();
}

class _AdminDashboardScreenState extends ConsumerState<AdminDashboardScreen> {
  int _days = 30;

  @override
  Widget build(BuildContext context) {
    return ref
        .watch(adminStatsProvider(_days))
        .when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (e, _) => ErrorView(error: e, onRetry: () => ref.invalidate(adminStatsProvider(_days))),
          data: (s) {
            final daily = ((s['daily_sales'] as List?) ?? const []).cast<Map>();
            final monthly = ((s['monthly_sales'] as List?) ?? const []).cast<Map>();
            final growth = ((s['customer_growth'] as List?) ?? const []).cast<Map>();
            final best = ((s['bestsellers'] as List?) ?? const []).cast<Map>();
            final low = ((s['low_stock'] as List?) ?? const []).cast<Map>();
            final pay = Map<String, dynamic>.from((s['payment_status'] as Map?) ?? const {});
            final wide = MediaQuery.sizeOf(context).width >= 1200;
            Widget kpi(String label, String value, IconData icon, Color c) => SizedBox(
              width: wide ? 260 : 220,
              child: Card(
                child: Padding(
                  padding: const EdgeInsets.all(18),
                  child: Row(
                    children: [
                      Container(
                        width: 46,
                        height: 46,
                        decoration: BoxDecoration(color: c.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(14)),
                        child: Icon(icon, color: c),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(label, style: TextStyle(color: AppColors.muted, fontSize: 12.5)),
                            FittedBox(
                              fit: BoxFit.scaleDown,
                              alignment: Alignment.centerLeft,
                              child: Text(value, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800)),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            );
            return RefreshIndicator(
              onRefresh: () async => ref.invalidate(adminStatsProvider(_days)),
              child: ListView(
                padding: const EdgeInsets.all(20),
                children: [
                  Row(
                    children: [
                      Text('Overview', style: Theme.of(context).textTheme.headlineSmall),
                      const Spacer(),
                      SegmentedButton<int>(
                        segments: const [
                          ButtonSegment(value: 7, label: Text('7d')),
                          ButtonSegment(value: 30, label: Text('30d')),
                          ButtonSegment(value: 90, label: Text('90d')),
                          ButtonSegment(value: 365, label: Text('1y')),
                        ],
                        selected: {_days},
                        onSelectionChanged: (v) => setState(() => _days = v.first),
                      ),
                      const SizedBox(width: 10),
                      PopupMenuButton<String>(
                        tooltip: 'Export report',
                        icon: const Icon(Icons.download_rounded),
                        onSelected: (v) {
                          final headers = ['Date', 'Revenue (PKR)', 'Orders'];
                          final rows = [
                            for (final d in daily) [d['day'], d['revenue'], d['orders']],
                          ];
                          v == 'csv' ? exportCsv('bookverse_sales_${_days}d', headers, rows) : exportPdf('Sales report ($_days days)', headers, rows);
                        },
                        itemBuilder: (_) => const [
                          PopupMenuItem(value: 'csv', child: Text('Export sales – Excel (CSV)')),
                          PopupMenuItem(value: 'pdf', child: Text('Export sales – PDF')),
                        ],
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  // Libraries: the 3D / walk-in library readers enter is chosen here
                  Card(
                    color: Theme.of(context).colorScheme.primaryContainer,
                    child: ListTile(
                      leading: const Icon(Icons.local_library_rounded, size: 36),
                      title: const Text('Libraries', style: TextStyle(fontWeight: FontWeight.w700)),
                      subtitle: const Text('Choose which library readers enter (10 walk-in, Orbital 3D, Glass Dome 3D, 360°), its view, reading environments and sounds'),
                      trailing: FilledButton.icon(onPressed: () => context.go('/admin/libraries'), icon: const Icon(Icons.arrow_forward_rounded), label: const Text('Open Libraries')),
                      onTap: () => context.go('/admin/libraries'),
                    ),
                  ),
                  const SizedBox(height: 14),
                  Wrap(
                    spacing: 12,
                    runSpacing: 12,
                    children: [
                      kpi('Gross sales', Money.pkr(s['gross_sales'] ?? s['total_revenue']), Icons.point_of_sale_rounded, AppColors.secondary),
                      kpi('Refunded', Money.pkr(s['refunded_total'] ?? 0), Icons.currency_exchange_rounded, AppColors.discount),
                      kpi('Net revenue', Money.pkr(s['net_revenue'] ?? s['total_revenue']), Icons.account_balance_wallet_rounded, AppColors.success),
                      kpi('Total orders', '${s['total_orders']}', Icons.receipt_long_rounded, AppColors.secondary),
                      kpi('Customers', '${s['total_customers']}', Icons.people_alt_rounded, const Color(0xFF0EA5E9)),
                      kpi('Hard copy sales', Money.pkr(s['physical_sales']), Icons.menu_book_rounded, const Color(0xFFB45309)),
                      kpi('PDF sales', Money.pkr(s['pdf_sales']), Icons.picture_as_pdf_rounded, AppColors.discount),
                      kpi('Pending deliveries', '${s['pending_deliveries']}', Icons.local_shipping_rounded, const Color(0xFFF59E0B)),
                      kpi('Discounts given', Money.pkr(s['total_discounts']), Icons.local_offer_rounded, AppColors.secondary),
                      kpi('Digital downloads', '${s['digital_downloads']}', Icons.download_done_rounded, const Color(0xFF38BDF8)),
                    ],
                  ),
                  const SizedBox(height: 14),
                  Wrap(
                    spacing: 10,
                    runSpacing: 10,
                    children: [
                      if ((s['unverified_prices'] as int? ?? 0) > 0)
                        ActionChip(
                          avatar: Icon(Icons.price_check_rounded, color: AppColors.discount),
                          label: Text('${s['unverified_prices']} books need price verification'),
                          onPressed: () => context.go('/admin/books?filter=unverified'),
                        ),
                      if ((s['pending_refunds'] as int? ?? 0) > 0)
                        ActionChip(
                          avatar: const Icon(Icons.currency_exchange_rounded),
                          label: Text('${s['pending_refunds']} refund requests'),
                          onPressed: () => context.go('/admin/refunds'),
                        ),
                      if ((s['reported_reviews'] as int? ?? 0) > 0)
                        ActionChip(
                          avatar: const Icon(Icons.flag_rounded),
                          label: Text('${s['reported_reviews']} reported reviews'),
                          onPressed: () => context.go('/admin/reviews'),
                        ),
                      if (low.isNotEmpty)
                        ActionChip(
                          avatar: const Icon(Icons.inventory_2_rounded),
                          label: Text('${low.length} low-stock books'),
                          onPressed: () => context.go('/admin/books?filter=low_stock'),
                        ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  _ChartCard(
                    title: 'Daily sales (verified revenue)',
                    height: 260,
                    child: LineChart(
                      LineChartData(
                        gridData: FlGridData(drawVerticalLine: false, getDrawingHorizontalLine: (_) => FlLine(color: AppColors.border, strokeWidth: 1)),
                        borderData: FlBorderData(show: false),
                        titlesData: FlTitlesData(
                          topTitles: const AxisTitles(),
                          rightTitles: const AxisTitles(),
                          leftTitles: const AxisTitles(sideTitles: SideTitles(showTitles: true, reservedSize: 56)),
                          bottomTitles: AxisTitles(
                            sideTitles: SideTitles(
                              showTitles: true,
                              interval: (daily.length / 6).ceilToDouble().clamp(1, 100),
                              getTitlesWidget: (v, _) {
                                final i = v.toInt();
                                if (i < 0 || i >= daily.length) return const SizedBox();
                                final d = DateTime.parse(daily[i]['day'] as String);
                                return Text('${d.day}/${d.month}', style: const TextStyle(fontSize: 10));
                              },
                            ),
                          ),
                        ),
                        lineBarsData: [
                          LineChartBarData(
                            isCurved: true,
                            color: AppColors.secondary,
                            barWidth: 3,
                            dotData: const FlDotData(show: false),
                            belowBarData: BarAreaData(
                              show: true,
                              gradient: LinearGradient(
                                begin: Alignment.topCenter,
                                end: Alignment.bottomCenter,
                                colors: [AppColors.secondary.withValues(alpha: 0.3), Colors.transparent],
                              ),
                            ),
                            spots: [for (var i = 0; i < daily.length; i++) FlSpot(i.toDouble(), (daily[i]['revenue'] as num).toDouble())],
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  Wrap(
                    spacing: 16,
                    runSpacing: 16,
                    children: [
                      SizedBox(
                        width: wide ? 420 : double.infinity,
                        child: _ChartCard(
                          title: 'Hard copy vs PDF revenue',
                          height: 220,
                          child: Row(
                            children: [
                              Expanded(
                                child: PieChart(
                                  PieChartData(
                                    sectionsSpace: 3,
                                    centerSpaceRadius: 42,
                                    sections: [
                                      PieChartSectionData(
                                        value: (s['physical_sales'] as num).toDouble() + 0.0001,
                                        color: const Color(0xFF38BDF8),
                                        title: '',
                                        radius: 44,
                                      ),
                                      PieChartSectionData(
                                        value: (s['pdf_sales'] as num).toDouble() + 0.0001,
                                        color: AppColors.secondary,
                                        title: '',
                                        radius: 44,
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                              Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  _Legend(const Color(0xFF38BDF8), 'Hard copies', '${s['physical_units']} units'),
                                  const SizedBox(height: 10),
                                  _Legend(AppColors.secondary, 'PDFs', '${s['pdf_units']} active licences'),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ),
                      SizedBox(
                        width: wide ? 420 : double.infinity,
                        child: _ChartCard(
                          title: 'Monthly revenue',
                          height: 220,
                          child: BarChart(
                            BarChartData(
                              gridData: const FlGridData(show: false),
                              borderData: FlBorderData(show: false),
                              titlesData: FlTitlesData(
                                topTitles: const AxisTitles(),
                                rightTitles: const AxisTitles(),
                                leftTitles: const AxisTitles(),
                                bottomTitles: AxisTitles(
                                  sideTitles: SideTitles(
                                    showTitles: true,
                                    getTitlesWidget: (v, _) =>
                                        Text((monthly[v.toInt()]['month'] as String).split(' ').first, style: const TextStyle(fontSize: 10)),
                                  ),
                                ),
                              ),
                              barGroups: [
                                for (var i = 0; i < monthly.length; i++)
                                  BarChartGroupData(
                                    x: i,
                                    barRods: [
                                      BarChartRodData(
                                        toY: (monthly[i]['revenue'] as num).toDouble(),
                                        width: 22,
                                        color: AppColors.accent,
                                        borderRadius: BorderRadius.circular(6),
                                      ),
                                    ],
                                  ),
                              ],
                            ),
                          ),
                        ),
                      ),
                      SizedBox(
                        width: wide ? 320 : double.infinity,
                        child: _ChartCard(
                          title: 'Customer growth',
                          height: 220,
                          child: LineChart(
                            LineChartData(
                              gridData: const FlGridData(show: false),
                              borderData: FlBorderData(show: false),
                              titlesData: FlTitlesData(
                                topTitles: const AxisTitles(),
                                rightTitles: const AxisTitles(),
                                leftTitles: const AxisTitles(),
                                bottomTitles: AxisTitles(
                                  sideTitles: SideTitles(
                                    showTitles: true,
                                    getTitlesWidget: (v, _) => Text(growth[v.toInt()]['month'] as String, style: const TextStyle(fontSize: 10)),
                                  ),
                                ),
                              ),
                              lineBarsData: [
                                LineChartBarData(
                                  color: AppColors.success,
                                  barWidth: 3,
                                  spots: [for (var i = 0; i < growth.length; i++) FlSpot(i.toDouble(), (growth[i]['customers'] as num).toDouble())],
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  Wrap(
                    spacing: 16,
                    runSpacing: 16,
                    children: [
                      SizedBox(
                        width: wide ? 560 : double.infinity,
                        child: Card(
                          child: Padding(
                            padding: const EdgeInsets.all(16),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Text('Bestselling books', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
                                if (best.isEmpty)
                                  Padding(
                                    padding: EdgeInsets.all(16),
                                    child: Text('No sales yet', style: TextStyle(color: AppColors.muted)),
                                  ),
                                for (final b in best)
                                  ListTile(
                                    contentPadding: EdgeInsets.zero,
                                    leading: SizedBox(
                                      width: 34,
                                      child: BookCover(url: b['cover_url'] as String?, title: b['title'] as String, radius: 4),
                                    ),
                                    title: Text(b['title'] as String, maxLines: 1, overflow: TextOverflow.ellipsis),
                                    subtitle: Text('${b['units']} units'),
                                    trailing: Text(Money.pkr(b['revenue']), style: const TextStyle(fontWeight: FontWeight.w700)),
                                    onTap: () => context.go('/admin/books/${b['id']}'),
                                  ),
                              ],
                            ),
                          ),
                        ),
                      ),
                      SizedBox(
                        width: wide ? 400 : double.infinity,
                        child: Card(
                          child: Padding(
                            padding: const EdgeInsets.all(16),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Text('Low stock', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
                                if (low.isEmpty)
                                  Padding(
                                    padding: EdgeInsets.all(16),
                                    child: Text('All stock levels healthy', style: TextStyle(color: AppColors.muted)),
                                  ),
                                for (final b in low)
                                  ListTile(
                                    contentPadding: EdgeInsets.zero,
                                    title: Text(b['title'] as String, maxLines: 1, overflow: TextOverflow.ellipsis),
                                    trailing: Text(
                                      '${b['quantity']} left',
                                      style: TextStyle(
                                        fontWeight: FontWeight.w800,
                                        color: (b['quantity'] as int) == 0 ? AppColors.discount : const Color(0xFFF59E0B),
                                      ),
                                    ),
                                    onTap: () => context.go('/admin/books/${b['id']}'),
                                  ),
                                const Divider(),
                                const Text('Payment status', style: TextStyle(fontWeight: FontWeight.w800)),
                                const SizedBox(height: 6),
                                Wrap(spacing: 8, children: [for (final e in pay.entries) Chip(label: Text('${e.key}: ${e.value}'))]),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  _MoreAnalytics(s: s, wide: wide),
                ],
              ),
            );
          },
        );
  }
}

/// Weekly / yearly sales, payment success, refund statistics and most viewed books.
class _MoreAnalytics extends StatelessWidget {
  const _MoreAnalytics({required this.s, required this.wide});
  final Map<String, dynamic> s;
  final bool wide;

  Widget _bars(List<Map> rows, String label, String value, Color color) => BarChart(
    BarChartData(
      gridData: const FlGridData(show: false),
      borderData: FlBorderData(show: false),
      titlesData: FlTitlesData(
        topTitles: const AxisTitles(),
        rightTitles: const AxisTitles(),
        leftTitles: const AxisTitles(),
        bottomTitles: AxisTitles(sideTitles: SideTitles(showTitles: true, getTitlesWidget: (v, _) => Text('${rows[v.toInt()][label]}', style: const TextStyle(fontSize: 9)))),
      ),
      barGroups: [
        for (var i = 0; i < rows.length; i++)
          BarChartGroupData(x: i, barRods: [BarChartRodData(toY: (rows[i][value] as num).toDouble(), width: 14, color: color, borderRadius: BorderRadius.circular(4))]),
      ],
    ),
  );

  @override
  Widget build(BuildContext context) {
    final weekly = ((s['weekly_sales'] as List?) ?? const []).cast<Map>();
    final yearly = ((s['yearly_sales'] as List?) ?? const []).cast<Map>();
    final pay = (s['payments_summary'] as Map?) ?? const {};
    final ref = (s['refund_stats'] as Map?) ?? const {};
    final viewed = ((s['most_viewed'] as List?) ?? const []).cast<Map>();
    Widget stat(String l, Object? v, Color c) => SizedBox(
      width: 150,
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('${v ?? 0}', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800, color: c)),
        Text(l, style: TextStyle(color: AppColors.muted, fontSize: 12)),
      ]),
    );
    return Wrap(spacing: 16, runSpacing: 16, children: [
      if (weekly.isNotEmpty) SizedBox(width: wide ? 520 : double.infinity, child: _ChartCard(title: 'Weekly revenue (12 weeks)', height: 200, child: _bars(weekly, 'week', 'revenue', AppColors.secondary))),
      if (yearly.isNotEmpty) SizedBox(width: wide ? 300 : double.infinity, child: _ChartCard(title: 'Yearly revenue', height: 200, child: _bars(yearly, 'year', 'revenue', AppColors.success))),
      SizedBox(
        width: wide ? 460 : double.infinity,
        child: Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Text('Payments', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
              const SizedBox(height: 10),
              Wrap(spacing: 8, runSpacing: 12, children: [
                stat('Successful', pay['successful'], AppColors.success),
                stat('Pending', pay['pending'], const Color(0xFFF59E0B)),
                stat('Failed / expired', pay['failed'], AppColors.discount),
                stat('Refunded', pay['refunded'], AppColors.secondary),
              ]),
              const Divider(height: 26),
              Row(children: [
                const Expanded(child: Text('Refunds', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16))),
                TextButton(onPressed: () => context.go('/admin/refunds'), child: const Text('Open')),
              ]),
              Wrap(spacing: 8, runSpacing: 12, children: [
                stat('Requests', ref['requests'], AppColors.secondary),
                stat('Open', ref['open'], const Color(0xFFF59E0B)),
                stat('Refunded', ref['refunded'], AppColors.success),
                stat('Rejected', ref['rejected'], AppColors.discount),
                stat('Amount refunded', Money.pkr(ref['refunded_amount'] ?? 0), AppColors.success),
                stat('Deductions kept', Money.pkr(ref['deductions'] ?? 0), AppColors.secondary),
              ]),
              if ((s['open_complaints'] as int? ?? 0) > 0) ...[
                const Divider(height: 26),
                ActionChip(avatar: const Icon(Icons.support_agent_rounded, size: 18), label: Text('${s['open_complaints']} open complaints'), onPressed: () => context.go('/admin/complaints')),
              ],
            ]),
          ),
        ),
      ),
      SizedBox(
        width: wide ? 420 : double.infinity,
        child: Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Text('Most viewed books', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
              Text('Distinct signed-in readers who opened the book', style: TextStyle(color: AppColors.muted, fontSize: 12)),
              if (viewed.isEmpty) Padding(padding: const EdgeInsets.all(16), child: Text('No views yet', style: TextStyle(color: AppColors.muted))),
              for (final v in viewed)
                ListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  title: Text('${v['title']}', maxLines: 1, overflow: TextOverflow.ellipsis),
                  trailing: Text('${v['viewers']} readers', style: const TextStyle(fontWeight: FontWeight.w700)),
                  onTap: () => context.go('/admin/books/${v['id']}'),
                ),
            ]),
          ),
        ),
      ),
    ]);
  }
}

class _ChartCard extends StatelessWidget {
  const _ChartCard({required this.title, required this.child, this.height = 240});
  final String title;
  final Widget child;
  final double height;

  @override
  Widget build(BuildContext context) => Card(
    child: Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
          const SizedBox(height: 14),
          SizedBox(height: height, child: child),
        ],
      ),
    ),
  );
}

class _Legend extends StatelessWidget {
  const _Legend(this.color, this.label, this.sub);
  final Color color;
  final String label;
  final String sub;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      Container(
        width: 12,
        height: 12,
        decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(3)),
      ),
      const SizedBox(width: 8),
      Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: const TextStyle(fontWeight: FontWeight.w700)),
          Text(sub, style: TextStyle(fontSize: 11.5, color: AppColors.muted)),
        ],
      ),
    ],
  );
}
