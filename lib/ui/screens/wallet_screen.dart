import 'package:fl_chart/fl_chart.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../logic/currency.dart';
import '../../logic/dates.dart';
import '../../logic/ledger.dart';
import '../../state/app_state.dart';
import '../theme.dart';
import '../widgets/common.dart';
import 'spend_editor.dart';

enum _Filter { all, earned, missed, spends }

class WalletScreen extends StatefulWidget {
  const WalletScreen({super.key});

  @override
  State<WalletScreen> createState() => _WalletScreenState();
}

class _WalletScreenState extends State<WalletScreen> {
  int _tab = 0;
  _Filter _filter = _Filter.all;
  int _limit = 80;
  Day? _monthSel;

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    final w = app.wallet;
    final today = app.today;
    final monthStart = startOfMonth(today);
    final m = summarize(app.data, app.ledger, today, from: monthStart, to: today);

    return Scaffold(
      floatingActionButton: FloatingActionButton.extended(
        key: const Key('addSpend'),
        heroTag: 'fab-spend',
        onPressed: () => openSpendEditor(context),
        icon: const Icon(Icons.shopping_bag_outlined),
        label: const Text('Spend', style: TextStyle(fontWeight: FontWeight.w700)),
      ),
      body: SafeArea(
        child: CustomScrollView(
          slivers: [
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 16, 20, 14),
                child: Text('Wallet', style: context.text.headlineMedium),
              ),
            ),
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: _BalanceCard(summary: w, month: m, currency: app.currency),
              ),
            ),
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 18, 16, 6),
                child: SegmentedButton<int>(
                  showSelectedIcon: false,
                  segments: const [
                    ButtonSegment(value: 0, label: Text('Activity'), icon: Icon(Icons.receipt_long_outlined)),
                    ButtonSegment(value: 1, label: Text('Insights'), icon: Icon(Icons.pie_chart_outline_rounded)),
                  ],
                  selected: {_tab},
                  onSelectionChanged: (v) => setState(() => _tab = v.first),
                ),
              ),
            ),
            if (_tab == 0) ..._activity(context, app) else ..._insights(context, app),
            const SliverToBoxAdapter(child: SizedBox(height: 96)),
          ],
        ),
      ),
    );
  }

  List<Widget> _activity(BuildContext context, AppState app) {
    final entries = app.ledger
        .where(
          (e) => switch (_filter) {
            _Filter.all => true,
            _Filter.earned => e.kind == EntryKind.earned,
            _Filter.missed => e.kind == EntryKind.missed,
            _Filter.spends => e.kind == EntryKind.spend,
          },
        )
        .toList();
    final shown = entries.take(_limit).toList();

    // Flatten into day headers + entries.
    final rows = <Object>[];
    Day? last;
    for (final e in shown) {
      if (last == null || !sameDay(last, e.day)) {
        final dayTotal = entries.where((x) => sameDay(x.day, e.day)).fold<double>(0, (s, x) => s + x.amount);
        rows.add((e.day, dayTotal));
        last = e.day;
      }
      rows.add(e);
    }

    return [
      SliverToBoxAdapter(
        child: SizedBox(
          height: 52,
          child: ListView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
            children: [
              for (final f in _Filter.values)
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: ChoiceChip(
                    key: Key('filter-${f.name}'),
                    showCheckmark: false,
                    label: Text(switch (f) {
                      _Filter.all => 'All',
                      _Filter.earned => 'Earned',
                      _Filter.missed => 'Missed',
                      _Filter.spends => 'Spends',
                    }),
                    selected: _filter == f,
                    onSelected: (_) => setState(() {
                      _filter = f;
                      _limit = 80;
                    }),
                  ),
                ),
            ],
          ),
        ),
      ),
      if (rows.isEmpty)
        const SliverToBoxAdapter(
          child: EmptyState(
            emoji: '👛',
            title: 'Nothing here yet',
            message: 'Complete habits to earn virtual cash. Missed days and spends show up here too.',
          ),
        ),
      SliverPadding(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        sliver: SliverList.builder(
          itemCount: rows.length,
          itemBuilder: (context, i) {
            final r = rows[i];
            if (r is (Day, double)) {
              return Padding(
                padding: const EdgeInsets.fromLTRB(4, 18, 4, 6),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        _dayLabel(r.$1, app.today),
                        style: context.text.labelLarge?.copyWith(
                          color: context.colors.muted,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    Text(
                      formatMoney(r.$2, app.currency, signed: true),
                      style: context.text.labelLarge?.copyWith(color: context.colors.muted),
                    ),
                  ],
                ),
              );
            }
            return _EntryTile(entry: r as LedgerEntry);
          },
        ),
      ),
      if (entries.length > _limit)
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: OutlinedButton(onPressed: () => setState(() => _limit += 120), child: const Text('Show more')),
          ),
        ),
    ];
  }

  String _dayLabel(Day d, Day today) {
    if (sameDay(d, today)) return 'Today';
    if (sameDay(d, addDays(today, -1))) return 'Yesterday';
    return DateFormat(d.year == today.year ? 'EEE, d MMM' : 'd MMM yyyy').format(d);
  }

  List<Widget> _insights(BuildContext context, AppState app) {
    final today = app.today;
    final month = _monthSel ?? startOfMonth(today);
    final from = month;
    final to = endOfMonth(month).isAfter(today) ? today : endOfMonth(month);
    final byCat = spendByCategory(app.data, from: from, to: to).entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    final total = byCat.fold<double>(0, (s, e) => s + e.value);
    final canNext = endOfMonth(month).isBefore(today);
    final topSpends = app.data.spends.where((s) => !s.date.isBefore(from) && !s.date.isAfter(to)).toList()
      ..sort((a, b) => b.amount.compareTo(a.amount));

    return [
      SliverPadding(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        sliver: SliverList.list(
          children: [
            const SizedBox(height: 8),
            Row(
              children: [
                IconButton(
                  key: const Key('prevMonth'),
                  icon: const Icon(Icons.chevron_left_rounded),
                  onPressed: () => setState(() => _monthSel = DateTime.utc(month.year, month.month - 1, 1)),
                ),
                Expanded(
                  child: Text(
                    DateFormat('MMMM yyyy').format(month),
                    textAlign: TextAlign.center,
                    style: context.text.titleMedium,
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.chevron_right_rounded),
                  onPressed: canNext
                      ? () => setState(() => _monthSel = DateTime.utc(month.year, month.month + 1, 1))
                      : null,
                ),
              ],
            ),
            const SectionTitle('Where your cash went'),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: byCat.isEmpty
                    ? const EmptyState(emoji: '🧾', title: 'No spends', message: 'Nothing spent this month.')
                    : Column(
                        children: [
                          SizedBox(
                            height: 190,
                            child: Stack(
                              alignment: Alignment.center,
                              children: [
                                PieChart(
                                  PieChartData(
                                    sectionsSpace: 2,
                                    centerSpaceRadius: 62,
                                    startDegreeOffset: -90,
                                    sections: [
                                      for (final e in byCat)
                                        PieChartSectionData(
                                          value: e.value,
                                          color: Color(app.categoryById(e.key).color),
                                          radius: 26,
                                          showTitle: false,
                                        ),
                                    ],
                                  ),
                                ),
                                Column(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Text('Spent', style: context.text.bodySmall?.copyWith(color: context.colors.muted)),
                                    Text(
                                      formatMoney(total, app.currency),
                                      style: context.text.titleLarge?.copyWith(fontWeight: FontWeight.w800),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 16),
                          for (final e in byCat)
                            Builder(
                              builder: (context) {
                                final c = app.categoryById(e.key);
                                return Padding(
                                  padding: const EdgeInsets.symmetric(vertical: 6),
                                  child: Row(
                                    children: [
                                      Container(
                                        width: 10,
                                        height: 10,
                                        decoration: BoxDecoration(color: Color(c.color), shape: BoxShape.circle),
                                      ),
                                      const SizedBox(width: 10),
                                      Text(c.emoji, style: const TextStyle(fontSize: 18)),
                                      const SizedBox(width: 8),
                                      Expanded(child: Text(c.name, style: context.text.bodyMedium)),
                                      Text(
                                        '${(e.value / total * 100).round()}%',
                                        style: context.text.bodySmall?.copyWith(color: context.colors.muted),
                                      ),
                                      const SizedBox(width: 12),
                                      SizedBox(
                                        width: 84,
                                        child: Text(
                                          formatMoney(e.value, app.currency),
                                          textAlign: TextAlign.right,
                                          style: context.text.bodyMedium?.copyWith(fontWeight: FontWeight.w700),
                                        ),
                                      ),
                                    ],
                                  ),
                                );
                              },
                            ),
                        ],
                      ),
              ),
            ),
            if (topSpends.isNotEmpty) ...[
              const SectionTitle('Biggest spends'),
              Card(
                child: Column(
                  children: [
                    for (final s in topSpends.take(5))
                      ListTile(
                        leading: Text(app.categoryById(s.categoryId).emoji, style: const TextStyle(fontSize: 22)),
                        title: Text(s.note.isEmpty ? app.categoryById(s.categoryId).name : s.note),
                        subtitle: Text(DateFormat('EEE, d MMM').format(s.date)),
                        trailing: Text(
                          formatMoney(-s.amount, app.currency),
                          style: context.text.bodyLarge?.copyWith(fontWeight: FontWeight.w700),
                        ),
                        onTap: () => openSpendEditor(context, spend: s),
                      ),
                  ],
                ),
              ),
            ],
            const SectionTitle('Balance, last 30 days'),
            _BalanceChart(app: app),
            const SectionTitle('Monthly cash flow'),
            _FlowChart(app: app),
          ],
        ),
      ),
    ];
  }
}

class _BalanceCard extends StatelessWidget {
  final WalletSummary summary;
  final WalletSummary month;
  final String currency;
  const _BalanceCard({required this.summary, required this.month, required this.currency});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 18),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(24),
        gradient: const LinearGradient(
          colors: [Color(0xFF7C5CFF), Color(0xFF5B3FD9)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Virtual balance',
            style: TextStyle(color: Colors.white70, fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 6),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              formatMoney(summary.balance, currency),
              key: const Key('balance'),
              style: const TextStyle(color: Colors.white, fontSize: 40, fontWeight: FontWeight.w800, letterSpacing: -1),
            ),
          ),
          if (summary.pendingToday > 0)
            Padding(
              padding: const EdgeInsets.only(top: 2),
              child: Text(
                '${formatMoney(summary.pendingToday, currency)} still to earn today',
                style: const TextStyle(color: Colors.white70, fontSize: 13),
              ),
            ),
          const SizedBox(height: 16),
          Container(
            padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 6),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(16),
            ),
            child: Row(
              children: [
                _mini('Earned', formatMoney(month.earned, currency, signed: true)),
                _divider(),
                _mini('Missed', formatMoney(-month.missed, currency)),
                _divider(),
                _mini('Spent', formatMoney(-month.spent, currency)),
              ],
            ),
          ),
          const SizedBox(height: 6),
          const Center(
            child: Text('This month', style: TextStyle(color: Colors.white60, fontSize: 11)),
          ),
        ],
      ),
    );
  }

  Widget _divider() => Container(width: 1, height: 28, color: Colors.white24);

  Widget _mini(String label, String value) => Expanded(
    child: Column(
      children: [
        Text(label, style: const TextStyle(color: Colors.white70, fontSize: 12)),
        const SizedBox(height: 2),
        FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            value,
            style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 15),
          ),
        ),
      ],
    ),
  );
}

