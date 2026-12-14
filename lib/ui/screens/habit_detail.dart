import 'package:fl_chart/fl_chart.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../logic/currency.dart';
import '../../logic/dates.dart';
import '../../logic/ledger.dart';
import '../../logic/stats.dart';
import '../../models/models.dart';
import '../../state/app_state.dart';
import '../theme.dart';
import '../widgets/calendar.dart';
import '../widgets/common.dart';
import 'habit_editor.dart';

String scheduleLabel(HabitRule r) {
  if (r.weekdays.length == 7) return 'Every day';
  final d = r.weekdays.toList()..sort();
  if (setEqualsInt(d, [1, 2, 3, 4, 5])) return 'Weekdays';
  if (setEqualsInt(d, [6, 7])) return 'Weekends';
  return d.map((x) => weekdayAbbr[x - 1]).join(', ');
}

bool setEqualsInt(List<int> a, List<int> b) =>
    a.length == b.length && List.generate(a.length, (i) => a[i] == b[i]).every((x) => x);

class HabitDetailScreen extends StatelessWidget {
  final String habitId;
  const HabitDetailScreen({super.key, required this.habitId});

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    final h = app.habitById(habitId);
    if (h == null) return const Scaffold();
    final today = app.today;
    final color = Color(h.color);
    final s = habitStats(h, today, sick: app.sickDays);
    final rule = h.currentRule;

    // Completions per week for the last 12 weeks.
    final weekStart = app.settings.weekStart;
    final thisWeek = startOfWeek(today, weekStart);
    final weeks = <(Day, int, int)>[];
    for (var i = 11; i >= 0; i--) {
      final ws = addDays(thisWeek, -7 * i);
      int done = 0, sched = 0;
      for (final d in dayRange(ws, addDays(ws, 6))) {
        if (d.isAfter(today) || !h.isScheduled(d)) continue;
        if (h.isDone(d)) {
          done++;
          sched++;
        } else if (!app.isSick(d)) {
          sched++;
        }
      }
      weeks.add((ws, done, sched));
    }
    final maxY = weeks.fold<int>(1, (m, w) => w.$3 > m ? w.$3 : m).toDouble();

