import '../models/models.dart';
import 'dates.dart';
import 'ledger.dart';

class HabitStats {
  final int currentStreak;
  final int bestStreak;
  final int doneCount;
  final int scheduledCount; // scheduled days up to today (today counted only if done)
  final double earned;
  final double lost;

  const HabitStats({
    required this.currentStreak,
    required this.bestStreak,
    required this.doneCount,
    required this.scheduledCount,
    required this.earned,
    required this.lost,
  });

  double get rate => scheduledCount == 0 ? 0 : doneCount / scheduledCount;
  double get net => earned - lost;
}

/// Streaks count consecutive *scheduled* days that were done. Days the habit
/// is not scheduled neither break nor extend a streak. A pending today does
/// not break the current streak.
HabitStats habitStats(Habit h, Day today, {Day? from, Set<String> sick = const {}}) {
  final start = from != null && from.isAfter(h.startDate) ? from : h.startDate;
  final last = h.archivedFrom == null ? today : addDays(h.archivedFrom!, -1);
  final end = last.isAfter(today) ? today : last;

  int run = 0, best = 0, done = 0, scheduled = 0;
  double earned = 0, lost = 0;
  for (final d in dayRange(start, end)) {
    if (!h.isScheduled(d)) continue;
    final amount = h.ruleOn(d).amount;
    if (h.isDone(d)) {
      run++;
      done++;
      scheduled++;
      earned += amount;
      if (run > best) best = run;
    } else if (sameDay(d, today) || sick.contains(dayKey(d))) {
      // pending today or a sick day: leave the run untouched
    } else {
      run = 0;
      scheduled++;
      if (h.ruleOn(d).deductOnMiss) lost += amount;
    }
  }
  return HabitStats(
    currentStreak: run,
    bestStreak: best,
    doneCount: done,
    scheduledCount: scheduled,
    earned: earned,
    lost: lost,
  );
}

class DayProgress {
  final Day day;
  final int done;
  final int scheduled;
  const DayProgress(this.day, this.done, this.scheduled);
  double get rate => scheduled == 0 ? 0 : done / scheduled;
}

DayProgress dayProgress(List<Habit> habits, Day d, {Set<String> sick = const {}}) {
  final isSick = sick.contains(dayKey(d));
  int done = 0, scheduled = 0;
  for (final h in habits) {
    if (!h.isScheduled(d)) continue;
    if (h.isDone(d)) {
      done++;
      scheduled++;
    } else if (!isSick) {
      scheduled++;
    }
  }
  return DayProgress(d, done, scheduled);
}

List<DayProgress> progressRange(List<Habit> habits, Day from, Day to, {Set<String> sick = const {}}) => [
  for (final d in dayRange(from, to)) dayProgress(habits, d, sick: sick),
];

/// Completion rate over a range, ignoring today if it is still pending.
double overallRate(List<Habit> habits, Day from, Day today, {Set<String> sick = const {}}) {
  int done = 0, scheduled = 0;
  for (final h in habits) {
    for (final d in dayRange(from, today)) {
      final s = statusOn(h, d, today, sick: sick);
      if (s == DayStatus.done) {
        done++;
        scheduled++;
      } else if (s == DayStatus.missed) {
        scheduled++;
      }
    }
  }
  return scheduled == 0 ? 0 : done / scheduled;
}

/// Completion rate per weekday (index 0 = Monday) over [from]..[today].
List<double> weekdayRates(List<Habit> habits, Day from, Day today, {Set<String> sick = const {}}) {
  final done = List<int>.filled(7, 0);
  final sched = List<int>.filled(7, 0);
  for (final h in habits) {
    for (final d in dayRange(from, today)) {
      final s = statusOn(h, d, today, sick: sick);
      if (s == DayStatus.done) {
        done[d.weekday - 1]++;
        sched[d.weekday - 1]++;
      } else if (s == DayStatus.missed) {
        sched[d.weekday - 1]++;
      }
    }
  }
  return [for (var i = 0; i < 7; i++) sched[i] == 0 ? 0 : done[i] / sched[i]];
}