class _EntryTile extends StatelessWidget {
  final LedgerEntry entry;
  const _EntryTile({required this.entry});

  @override
  Widget build(BuildContext context) {
    final app = context.read<AppState>();
    final e = entry;
    final String emoji, title, subtitle;
    Color tint;
    switch (e.kind) {
      case EntryKind.earned:
        emoji = e.habit!.emoji;
        title = e.habit!.name;
        subtitle = 'Habit done';
        tint = Color(e.habit!.color);
      case EntryKind.missed:
        emoji = e.habit!.emoji;
        title = e.habit!.name;
        subtitle = 'Missed';
        tint = Color(e.habit!.color);
      case EntryKind.spend:
        final c = app.categoryById(e.spend!.categoryId);
        emoji = c.emoji;
        title = e.spend!.note.isEmpty ? c.name : e.spend!.note;
        subtitle = e.spend!.note.isEmpty ? 'Spend' : 'Spend · ${c.name}';
        tint = Color(c.color);
    }
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Card(
        child: ListTile(
          onTap: e.spend != null ? () => openSpendEditor(context, spend: e.spend) : null,
          leading: EmojiAvatar(emoji: emoji, color: tint, size: 40),
          title: Text(
            title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontWeight: FontWeight.w600),
          ),
          subtitle: Text(subtitle, style: context.text.bodySmall?.copyWith(color: context.colors.muted)),
          trailing: Text(
            formatMoney(e.amount, app.currency, signed: true),
            style: context.text.titleSmall?.copyWith(
              fontWeight: FontWeight.w800,
              color: e.kind == EntryKind.earned
                  ? context.colors.earn
                  : e.kind == EntryKind.missed
                  ? context.colors.miss
                  : null,
            ),
          ),
        ),
      ),
    );
  }
}

