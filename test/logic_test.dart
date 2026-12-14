import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:habit_wallet/data/storage.dart';
import 'package:habit_wallet/logic/currency.dart';
import 'package:habit_wallet/logic/dates.dart';
import 'package:habit_wallet/logic/ledger.dart';
import 'package:habit_wallet/logic/stats.dart';
import 'package:habit_wallet/models/models.dart';
import 'package:habit_wallet/services/drive_backup.dart';
import 'package:habit_wallet/services/reminders.dart';
import 'package:habit_wallet/state/app_state.dart';

const every = {1, 2, 3, 4, 5, 6, 7};

/// A controllable clock.
class FakeClock {
  DateTime now;
  FakeClock(this.now);
  DateTime call() => now;
  void advanceDays(int n) => now = now.add(Duration(days: n));
}

class FakeCloud implements CloudBackup {
  String? stored;
  int uploads = 0;
  bool fail = false;
  @override
  Future<String?> connect() async => 'me@example.com';
  @override
  Future<void> disconnect() async {}
  @override
  Future<String?> download() async => stored;
  @override
  Future<void> upload(String json) async {
    if (fail) throw CloudBackupException('offline');
    uploads++;
    stored = json;
  }
}

// Sunday 13 Dec 2026, 10:00
final base = DateTime(2026, 12, 13, 10);

Future<(AppState, FakeClock, MemoryStorage)> makeState({FakeCloud? cloud}) async {
  final clock = FakeClock(base);
  final storage = MemoryStorage();
  final s = AppState(
    storage: storage,
    cloud: cloud,
    clock: clock.call,
    reminders: NoopReminders(),
    backupDelay: const Duration(milliseconds: 10),
  );
  await s.load();
  return (s, clock, storage);
}

