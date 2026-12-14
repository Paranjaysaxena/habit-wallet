import 'package:fl_chart/fl_chart.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../logic/currency.dart';
import '../../logic/dates.dart';
import '../../logic/stats.dart';
import '../../models/models.dart';
import '../../state/app_state.dart';
import '../theme.dart';
import '../widgets/calendar.dart';
import '../widgets/common.dart';
import 'habit_detail.dart';

enum StatsRange { week, month, quarter, all }

class StatsScreen extends StatefulWidget {
  const StatsScreen({super.key});

  @override
  State<StatsScreen> createState() => _StatsScreenState();
}

class _StatsScreenState extends State<StatsScreen> {
  StatsRange _range = StatsRange.month;

  Day _from(AppState app) {
    final t = app.today;
    switch (_range) {
      case StatsRange.week:
        return addDays(t, -6);
      case StatsRange.month:
        return addDays(t, -29);
      case StatsRange.quarter:
        return addDays(t, -89);
      case StatsRange.all:
        final starts = app.data.habits.map((h) => h.startDate);
        return starts.isEmpty ? t : starts.reduce((a, b) => a.isBefore(b) ? a : b);
    }
  }

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    final today = app.today;
    final habits = app.activeHabits;
    final allHabits = app.data.habits;
    final from = _from(app);

    if (allHabits.isEmpty) {
      return const SafeArea(
        child: Center(
          child: EmptyState(
            emoji: '📊',
            title: 'No stats yet',
            message: 'Create a habit and check it off for a few days. Your progress will show up here.',
          ),
        ),
      );
    }

    final sick = app.sickDays;
    final rate = overallRate(allHabits, from, today, sick: sick);
    int doneTotal = 0;
    double net = 0;
    for (final h in allHabits) {
      final s = habitStats(h, today, from: from, sick: sick);
      doneTotal += s.doneCount;
      net += s.net;
    }
    final bestStreak = habits.isEmpty
        ? 0
        : habits.map((h) => habitStats(h, today, sick: sick).currentStreak).reduce((a, b) => a > b ? a : b);
    final perfectDays = progressRange(
      allHabits,
      from,
      today,
      sick: sick,
    ).where((p) => p.scheduled > 0 && p.done == p.scheduled).length;