class _BalanceChart extends StatelessWidget {
  final AppState app;
  const _BalanceChart({required this.app});

  @override
  Widget build(BuildContext context) {
    final today = app.today;
    final series = balanceSeries(app.data, app.ledger, addDays(today, -29), today);
    final values = series.map((e) => e.$2).toList();
    var minY = values.reduce((a, b) => a < b ? a : b);
    var maxY = values.reduce((a, b) => a > b ? a : b);
    if (minY > 0) minY = 0;
    if (maxY == minY) maxY = minY + 100;
    final pad = (maxY - minY) * 0.1;

    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(8, 20, 20, 12),
        child: SizedBox(
          height: 180,
          child: LineChart(
            LineChartData(
              minY: minY - (minY < 0 ? pad : 0),
              maxY: maxY + pad,
              gridData: FlGridData(
                show: true,
                drawVerticalLine: false,
                getDrawingHorizontalLine: (v) => FlLine(
                  color: v == 0 ? context.colors.muted.withValues(alpha: 0.5) : context.colors.outline,
                  strokeWidth: 1,
                ),
              ),
              borderData: FlBorderData(show: false),
              titlesData: FlTitlesData(
                topTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                rightTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                leftTitles: AxisTitles(
                  sideTitles: SideTitles(
                    showTitles: true,
                    reservedSize: 52,
                    getTitlesWidget: (v, meta) {
                      if (v == meta.max || v == meta.min) return const SizedBox();
                      return Text(
                        _compact(v, app.currency),
                        style: TextStyle(fontSize: 10, color: context.colors.muted),
                      );
                    },
                  ),
                ),
                bottomTitles: AxisTitles(
                  sideTitles: SideTitles(
                    showTitles: true,
                    reservedSize: 24,
                    interval: 1,
                    getTitlesWidget: (v, _) {
                      final i = v.toInt();
                      if (i < 0 || i >= series.length || i % 7 != 1) return const SizedBox();
                      return Padding(
                        padding: const EdgeInsets.only(top: 6),
                        child: Text(
                          DateFormat('d MMM').format(series[i].$1),
                          style: TextStyle(fontSize: 10, color: context.colors.muted),
                        ),
                      );
                    },
                  ),
                ),
              ),
              lineTouchData: LineTouchData(
                getTouchedSpotIndicator: (bar, idx) => [
                  for (final _ in idx)
                    TouchedSpotIndicatorData(
                      FlLine(color: context.colors.muted, strokeWidth: 1, dashArray: [4, 4]),
                      FlDotData(
                        getDotPainter: (_, _, _, _) => FlDotCirclePainter(
                          radius: 5,
                          color: accent,
                          strokeWidth: 2,
                          strokeColor: Theme.of(context).cardTheme.color!,
                        ),
                      ),
                    ),
                ],
                touchTooltipData: LineTouchTooltipData(
                  getTooltipColor: (_) => context.colors.surface2,
                  getTooltipItems: (spots) => [
                    for (final s in spots)
                      LineTooltipItem(
                        '${DateFormat('d MMM').format(series[s.x.toInt()].$1)}\n${formatMoney(s.y, app.currency)}',
                        TextStyle(color: context.scheme.onSurface, fontSize: 12, fontWeight: FontWeight.w600),
                      ),
                  ],
                ),
              ),
              lineBarsData: [
                LineChartBarData(
                  spots: [for (var i = 0; i < series.length; i++) FlSpot(i.toDouble(), series[i].$2)],
                  isCurved: true,
                  preventCurveOverShooting: true,
                  barWidth: 2,
                  color: accent,
                  dotData: const FlDotData(show: false),
                  belowBarData: BarAreaData(
                    show: true,
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [accent.withValues(alpha: 0.25), accent.withValues(alpha: 0.0)],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

String _compact(double v, String currency) {
  final c = currencyFor(currency);
  final f = NumberFormat.compact(locale: c.locale);
  return '${v < 0 ? '−' : ''}${c.symbol}${f.format(v.abs())}';
}

class _FlowChart extends StatelessWidget {
  final AppState app;
  const _FlowChart({required this.app});

  static const _earnColor = Color(0xFF0AAC23);
  static const _missColor = Color(0xFFEB6263);
  static const _spendColor = Color(0xFF338CED);

  @override
  Widget build(BuildContext context) {
    final today = app.today;
    final months = <(Day, WalletSummary)>[];
    for (var i = 5; i >= 0; i--) {
      final m = DateTime.utc(today.year, today.month - i, 1);
      final end = endOfMonth(m).isAfter(today) ? today : endOfMonth(m);
      months.add((m, summarize(app.data, app.ledger, today, from: m, to: end)));
    }
    var maxY = 0.0;
    for (final (_, s) in months) {
      for (final v in [s.earned, s.missed, s.spent]) {
        if (v > maxY) maxY = v;
      }
    }
    if (maxY == 0) maxY = 100;

    Widget legend(Color c, String label) => Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 10,
          height: 10,
          decoration: BoxDecoration(color: c, borderRadius: BorderRadius.circular(3)),
        ),
        const SizedBox(width: 6),
        Text(label, style: context.text.bodySmall),
      ],
    );

    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(8, 16, 16, 12),
        child: Column(
          children: [
            Wrap(
              spacing: 16,
              children: [legend(_earnColor, 'Earned'), legend(_missColor, 'Missed'), legend(_spendColor, 'Spent')],
            ),
            const SizedBox(height: 16),
            SizedBox(
              height: 180,
              child: BarChart(
                BarChartData(
                  maxY: maxY * 1.1,
                  gridData: FlGridData(
                    show: true,
                    drawVerticalLine: false,
                    getDrawingHorizontalLine: (_) => FlLine(color: context.colors.outline, strokeWidth: 1),
                  ),
                  borderData: FlBorderData(show: false),
                  barTouchData: BarTouchData(
                    touchTooltipData: BarTouchTooltipData(
                      getTooltipColor: (_) => context.colors.surface2,
                      getTooltipItem: (g, _, rod, r) => BarTooltipItem(
                        '${['Earned', 'Missed', 'Spent'][r]}\n${formatMoney(rod.toY, app.currency)}',
                        TextStyle(color: context.scheme.onSurface, fontSize: 12, fontWeight: FontWeight.w600),
                      ),
                    ),
                  ),
                  titlesData: FlTitlesData(
                    topTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                    rightTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                    leftTitles: AxisTitles(
                      sideTitles: SideTitles(
                        showTitles: true,
                        reservedSize: 48,
                        getTitlesWidget: (v, meta) {
                          if (v == meta.max) return const SizedBox();
                          return Text(
                            _compact(v, app.currency),
                            style: TextStyle(fontSize: 10, color: context.colors.muted),
                          );
                        },
                      ),
                    ),
                    bottomTitles: AxisTitles(
                      sideTitles: SideTitles(
                        showTitles: true,
                        reservedSize: 24,
                        getTitlesWidget: (v, _) => Padding(
                          padding: const EdgeInsets.only(top: 6),
                          child: Text(
                            DateFormat('MMM').format(months[v.toInt()].$1),
                            style: TextStyle(fontSize: 10, color: context.colors.muted),
                          ),
                        ),
                      ),
                    ),
                  ),
                  barGroups: [
                    for (var i = 0; i < months.length; i++)
                      BarChartGroupData(
                        x: i,
                        barsSpace: 2,
                        barRods: [
                          for (final (v, c) in [
                            (months[i].$2.earned, _earnColor),
                            (months[i].$2.missed, _missColor),
                            (months[i].$2.spent, _spendColor),
                          ])
                            BarChartRodData(
                              toY: v,
                              width: 7,
                              color: c,
                              borderRadius: const BorderRadius.vertical(top: Radius.circular(4)),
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
    );
  }
}
