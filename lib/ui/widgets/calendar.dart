import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../logic/dates.dart';
import '../../logic/ledger.dart';
import '../../models/models.dart';
import '../theme.dart';

/// GitHub-style grid: one column per week, one row per weekday.
/// [valueFor] returns 0..1 intensity, or null for "nothing scheduled".
class Heatmap extends StatelessWidget {
  final Day end;
  final int weeks;
  final int weekStart;
  final Color color;
  final double? Function(Day d) valueFor;
  const Heatmap({
    super.key,
    required this.end,
    required this.valueFor,
    required this.color,
    this.weeks = 17,
    this.weekStart = 1,
  });

  @override
  Widget build(BuildContext context) {
    final first = addDays(startOfWeek(end, weekStart), -7 * (weeks - 1));
    return LayoutBuilder(
      builder: (context, c) {
        const labelW = 18.0;
        final cell = ((c.maxWidth - labelW) / weeks).clamp(8.0, 22.0);
        final gap = cell * 0.18;
        return Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              width: labelW,
              child: Column(
                children: [
                  for (var r = 0; r < 7; r++)
                    SizedBox(
                      height: cell,
                      child: r.isEven
                          ? Text(
                              weekdayShort[(weekStart - 1 + r) % 7],
                              style: TextStyle(fontSize: cell * 0.5, color: context.colors.muted),
                            )
                          : null,
                    ),
                ],
              ),
            ),
            for (var w = 0; w < weeks; w++)
              Column(
                children: [
                  for (var r = 0; r < 7; r++)
                    Builder(
                      builder: (context) {
                        final d = addDays(first, w * 7 + r);
                        final future = d.isAfter(end);
                        final v = future ? null : valueFor(d);
                        final Color fill;
                        if (future) {
                          fill = Colors.transparent;
                        } else if (v == null) {
                          fill = context.colors.surface2.withValues(alpha: 0.5);
                        } else if (v == 0) {
                          fill = context.colors.surface2;
                        } else {
                          fill = color.withValues(alpha: 0.25 + 0.75 * v);
                        }
                        return Container(
                          width: cell - gap,
                          height: cell - gap,
                          margin: EdgeInsets.only(right: gap, bottom: gap),
                          decoration: BoxDecoration(color: fill, borderRadius: BorderRadius.circular(cell * 0.25)),
                        );
                      },
                    ),
                ],
              ),
          ],
        );
      },
    );
  }
}

/// Month view for a single habit. Tapping a past scheduled day toggles it.
class HabitMonthCalendar extends StatefulWidget {
  final Habit habit;
  final Day today;
  final int weekStart;
  final ValueChanged<Day> onTapDay;
  final Set<String> sick;
  const HabitMonthCalendar({
    this.sick = const {},
    super.key,
    required this.habit,
    required this.today,
    required this.weekStart,
    required this.onTapDay,
  });

  @override
  State<HabitMonthCalendar> createState() => _HabitMonthCalendarState();
}

class _HabitMonthCalendarState extends State<HabitMonthCalendar> {
  late Day month = startOfMonth(widget.today);

  @override
  Widget build(BuildContext context) {
    final h = widget.habit;
    final color = Color(h.color);
    final first = startOfWeek(month, widget.weekStart);
    final last = endOfMonth(month);
    final rows = (daysBetween(first, last) ~/ 7) + 1;
    final canNext = endOfMonth(month).isBefore(widget.today);

    return Column(
      children: [
        Row(
          children: [
            IconButton(
              icon: const Icon(Icons.chevron_left_rounded),
              onPressed: () => setState(() => month = DateTime.utc(month.year, month.month - 1, 1)),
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
              onPressed: canNext ? () => setState(() => month = DateTime.utc(month.year, month.month + 1, 1)) : null,
            ),
          ],
        ),
        const SizedBox(height: 4),
        Row(
          children: [
            for (var i = 0; i < 7; i++)
              Expanded(
                child: Center(
                  child: Text(
                    weekdayShort[(widget.weekStart - 1 + i) % 7],
                    style: context.text.labelSmall?.copyWith(color: context.colors.muted),
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: 6),
        for (var r = 0; r < rows; r++)
          Row(
            children: [
              for (var c = 0; c < 7; c++)
                Expanded(
                  child: Builder(
                    builder: (context) {
                      final d = addDays(first, r * 7 + c);
                      if (d.month != month.month) return const SizedBox(height: 44);
                      final s = statusOn(h, d, widget.today, sick: widget.sick);
                      final isSick = widget.sick.contains(dayKey(d));
                      final isToday = sameDay(d, widget.today);
                      Color? bg;
                      Color fg = context.scheme.onSurface;
                      Border? border;
                      switch (s) {
                        case DayStatus.done:
                          bg = color;
                          fg = Colors.white;
                        case DayStatus.missed:
                          bg = context.colors.miss.withValues(alpha: 0.14);
                          fg = context.colors.miss;
                        case DayStatus.pending:
                          border = Border.all(color: color, width: 2);
                        case DayStatus.future:
                          fg = context.colors.muted;
                        case DayStatus.notScheduled:
                          fg = context.colors.muted.withValues(alpha: 0.5);
                        case DayStatus.excused:
                          bg = context.colors.surface2;
                          fg = context.colors.muted;
                      }
                      if (isToday && border == null && s != DayStatus.done) {
                        border = Border.all(color: context.colors.muted, width: 1.5);
                      }
                      final tappable =
                          s == DayStatus.done ||
                          s == DayStatus.missed ||
                          s == DayStatus.pending ||
                          (s == DayStatus.excused && !d.isAfter(widget.today));
                      return GestureDetector(
                        onTap: tappable ? () => widget.onTapDay(d) : null,
                        child: Container(
                          key: Key('cal-${dayKey(d)}'),
                          height: 40,
                          margin: const EdgeInsets.all(2),
                          alignment: Alignment.center,
                          decoration: BoxDecoration(color: bg, border: border, shape: BoxShape.circle),
                          child: Stack(
                            clipBehavior: Clip.none,
                            alignment: Alignment.center,
                            children: [
                              Text(
                                '${d.day}',
                                style: TextStyle(color: fg, fontWeight: FontWeight.w600, fontSize: 13),
                              ),
                              if (isSick)
                                const Positioned(
                                  right: -12,
                                  top: -10,
                                  child: Text('🤒', style: TextStyle(fontSize: 11)),
                                ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
                ),
            ],
          ),
      ],
    );
  }
}