    return Scaffold(
      appBar: AppBar(
        title: const Text('Habit'),
        actions: [
          if (!h.archived)
            IconButton(
              key: const Key('editHabit'),
              icon: const Icon(Icons.edit_outlined),
              onPressed: () => openHabitEditor(context, habit: h),
            ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
        children: [
          Row(
            children: [
              EmojiAvatar(emoji: h.emoji, color: color, size: 64),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(h.name, style: context.text.headlineSmall),
                    const SizedBox(height: 4),
                    Text(
                      '${scheduleLabel(rule)} · ${formatMoney(rule.amount, app.currency)} per day'
                      '${rule.deductOnMiss ? '' : ' · no deduction if missed'}'
                      '${h.startDate.isAfter(today) ? '\nStarts ${DateFormat('EEE, d MMM').format(h.startDate)}' : ''}',
                      style: context.text.bodyMedium?.copyWith(color: context.colors.muted),
                    ),
                  ],
                ),
              ),
            ],
          ),
          if (h.note.isNotEmpty) ...[
            const SizedBox(height: 14),
            Text('“${h.note}”', style: context.text.bodyMedium?.copyWith(fontStyle: FontStyle.italic)),
          ],
          if (h.archived) ...[
            const SizedBox(height: 14),
            Card(
              child: ListTile(
                leading: const Icon(Icons.archive_outlined),
                title: const Text('Archived'),
                trailing: TextButton(onPressed: () => app.restoreHabit(h), child: const Text('Restore')),
              ),
            ),
          ],
          const SizedBox(height: 20),
          StatGrid(
            children: [
              StatTile(emoji: '🔥', value: '${s.currentStreak}', label: 'Current streak'),
              StatTile(emoji: '🏆', value: '${s.bestStreak}', label: 'Best streak'),
              StatTile(emoji: '🎯', value: '${(s.rate * 100).round()}%', label: 'Completion rate'),
              StatTile(emoji: '✅', value: '${s.doneCount}', label: 'Times done'),
              StatTile(
                emoji: '💰',
                value: formatMoney(s.earned, app.currency, signed: true),
                label: 'Earned',
                valueColor: context.colors.earn,
              ),
              StatTile(
                emoji: '💸',
                value: formatMoney(-s.lost, app.currency),
                label: 'Lost to misses',
                valueColor: s.lost > 0 ? context.colors.miss : null,
              ),
            ],
          ),
          const SectionTitle('Calendar'),
          Card(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(8, 8, 8, 12),
              child: Column(
                children: [
                  HabitMonthCalendar(
                    habit: h,
                    today: today,
                    weekStart: weekStart,
                    sick: app.sickDays,
                    onTapDay: (d) => app.toggleDone(h, d),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Tap a day to mark it done or not done',
                    style: context.text.bodySmall?.copyWith(color: context.colors.muted),
                  ),
                ],
              ),
            ),
          ),
          const SectionTitle('Last 12 weeks'),
          Card(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 20, 16, 12),
              child: SizedBox(
                height: 160,
                child: BarChart(
                  BarChartData(
                    maxY: maxY,
                    alignment: BarChartAlignment.spaceAround,
                    gridData: const FlGridData(show: false),
                    borderData: FlBorderData(show: false),
                    barTouchData: BarTouchData(
                      touchTooltipData: BarTouchTooltipData(
                        getTooltipColor: (_) => context.colors.surface2,
                        getTooltipItem: (g, _, rod, _) => BarTooltipItem(
                          '${weeks[g.x].$2}/${weeks[g.x].$3}\n${DateFormat('d MMM').format(weeks[g.x].$1)}',
                          TextStyle(color: context.scheme.onSurface, fontWeight: FontWeight.w600, fontSize: 12),
                        ),
                      ),
                    ),
                    titlesData: FlTitlesData(
                      leftTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                      rightTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                      topTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                      bottomTitles: AxisTitles(
                        sideTitles: SideTitles(
                          showTitles: true,
                          reservedSize: 22,
                          getTitlesWidget: (v, meta) {
                            final i = v.toInt();
                            if (i % 3 != 2 && i != 11) return const SizedBox();
                            return Padding(
                              padding: const EdgeInsets.only(top: 6),
                              child: Text(
                                DateFormat('d/M').format(weeks[i].$1),
                                style: TextStyle(fontSize: 10, color: context.colors.muted),
                              ),
                            );
                          },
                        ),
                      ),
                    ),
                    barGroups: [
                      for (var i = 0; i < weeks.length; i++)
                        BarChartGroupData(
                          x: i,
                          barRods: [
                            BarChartRodData(
                              toY: weeks[i].$2.toDouble(),
                              width: 14,
                              color: color,
                              borderRadius: BorderRadius.circular(5),
                              backDrawRodData: BackgroundBarChartRodData(
                                show: true,
                                toY: weeks[i].$3.toDouble(),
                                color: context.colors.surface2,
                              ),
                            ),
                          ],
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          const SectionTitle('Consistency'),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Heatmap(
                end: today,
                weekStart: weekStart,
                color: color,
                valueFor: (d) {
                  final st = statusOn(h, d, today, sick: app.sickDays);
                  if (st == DayStatus.notScheduled || st == DayStatus.excused) return null;
                  return st == DayStatus.done ? 1 : 0;
                },
              ),
            ),
          ),
          const SizedBox(height: 16),
          Text(
            'Started ${DateFormat('d MMM yyyy').format(h.startDate)}',
            textAlign: TextAlign.center,
            style: context.text.bodySmall?.copyWith(color: context.colors.muted),
          ),
        ],
      ),
    );
  }
}
