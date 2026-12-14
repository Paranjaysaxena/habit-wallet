import '../models/models.dart';
import 'dates.dart';

enum EntryKind { earned, missed, spend }

/// One line in the wallet history.
class LedgerEntry {
  final Day day;
  final EntryKind kind;
  final double amount; // signed: + credit, - debit
  final Habit? habit;
  final Spend? spend;

  const LedgerEntry({required this.day, required this.kind, required this.amount, this.habit, this.spend});
}

/// Status of a habit on a particular day.
/// [excused] = a sick day where the habit wasn't done: no cash lost, streak
/// kept, and left out of completion rates.
enum DayStatus { notScheduled, done, missed, pending, future, excused }

DayStatus statusOn(Habit h, Day d, Day today, {Set<String> sick = const {}}) {
  if (!h.isScheduled(d)) return DayStatus.notScheduled;
  if (h.isDone(d)) return DayStatus.done;
  if (sick.contains(dayKey(d))) return DayStatus.excused;
  if (d.isAfter(today)) return DayStatus.future;
  return sameDay(d, today) ? DayStatus.pending : DayStatus.missed;
}

/// Computes the full wallet history from the habits and spends.
///
/// Rules:
///  * a scheduled day that is done credits the habit's amount (even today);
///  * a scheduled day before today that was not done debits the amount;
///  * today, if not yet done, is pending (no debit until the day is over);
///  * each spend debits its amount on its date.
List<LedgerEntry> buildLedger(AppData data, Day today) {
  final out = <LedgerEntry>[];
  for (final h in data.habits) {
    final last = h.archivedFrom == null ? today : addDays(h.archivedFrom!, -1);
    final end = last.isAfter(today) ? today : last;
    for (final d in dayRange(h.startDate, end)) {
      final rule = h.ruleOn(d);
      if (!rule.weekdays.contains(d.weekday) || rule.amount == 0) continue;
      if (h.isDone(d)) {
        out.add(LedgerEntry(day: d, kind: EntryKind.earned, amount: rule.amount, habit: h));
      } else if (d.isBefore(today) && rule.deductOnMiss && !data.sickDays.contains(dayKey(d))) {
        out.add(LedgerEntry(day: d, kind: EntryKind.missed, amount: -rule.amount, habit: h));
      }
    }
  }
  for (final s in data.spends) {
    if (s.date.isAfter(today)) continue;
    out.add(LedgerEntry(day: s.date, kind: EntryKind.spend, amount: -s.amount, spend: s));
  }
  out.sort((a, b) {
    final c = b.day.compareTo(a.day);
    if (c != 0) return c;
    if (a.spend != null && b.spend != null) return b.spend!.createdAt.compareTo(a.spend!.createdAt);
    return a.kind.index.compareTo(b.kind.index);
  });
  return out;
}

class WalletSummary {
  final double balance;
  final double earned;
  final double missed; // positive number
  final double spent; // positive number
  final double pendingToday; // amount still earnable today

  const WalletSummary({
    required this.balance,
    required this.earned,
    required this.missed,
    required this.spent,
    required this.pendingToday,
  });
}

WalletSummary summarize(AppData data, List<LedgerEntry> ledger, Day today, {Day? from, Day? to}) {
  double earned = 0, missed = 0, spent = 0;
  for (final e in ledger) {
    if (from != null && e.day.isBefore(from)) continue;
    if (to != null && e.day.isAfter(to)) continue;
    switch (e.kind) {
      case EntryKind.earned:
        earned += e.amount;
      case EntryKind.missed:
        missed += -e.amount;
      case EntryKind.spend:
        spent += -e.amount;
    }
  }
  double pending = 0;
  for (final h in data.habits) {
    if (statusOn(h, today, today) == DayStatus.pending) pending += h.ruleOn(today).amount;
  }
  final total = ledger.fold<double>(0, (s, e) => s + e.amount);
  return WalletSummary(
    balance: data.settings.startingBalance + total,
    earned: earned,
    missed: missed,
    spent: spent,
    pendingToday: pending,
  );
}

/// End-of-day balance for each day in [from]..[to] (inclusive).
List<(Day, double)> balanceSeries(AppData data, List<LedgerEntry> ledger, Day from, Day to) {
  final perDay = <String, double>{};
  double before = data.settings.startingBalance;
  for (final e in ledger) {
    if (e.day.isBefore(from)) {
      before += e.amount;
    } else if (!e.day.isAfter(to)) {
      perDay.update(dayKey(e.day), (v) => v + e.amount, ifAbsent: () => e.amount);
    }
  }
  final out = <(Day, double)>[];
  var running = before;
  for (final d in dayRange(from, to)) {
    running += perDay[dayKey(d)] ?? 0;
    out.add((d, running));
  }
  return out;
}

/// Total spent per category id within an optional date range.
Map<String, double> spendByCategory(AppData data, {Day? from, Day? to}) {
  final out = <String, double>{};
  for (final s in data.spends) {
    if (from != null && s.date.isBefore(from)) continue;
    if (to != null && s.date.isAfter(to)) continue;
    out.update(s.categoryId, (v) => v + s.amount, ifAbsent: () => s.amount);
  }
  return out;
}