void main() {
  group('dates', () {
    test('day helpers are DST-proof and round-trip', () {
      final d = DateTime.utc(2026, 3, 28);
      expect(dayKey(addDays(d, 2)), '2026-03-30');
      expect(parseDay('2026-12-13'), DateTime.utc(2026, 12, 13));
      expect(startOfWeek(DateTime.utc(2026, 12, 13), 1), DateTime.utc(2026, 12, 7)); // Sunday -> Monday
      expect(startOfWeek(DateTime.utc(2026, 12, 13), 7), DateTime.utc(2026, 12, 13)); // Sunday start
      expect(endOfMonth(DateTime.utc(2026, 2, 10)), DateTime.utc(2026, 2, 28));
    });
  });

  group('currency', () {
    test('formats with symbols, Indian grouping and signs', () {
      expect(formatMoney(1250, 'INR'), '₹1,250');
      expect(formatMoney(125000, 'INR'), '₹1,25,000');
      expect(formatMoney(12.5, 'USD'), '\$12.50');
      expect(formatMoney(-40, 'EUR'), '−€40');
      expect(formatMoney(50, 'INR', signed: true), '+₹50');
      expect(formatMoney(10, 'COIN'), '🪙 10');
    });
  });

  group('wallet ledger', () {
    test('credits done days, deducts missed days, today stays pending', () async {
      final (app, clock, _) = await makeState();
      final today = app.today;
      final h = await app.addHabit(
          name: 'Run', emoji: '🏃', color: 1, weekdays: every, amount: 50, startDate: addDays(today, -3));
      // 3 past days: done, missed, done. Today not done yet.
      await app.toggleDone(h, addDays(today, -3));
      await app.toggleDone(h, addDays(today, -1));
      var w = app.wallet;
      expect(w.earned, 100);
      expect(w.missed, 50);
      expect(w.balance, 50);
      expect(w.pendingToday, 50);

      // Doing it today credits immediately.
      await app.toggleDone(h, today);
      expect(app.wallet.balance, 100);
      expect(app.wallet.pendingToday, 0);

      // Untick today: back to pending, not a deduction.
      await app.toggleDone(h, today);
      expect(app.wallet.balance, 50);

      // Next day arrives without doing it: yesterday becomes a deduction.
      clock.advanceDays(1);
      app.refresh();
      expect(app.wallet.balance, 0);
    });

    test('non-scheduled weekdays never cost anything', () async {
      final (app, _, _) = await makeState();
      // Mon/Wed/Fri only. Start Monday 7 Dec; today is Sunday 13 Dec.
      final h = await app.addHabit(
          name: 'Gym', emoji: '🏋️', color: 1, weekdays: {1, 3, 5}, amount: 100, startDate: DateTime.utc(2026, 12, 7));
      expect(app.wallet.balance, -300); // missed Mon, Wed, Fri
      await app.toggleDone(h, DateTime.utc(2026, 12, 9)); // Wed
      expect(app.wallet.balance, -100);
      // Tuesday is not scheduled: cannot be toggled.
      expect(await app.toggleDone(h, DateTime.utc(2026, 12, 8)), isFalse);
      expect(app.wallet.pendingToday, 0); // Sunday not scheduled
    });

    test('future days cannot be marked', () async {
      final (app, _, _) = await makeState();
      final h = await app.addHabit(name: 'X', emoji: '✅', color: 1, weekdays: every, amount: 10);
      expect(await app.toggleDone(h, addDays(app.today, 1)), isFalse);
    });

    test('spends deduct and can be edited and deleted', () async {
      final (app, _, _) = await makeState();
      final s = await app.addSpend(amount: 120, categoryId: 'food', note: 'Pizza');
      expect(app.wallet.balance, -120);
      expect(app.wallet.spent, 120);
      await app.updateSpend(s, amount: 80, categoryId: 'treats', note: 'Coffee', date: app.today);
      expect(app.wallet.balance, -80);
      expect(spendByCategory(app.data), {'treats': 80});
      await app.deleteSpend(s);
      expect(app.wallet.balance, 0);
    });

    test('starting balance is included', () async {
      final (app, _, _) = await makeState();
      await app.setStartingBalance(500);
      await app.addSpend(amount: 100, categoryId: 'food');
      expect(app.wallet.balance, 400);
    });

    test('changing amount applies from today, keeping past values', () async {
      final (app, _, _) = await makeState();
      final today = app.today;
      final h = await app.addHabit(
          name: 'Read', emoji: '📚', color: 1, weekdays: every, amount: 10, startDate: addDays(today, -2));
      await app.toggleDone(h, addDays(today, -2));
      await app.toggleDone(h, addDays(today, -1));
      expect(app.wallet.balance, 20);
      await app.updateHabit(h,
          name: 'Read', emoji: '📚', color: 1, weekdays: every, amount: 30, startDate: h.startDate);
      expect(app.wallet.balance, 20); // past unchanged
      await app.toggleDone(h, today);
      expect(app.wallet.balance, 50); // today at the new amount
      expect(h.rules.length, 2);
    });

    test('changing amount with "apply to past" recalculates history', () async {
      final (app, _, _) = await makeState();
      final today = app.today;
      final h = await app.addHabit(
          name: 'Read', emoji: '📚', color: 1, weekdays: every, amount: 10, startDate: addDays(today, -2));
      await app.toggleDone(h, addDays(today, -2));
      await app.toggleDone(h, addDays(today, -1));
      await app.updateHabit(h,
          name: 'Read',
          emoji: '📚',
          color: 1,
          weekdays: every,
          amount: 30,
          startDate: h.startDate,
          applyToPast: true);
      expect(app.wallet.balance, 60);
      expect(h.rules.length, 1);
    });

    test('changing schedule from today does not rewrite past misses', () async {
      final (app, _, _) = await makeState();
      final h = await app.addHabit(
          name: 'Walk', emoji: '🚶', color: 1, weekdays: every, amount: 10, startDate: DateTime.utc(2026, 12, 7));
      expect(app.wallet.balance, -60); // Mon..Sat missed
      await app.updateHabit(h,
          name: 'Walk', emoji: '🚶', color: 1, weekdays: {1}, amount: 10, startDate: h.startDate);
      expect(app.wallet.balance, -60);
      expect(h.isScheduled(app.today), isFalse); // Sunday no longer scheduled
      expect(h.isScheduled(DateTime.utc(2026, 12, 12)), isTrue); // Saturday in the past still was
    });

    test('archived habit stops costing; restoring skips the archived gap', () async {
      final (app, clock, _) = await makeState();
      final h = await app.addHabit(name: 'Yoga', emoji: '🧘', color: 1, weekdays: every, amount: 10);
      await app.archiveHabit(h);
      expect(app.wallet.pendingToday, 0);
      clock.advanceDays(5);
      app.refresh();
      expect(app.wallet.balance, 0);
      await app.restoreHabit(h);
      expect(app.wallet.balance, 0); // the 5 archived days are not misses
      expect(app.wallet.pendingToday, 10);
      clock.advanceDays(1);
      app.refresh();
      expect(app.wallet.balance, -10);
    });

    test('archiving after completing today keeps today\'s credit', () async {
      final (app, _, _) = await makeState();
      final h = await app.addHabit(name: 'Yoga', emoji: '🧘', color: 1, weekdays: every, amount: 10);
      await app.toggleDone(h, app.today);
      await app.archiveHabit(h);
      expect(app.wallet.balance, 10);
    });

    test('deleting a habit removes its credits and debits', () async {
      final (app, _, _) = await makeState();
      final h = await app.addHabit(
          name: 'Run', emoji: '🏃', color: 1, weekdays: every, amount: 50, startDate: addDays(app.today, -5));
      expect(app.wallet.balance, -250);
      await app.deleteHabit(h);
      expect(app.wallet.balance, 0);
    });

    test('moving start date earlier back-fills scheduled days', () async {
      final (app, _, _) = await makeState();
      final h = await app.addHabit(name: 'Run', emoji: '🏃', color: 1, weekdays: every, amount: 5);
      expect(app.wallet.balance, 0);
      await app.updateHabit(h,
          name: 'Run', emoji: '🏃', color: 1, weekdays: every, amount: 5, startDate: addDays(app.today, -4));
      expect(app.wallet.balance, -20);
      expect(h.rules.single.from, addDays(app.today, -4));
    });

    test('balance series ends at current balance', () async {
      final (app, _, _) = await makeState();
      await app.addHabit(
          name: 'Run', emoji: '🏃', color: 1, weekdays: every, amount: 10, startDate: addDays(app.today, -40));
      final series = balanceSeries(app.data, app.ledger, addDays(app.today, -29), app.today);
      expect(series.length, 30);
      expect(series.last.$2, app.wallet.balance);
      expect(series.first.$2, -120); // 11 missed days before the range + the first day itself
    });
  });

  group('deduct on miss option', () {
    test('habit without deduction: misses cost nothing, doing still earns', () async {
      final (app, _, _) = await makeState();
      final h = await app.addHabit(
          name: 'Read', emoji: '📚', color: 1, weekdays: every, amount: 20, deductOnMiss: false,
          startDate: addDays(app.today, -4));
      expect(app.wallet.balance, 0);
      expect(app.wallet.missed, 0);
      await app.toggleDone(h, addDays(app.today, -2));
      expect(app.wallet.balance, 20);
      final s = habitStats(h, app.today);
      expect(s.lost, 0);
      expect(s.scheduledCount, 4); // misses still count for completion rate
      expect(s.doneCount, 1);
    });

    test('turning deduction off applies from today unless "apply to past"', () async {
      final (app, clock, _) = await makeState();
      final h = await app.addHabit(
          name: 'Run', emoji: '🏃', color: 1, weekdays: every, amount: 10, startDate: addDays(app.today, -3));
      expect(app.wallet.balance, -30);
      await app.updateHabit(h,
          name: 'Run', emoji: '🏃', color: 1, weekdays: every, amount: 10, deductOnMiss: false,
          startDate: h.startDate);
      expect(app.wallet.balance, -30); // past misses keep their deduction
      clock.advanceDays(2);
      app.refresh();
      expect(app.wallet.balance, -30); // new misses are free
      await app.updateHabit(h,
          name: 'Run', emoji: '🏃', color: 1, weekdays: every, amount: 10, deductOnMiss: false,
          startDate: h.startDate, applyToPast: true);
      expect(app.wallet.balance, 0);
    });

    test('old saved data without the field defaults to deducting', () {
      final r = HabitRule.fromJson({'from': '2026-12-01', 'weekdays': [1, 2], 'amount': 5});
      expect(r.deductOnMiss, isTrue);
      final back = HabitRule.fromJson(
          HabitRule(from: DateTime.utc(2026, 12, 1), weekdays: const {1}, amount: 5, deductOnMiss: false).toJson());
      expect(back.deductOnMiss, isFalse);
    });

    test('archive/restore keeps the deduction setting', () async {
      final (app, _, _) = await makeState();
      final h = await app.addHabit(name: 'X', emoji: '✅', color: 1, weekdays: every, amount: 5, deductOnMiss: false);
      await app.archiveHabit(h);
      await app.restoreHabit(h);
      expect(h.currentRule.deductOnMiss, isFalse);
    });
  });

  group('sick days', () {
    test('missed habits on a sick day cost nothing and keep the streak', () async {
      final (app, _, _) = await makeState();
      final t = app.today;
      final h = await app.addHabit(
          name: 'Run', emoji: '🏃', color: 1, weekdays: every, amount: 50, startDate: addDays(t, -3));
      await app.toggleDone(h, addDays(t, -3));
      await app.toggleDone(h, addDays(t, -1));
      expect(app.wallet.balance, 50); // -2 days ago missed
      expect(habitStats(h, t).currentStreak, 1);

      await app.toggleSickDay(addDays(t, -2));
      expect(app.isSick(addDays(t, -2)), isTrue);
      expect(app.wallet.balance, 100);
      expect(app.wallet.missed, 0);
      final s = habitStats(h, t, sick: app.sickDays);
      expect(s.currentStreak, 2); // sick day doesn't break the run
      expect(s.scheduledCount, 2); // excused day not counted
      expect(s.rate, 1.0);
      expect(statusOn(h, addDays(t, -2), t, sick: app.sickDays), DayStatus.excused);
      expect(overallRate(app.data.habits, addDays(t, -3), t, sick: app.sickDays), 1.0);

      // Undo brings the deduction back.
      await app.toggleSickDay(addDays(t, -2));
      expect(app.wallet.balance, 50);
    });

    test('a habit done on a sick day still earns', () async {
      final (app, _, _) = await makeState();
      final t = app.today;
      final h = await app.addHabit(
          name: 'Run', emoji: '🏃', color: 1, weekdays: every, amount: 50, startDate: addDays(t, -1));
      await app.toggleSickDay(addDays(t, -1));
      await app.toggleDone(h, addDays(t, -1));
      expect(app.wallet.balance, 50);
      expect(statusOn(h, addDays(t, -1), t, sick: app.sickDays), DayStatus.done);
    });

    test('sick today and future days: no deduction when the day passes', () async {
      final (app, clock, _) = await makeState();
      await app.addHabit(name: 'Run', emoji: '🏃', color: 1, weekdays: every, amount: 50);
      await app.toggleSickDay(app.today);
      await app.toggleSickDay(addDays(app.today, 1));
      clock.advanceDays(2);
      app.refresh();
      expect(app.wallet.balance, 0);
      expect(app.sickDaysBetween(addDays(app.today, -2), app.today), 2);
    });

    test('sick days are saved and restored from backups', () async {
      final (app, _, storage) = await makeState();
      await app.toggleSickDay(app.today);
      final again = AppState(storage: storage, clock: () => base);
      await again.load();
      expect(again.isSick(again.today), isTrue);
      final (other, _, _) = await makeState();
      await other.importJson(app.exportJson());
      expect(other.isSick(other.today), isTrue);
    });
  });

  group('stats', () {
    test('streaks skip unscheduled days and ignore pending today', () async {
      final (app, _, _) = await makeState();
      // Mon/Wed/Fri from Mon 23 Nov 2026.
      final h = await app.addHabit(
          name: 'Gym', emoji: '🏋️', color: 1, weekdays: {1, 3, 5}, amount: 0, startDate: DateTime.utc(2026, 11, 23));
      for (final d in [23, 25, 27]) {
        await app.toggleDone(h, DateTime.utc(2026, 11, d)); // 3 in a row
      }
      // Mon 30 Nov missed, then Wed 2, Fri 4, Mon 7, Wed 9, Fri 11 done.
      for (final d in [2, 4, 7, 9, 11]) {
        await app.toggleDone(h, DateTime.utc(2026, 12, d));
      }
      final s = habitStats(h, app.today);
      expect(s.currentStreak, 5);
      expect(s.bestStreak, 5);
      expect(s.doneCount, 8);
      expect(s.scheduledCount, 9);
    });

    test('daily habit pending today keeps streak', () async {
      final (app, _, _) = await makeState();
      final h = await app.addHabit(
          name: 'Water', emoji: '💧', color: 1, weekdays: every, amount: 0, startDate: addDays(app.today, -2));
      await app.toggleDone(h, addDays(app.today, -2));
      await app.toggleDone(h, addDays(app.today, -1));
      expect(habitStats(h, app.today).currentStreak, 2);
      expect(overallRate(app.data.habits, addDays(app.today, -6), app.today), 1.0);
    });

    test('weekday rates', () async {
      final (app, _, _) = await makeState();
      final h = await app.addHabit(
          name: 'W', emoji: '💧', color: 1, weekdays: every, amount: 0, startDate: DateTime.utc(2026, 12, 7));
      await app.toggleDone(h, DateTime.utc(2026, 12, 7)); // Monday
      final r = weekdayRates(app.data.habits, DateTime.utc(2026, 12, 7), app.today);
      expect(r[0], 1.0);
      expect(r[1], 0.0);
      expect(r[6], 0.0); // Sunday pending, not counted
    });
  });

  group('persistence & backup', () {
    test('data survives a reload', () async {
      final (app, _, storage) = await makeState();
      final h = await app.addHabit(name: 'Run', emoji: '🏃', color: 1, weekdays: {1, 3}, amount: 25);
      await app.addSpend(amount: 10, categoryId: 'food', note: 'Snack');
      await app.setCurrency('USD');
      final again = AppState(storage: storage, clock: () => base);
      await again.load();
      expect(again.data.habits.single.name, 'Run');
      expect(again.data.habits.single.currentRule.weekdays, {1, 3});
      expect(again.data.habits.single.id, h.id);
      expect(again.data.spends.single.note, 'Snack');
      expect(again.currency, 'USD');
    });

    test('JSON export/import round-trip and rejects other files', () async {
      final (app, _, _) = await makeState();
      await app.addHabit(name: 'Run', emoji: '🏃', color: 1, weekdays: every, amount: 25);
      final json = app.exportJson();
      final (other, _, _) = await makeState();
      await other.importJson(json);
      expect(other.data.habits.single.emoji, '🏃');
      expect(() => other.importJson(jsonEncode({'foo': 1})), throwsA(isA<FormatException>()));
    });

    test('drive: connect uploads, changes auto-backup, restore works', () async {
      final cloud = FakeCloud();
      final (app, _, _) = await makeState(cloud: cloud);
      await app.addHabit(name: 'Run', emoji: '🏃', color: 1, weekdays: every, amount: 25);
      final hasBackup = await app.connectDrive();
      expect(hasBackup, isFalse);
      expect(app.settings.driveConnected, isTrue);
      expect(app.settings.driveEmail, 'me@example.com');
      expect(cloud.uploads, 1);

      await app.addSpend(amount: 5, categoryId: 'food');
      await Future<void>.delayed(const Duration(milliseconds: 50));
      expect(cloud.uploads, 2);
      expect(AppData.fromJson(jsonDecode(cloud.stored!)).spends.length, 1);

      // A new phone: connecting finds the backup and offers restore.
      final (fresh, _, _) = await makeState(cloud: cloud);
      expect(await fresh.connectDrive(), isTrue);
      expect(await fresh.restoreFromDrive(), isTrue);
      expect(fresh.data.habits.single.name, 'Run');
      expect(fresh.settings.driveConnected, isTrue);
    });

    test('drive: failures are reported, not thrown', () async {
      final cloud = FakeCloud()..fail = true;
      final (app, _, _) = await makeState(cloud: cloud);
      await app.connectDrive();
      expect(app.syncState, SyncState.error);
      expect(app.syncMessage, 'offline');
    });

    test('corrupt main file falls back to nothing without crashing', () async {
      final storage = MemoryStorage('{not json');
      final app = AppState(storage: storage);
      await app.load();
      expect(app.loaded, isTrue);
      expect(app.data.habits, isEmpty);
    });

    test('reminder ids are unique per weekday and in 31-bit range', () {
      final ids = {for (var d = 1; d <= 7; d++) LocalReminders.notificationId('abc-123', d)};
      expect(ids.length, 7);
      expect(ids.every((i) => i > 0 && i < 0x7FFFFFFF), isTrue);
    });
  });
}