    return SafeArea(
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
        children: [
          Padding(
            padding: const EdgeInsets.only(left: 4, bottom: 14),
            child: Text('Statistics', style: context.text.headlineMedium),
          ),
          SegmentedButton<StatsRange>(
            showSelectedIcon: false,
            segments: const [
              ButtonSegment(value: StatsRange.week, label: Text('7D')),
              ButtonSegment(value: StatsRange.month, label: Text('30D')),
              ButtonSegment(value: StatsRange.quarter, label: Text('90D')),
              ButtonSegment(value: StatsRange.all, label: Text('All')),
            ],
            selected: {_range},
            onSelectionChanged: (v) => setState(() => _range = v.first),
          ),
          const SizedBox(height: 16),
          StatGrid(
            children: [
              StatTile(emoji: '🎯', value: '${(rate * 100).round()}%', label: 'Completion rate'),
              StatTile(emoji: '✅', value: '$doneTotal', label: 'Check-ins'),
              StatTile(emoji: '🔥', value: '$bestStreak', label: 'Longest active streak'),
              StatTile(emoji: '⭐', value: '$perfectDays', label: 'Perfect days'),
            ],
          ),
          const SizedBox(height: 12),
          Card(
            child: ListTile(
              leading: const Text('💰', style: TextStyle(fontSize: 22)),
              title: const Text('Net cash from habits'),
              subtitle: Text(
                'Earned minus missed in this period',
                style: context.text.bodySmall?.copyWith(color: context.colors.muted),
              ),
              trailing: Text(
                formatMoney(net, app.currency, signed: true),
                style: context.text.titleMedium?.copyWith(
                  fontWeight: FontWeight.w800,
                  color: net >= 0 ? context.colors.earn : context.colors.miss,
                ),
              ),
            ),
          ),
          if (app.sickDaysBetween(from, today) > 0) ...[
            const SizedBox(height: 12),
            Card(
              child: ListTile(
                leading: const Text('🤒', style: TextStyle(fontSize: 22)),
                title: const Text('Sick days'),
                subtitle: Text(
                  'Excused: no cash lost, streaks kept',
                  style: context.text.bodySmall?.copyWith(color: context.colors.muted),
                ),
                trailing: Text(
                  '${app.sickDaysBetween(from, today)}',
                  style: context.text.titleMedium?.copyWith(fontWeight: FontWeight.w800),
                ),
              ),
            ),
          ],
          const SectionTitle('Daily completion'),
          _CompletionChart(habits: allHabits, from: from, today: today, sick: sick),
          const SectionTitle('Consistency map'),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Heatmap(
                    end: today,
                    weekStart: app.settings.weekStart,
                    color: accent,
                    valueFor: (d) {
                      final p = dayProgress(allHabits, d, sick: sick);
                      if (p.scheduled == 0) return null;
                      if (sameDay(d, today) && p.done == 0) return null;
                      return p.rate;
                    },
                  ),
                  const SizedBox(height: 12),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      Text('Less ', style: context.text.labelSmall?.copyWith(color: context.colors.muted)),
                      for (final v in [0.0, 0.33, 0.66, 1.0])
                        Container(
                          width: 12,
                          height: 12,
                          margin: const EdgeInsets.symmetric(horizontal: 2),
                          decoration: BoxDecoration(
                            color: v == 0 ? context.colors.surface2 : accent.withValues(alpha: 0.25 + 0.75 * v),
                            borderRadius: BorderRadius.circular(3),
                          ),
                        ),
                      Text(' More', style: context.text.labelSmall?.copyWith(color: context.colors.muted)),
                    ],
                  ),
                ],
              ),
            ),
          ),
          const SectionTitle('Best days of the week'),
          _WeekdayChart(rates: weekdayRates(allHabits, from, today, sick: sick)),
          SectionTitle(
            'Habits',
            trailing: Text('rate · streak', style: context.text.bodySmall?.copyWith(color: context.colors.muted)),
          ),
          Card(
            child: Column(
              children: [
                for (final (i, h) in habits.indexed) ...[
                  if (i > 0) const Divider(indent: 16, endIndent: 16),
                  _HabitRow(habit: h, from: from),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _CompletionChart extends StatelessWidget {
  final List<Habit> habits;
  final Day from;
  final Day today;
  final Set<String> sick;
  const _CompletionChart({required this.habits, required this.from, required this.today, required this.sick});

  @override
  Widget build(BuildContext context) {
    var days = progressRange(habits, from, today, sick: sick);
    // For long ranges, group into weeks so bars stay readable.
    final weekly = days.length > 45;
    final points = <DayProgress>[];
    if (weekly) {
      for (var i = 0; i < days.length; i += 7) {
        final chunk = days.sublist(i, (i + 7).clamp(0, days.length));
        points.add(
          DayProgress(chunk.first.day, chunk.fold(0, (s, p) => s + p.done), chunk.fold(0, (s, p) => s + p.scheduled)),
        );
      }
    } else {
      points.addAll(days);
    }
    final barWidth = points.length <= 7 ? 22.0 : (points.length <= 14 ? 12.0 : 6.0);
    final labelEvery = points.length <= 7 ? 1 : (points.length / 5).ceil();

    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(8, 20, 16, 12),
        child: SizedBox(
          height: 180,
          child: BarChart(
            BarChartData(
              maxY: 100,
              minY: 0,
              gridData: FlGridData(
                show: true,
                drawVerticalLine: false,
                horizontalInterval: 50,
                getDrawingHorizontalLine: (_) => FlLine(color: context.colors.outline, strokeWidth: 1),
              ),
              borderData: FlBorderData(show: false),
              barTouchData: BarTouchData(
                touchTooltipData: BarTouchTooltipData(
                  getTooltipColor: (_) => context.colors.surface2,
                  getTooltipItem: (g, _, _, _) {
                    final p = points[g.x];
                    final label = weekly
                        ? 'Week of ${DateFormat('d MMM').format(p.day)}'
                        : DateFormat('EEE d MMM').format(p.day);
                    return BarTooltipItem(
                      '$label\n${p.done}/${p.scheduled} · ${(p.rate * 100).round()}%',
                      TextStyle(color: context.scheme.onSurface, fontSize: 12, fontWeight: FontWeight.w600),
                    );
                  },
                ),
              ),
              titlesData: FlTitlesData(
                topTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                rightTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                leftTitles: AxisTitles(
                  sideTitles: SideTitles(
                    showTitles: true,
                    reservedSize: 36,
                    interval: 50,
                    getTitlesWidget: (v, _) =>
                        Text('${v.toInt()}%', style: TextStyle(fontSize: 10, color: context.colors.muted)),
                  ),
                ),
                bottomTitles: AxisTitles(
                  sideTitles: SideTitles(
                    showTitles: true,
                    reservedSize: 24,
                    getTitlesWidget: (v, _) {
                      final i = v.toInt();
                      if (i % labelEvery != 0 && i != points.length - 1) return const SizedBox();
                      if (i != points.length - 1 && points.length - 1 - i < labelEvery / 2) return const SizedBox();
                      final d = points[i].day;
                      return Padding(
                        padding: const EdgeInsets.only(top: 6),
                        child: Text(
                          points.length <= 7 ? weekdayShort[d.weekday - 1] : DateFormat('d/M').format(d),
                          style: TextStyle(fontSize: 10, color: context.colors.muted),
                        ),
                      );
                    },
                  ),
                ),
              ),
              barGroups: [
                for (var i = 0; i < points.length; i++)
                  BarChartGroupData(
                    x: i,
                    barRods: [
                      BarChartRodData(
                        toY: points[i].rate * 100,
                        width: barWidth,
                        color: accent,
                        borderRadius: const BorderRadius.vertical(top: Radius.circular(4)),
                      ),
                    ],
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _WeekdayChart extends StatelessWidget {
  final List<double> rates;
  const _WeekdayChart({required this.rates});

  @override
  Widget build(BuildContext context) {
    final best = rates.reduce((a, b) => a > b ? a : b);
    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 18, 16, 14),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            for (var i = 0; i < 7; i++)
              Expanded(
                child: Column(
                  children: [
                    Text(
                      '${(rates[i] * 100).round()}%',
                      style: context.text.labelSmall?.copyWith(
                        color: context.colors.muted,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Container(
                      height: 90,
                      alignment: Alignment.bottomCenter,
                      child: FractionallySizedBox(
                        heightFactor: rates[i].clamp(0.03, 1.0),
                        child: Container(
                          width: 18,
                          decoration: BoxDecoration(
                            color: rates[i] == best && best > 0 ? accent : accent.withValues(alpha: 0.45),
                            borderRadius: const BorderRadius.vertical(top: Radius.circular(4)),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(weekdayAbbr[i], style: context.text.labelSmall?.copyWith(fontWeight: FontWeight.w600)),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _HabitRow extends StatelessWidget {
  final Habit habit;
  final Day from;
  const _HabitRow({required this.habit, required this.from});

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    final s = habitStats(habit, app.today, from: from, sick: app.sickDays);
    final streak = habitStats(habit, app.today, sick: app.sickDays).currentStreak;
    final color = Color(habit.color);
    return InkWell(
      onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => HabitDetailScreen(habitId: habit.id))),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
        child: Row(
          children: [
            EmojiAvatar(emoji: habit.emoji, color: color, size: 40),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          habit.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: context.text.bodyLarge?.copyWith(fontWeight: FontWeight.w600),
                        ),
                      ),
                      Text(
                        '${(s.rate * 100).round()}%  ·  🔥$streak',
                        style: context.text.bodySmall?.copyWith(fontWeight: FontWeight.w700),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(4),
                    child: LinearProgressIndicator(
                      value: s.rate,
                      minHeight: 6,
                      color: color,
                      backgroundColor: context.colors.surface2,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
