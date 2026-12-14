import 'package:flutter_test/flutter_test.dart';
import 'package:habit_wallet/data/storage.dart';
import 'package:habit_wallet/logic/dates.dart';
import 'package:habit_wallet/main.dart';
import 'package:habit_wallet/config.dart';
import 'package:habit_wallet/services/drive_backup.dart';
import 'package:habit_wallet/services/reminders.dart';
import 'package:habit_wallet/state/app_state.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';

final base = DateTime(2026, 12, 13, 10); // Sunday

Future<AppState> pumpApp(WidgetTester tester, {Future<void> Function(AppState)? seed, CloudBackup? cloud}) async {
  tester.view.physicalSize = const Size(1170, 2532);
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);
  await initializeDateFormatting();
  final app = AppState(storage: MemoryStorage(), cloud: cloud, clock: () => base, reminders: NoopReminders());
  await app.load();
  if (seed != null) await seed(app);
  await tester.pumpWidget(HabitWalletApp(state: app));
  await tester.pumpAndSettle();
  return app;
}

Future<void> tapText(WidgetTester tester, String text) async {
  await tester.tap(find.text(text).last);
  await tester.pumpAndSettle();
}

void main() {
  WidgetController.hitTestWarningShouldBeFatal = true;
  testWidgets('empty state shows and a habit can be created with emoji, days and cash', (tester) async {
    final app = await pumpApp(tester);
    expect(find.text('Start your first habit'), findsOneWidget);

    await tester.tap(find.byKey(const Key('addHabit')));
    await tester.pumpAndSettle();
    expect(find.text('New habit'), findsOneWidget);

    // Saving without a name shows an error.
    await tester.tap(find.byKey(const Key('saveHabit')));
    await tester.pumpAndSettle();
    expect(find.text('Give your habit a name'), findsOneWidget);

    await tester.enterText(find.byKey(const Key('habitName')), 'Meditate');
    // Pick an emoji from the picker.
    await tester.tap(find.byKey(const Key('emojiButton')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('🧘').first);
    await tester.pumpAndSettle();

    // Specific days: Mon, Wed, Fri via preset, then add Sunday.
    await tapText(tester, 'Specific days');
    await tapText(tester, 'Mon · Wed · Fri');
    await tester.tap(find.byKey(const Key('wd-7')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('habitAmount')), '75');
    await tester.tap(find.byKey(const Key('saveHabit')));
    await tester.pumpAndSettle();

    final h = app.data.habits.single;
    expect(h.name, 'Meditate');
    expect(h.emoji, '🧘');
    expect(h.currentRule.weekdays, {1, 3, 5, 7});
    expect(h.currentRule.amount, 75);
    expect(find.text('Meditate'), findsOneWidget);
    expect(find.text('₹75 at stake'), findsOneWidget);
  });

  testWidgets('checking a habit credits the wallet; wallet chip and wallet tab update', (tester) async {
    final app = await pumpApp(tester, seed: (a) async {
      await a.addHabit(name: 'Run', emoji: '🏃', color: 0xFF51CF66, weekdays: {1, 2, 3, 4, 5, 6, 7}, amount: 50);
    });
    final h = app.data.habits.single;
    expect(find.text('0 of 1 done'), findsOneWidget);
    await tester.tap(find.byKey(Key('check-${h.id}')));
    await tester.pumpAndSettle();
    expect(h.isDone(app.today), isTrue);
    expect(find.text('All done! 🎉'), findsOneWidget);
    expect(find.text('₹50'), findsWidgets); // wallet chip

    await tester.tap(find.byKey(const Key('walletChip')));
    await tester.pumpAndSettle();
    expect(find.text('Virtual balance'), findsOneWidget);
    expect(find.byKey(const Key('balance')), findsOneWidget);
    expect((tester.widget(find.byKey(const Key('balance'))) as Text).data, '₹50');
    expect(find.text('Habit done'), findsOneWidget);
  });

  testWidgets('past days can be selected in the week strip and marked', (tester) async {
    final app = await pumpApp(tester, seed: (a) async {
      await a.addHabit(
          name: 'Read', emoji: '📚', color: 0xFFFCC419, weekdays: {1, 2, 3, 4, 5, 6, 7}, amount: 20,
          startDate: DateTime.utc(2026, 12, 10));
    });
    expect(app.wallet.balance, -60);
    await tester.tap(find.byKey(Key('day-${dayKey(DateTime.utc(2026, 12, 12))}')));
    await tester.pumpAndSettle();
    expect(find.text('Yesterday'), findsOneWidget);
    expect(find.text('−₹20'), findsOneWidget); // missed amount shown on tile
    await tester.tap(find.byKey(Key('check-${app.data.habits.single.id}')));
    await tester.pumpAndSettle();
    expect(app.wallet.balance, -20);
  });

  testWidgets('spend flow deducts and shows in insights', (tester) async {
    final app = await pumpApp(tester, seed: (a) async => a.setStartingBalance(1000));
    await tapText(tester, 'Wallet');
    await tester.tap(find.byKey(const Key('addSpend')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('saveSpend')));
    await tester.pumpAndSettle();
    expect(find.text('Enter an amount'), findsOneWidget);
    await tester.enterText(find.byKey(const Key('spendAmount')), '250');
    await tester.tap(find.byKey(const Key('cat-games')));
    await tester.enterText(find.byKey(const Key('spendNote')), 'New game');
    await tester.pumpAndSettle();
    expect(find.text('Balance after: ₹750'), findsOneWidget);
    await tester.tap(find.byKey(const Key('saveSpend')));
    await tester.pumpAndSettle();

    expect(app.wallet.balance, 750);
    expect(app.data.spends.single.categoryId, 'games');
    expect(find.text('New game'), findsOneWidget);

    await tapText(tester, 'Insights');
    expect(find.text('Where your cash went'), findsOneWidget);
    expect(find.text('Games'), findsWidgets);
    expect(find.text('100%'), findsOneWidget);

    // Edit the spend from the biggest spends list and delete it.
    await tester.scrollUntilVisible(find.text('New game'), 150, scrollable: find.byType(Scrollable).first);
    await tester.tap(find.text('New game').last);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('deleteSpend')));
    await tester.pumpAndSettle();
    await tapText(tester, 'Delete');
    expect(app.data.spends, isEmpty);
    expect(app.wallet.balance, 1000);
  });

  testWidgets('currency dropdown changes how money is shown', (tester) async {
    final app = await pumpApp(tester, seed: (a) async => a.setStartingBalance(20));
    await tapText(tester, 'Settings');
    await tester.tap(find.byKey(const Key('currencyDropdown')));
    await tester.pumpAndSettle();
    await tapText(tester, '\$  US Dollar');
    expect(app.currency, 'USD');
    await tapText(tester, 'Today');
    expect(find.text('\$20'), findsOneWidget);
  });

  testWidgets('habit detail calendar toggles days and editor archives', (tester) async {
    final app = await pumpApp(tester, seed: (a) async {
      await a.addHabit(
          name: 'Walk', emoji: '🚶', color: 0xFF22B8CF, weekdays: {1, 2, 3, 4, 5, 6, 7}, amount: 10,
          startDate: DateTime.utc(2026, 12, 1));
    });
    final h = app.data.habits.single;
    await tester.tap(find.byKey(Key('habit-${h.id}')));
    await tester.pumpAndSettle();
    expect(find.text('Current streak'), findsOneWidget);
    expect(find.text('December 2026'), findsOneWidget);
    await tester.tap(find.byKey(const Key('cal-2026-12-05')));
    await tester.pumpAndSettle();
    expect(h.isDone(DateTime.utc(2026, 12, 5)), isTrue);
    // Days before the start date are not tappable.
    await tester.tap(find.byKey(const Key('cal-2026-11-30')).hitTestable().evaluate().isEmpty
        ? find.byKey(const Key('cal-2026-12-01'))
        : find.byKey(const Key('cal-2026-11-30')));
    await tester.pumpAndSettle();
    expect(h.isDone(DateTime.utc(2026, 12, 1)), isTrue);

    await tester.tap(find.byKey(const Key('editHabit')));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.byKey(const Key('archiveHabit')), 300,
        scrollable: find.byType(Scrollable).first);
    await tester.tap(find.byKey(const Key('archiveHabit')));
    await tester.pumpAndSettle();
    await tapText(tester, 'Archive');
    expect(h.archived, isTrue);
    expect(find.text('Start your first habit'), findsOneWidget);

    // Restore from settings.
    await tapText(tester, 'Settings');
    await tester.tap(find.byKey(const Key('archivedHabits')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(Key('restore-${h.id}')));
    await tester.pumpAndSettle();
    expect(h.archived, isFalse);
  });

  testWidgets('editing amount offers "apply to past" switch', (tester) async {
    final app = await pumpApp(tester, seed: (a) async {
      await a.addHabit(
          name: 'Walk', emoji: '🚶', color: 0xFF22B8CF, weekdays: {1, 2, 3, 4, 5, 6, 7}, amount: 10,
          startDate: DateTime.utc(2026, 12, 11));
    });
    final h = app.data.habits.single;
    await tester.tap(find.byKey(Key('habit-${h.id}')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('editHabit')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('applyToPast')), findsNothing);
    await tester.enterText(find.byKey(const Key('habitAmount')), '40');
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byKey(const Key('applyToPast')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('applyToPast')), findsOneWidget);
    await tester.tap(find.byKey(const Key('applyToPast')));
    await tester.tap(find.byKey(const Key('saveHabit')));
    await tester.pumpAndSettle();
    expect(app.wallet.balance, -80); // 2 past days missed at the new amount
  });

  testWidgets('stats screen renders with data', (tester) async {
    await pumpApp(tester, seed: (a) async {
      final h = await a.addHabit(
          name: 'Walk', emoji: '🚶', color: 0xFF22B8CF, weekdays: {1, 2, 3, 4, 5, 6, 7}, amount: 10,
          startDate: DateTime.utc(2026, 11, 1));
      for (var i = 1; i < 40; i += 2) {
        await a.toggleDone(h, addDays(a.today, -i));
      }
    });
    await tapText(tester, 'Stats');
    expect(find.text('Completion rate'), findsOneWidget);
    expect(find.text('Daily completion'), findsOneWidget);
    await tapText(tester, '90D');
    await tapText(tester, '7D');
    expect(tester.takeException(), isNull);
  });

  testWidgets('theme switch and categories screen work', (tester) async {
    final app = await pumpApp(tester);
    await tapText(tester, 'Settings');
    await tapText(tester, 'Light');
    expect(app.settings.theme.name, 'light');
    await tester.tap(find.byKey(const Key('manageCategories')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('addCategory')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('categoryName')), 'Books');
    await tester.tap(find.byKey(const Key('saveCategory')));
    await tester.pumpAndSettle();
    expect(app.data.categories.any((c) => c.name == 'Books'), isTrue);
    expect(find.text('Books'), findsOneWidget);
  });

  testWidgets('can move to future days and weeks; future habits show as planned', (tester) async {
    final app = await pumpApp(tester, seed: (a) async {
      await a.addHabit(name: 'Run', emoji: '🏃', color: 0xFF51CF66, weekdays: {1, 2, 3, 4, 5, 6, 7}, amount: 50);
    });
    final h = app.data.habits.single;
    await tester.tap(find.byKey(const Key('nextWeek')));
    await tester.pumpAndSettle();
    expect(find.text('Sunday'), findsOneWidget); // 20 Dec 2026
    expect(find.text('Sun, 20 December'), findsOneWidget);
    expect(find.text('1 habit planned'), findsOneWidget);
    // Future days can't be ticked.
    await tester.tap(find.byKey(Key('check-${h.id}')));
    await tester.pumpAndSettle();
    expect(h.isDone(DateTime.utc(2026, 12, 20)), isFalse);
    expect(find.text('You can tick this off on the day. Future days are view-only.'), findsOneWidget);
    // Pick Monday 14 Dec from the strip (same week as the 20th).
    await tester.tap(find.byKey(Key('day-${dayKey(DateTime.utc(2026, 12, 14))}')));
    await tester.pumpAndSettle();
    expect(find.text('Tomorrow'), findsOneWidget);
    // Previous week from the 14th lands on Monday 7 Dec.
    await tester.tap(find.byKey(const Key('prevWeek')));
    await tester.pumpAndSettle();
    expect(find.text('Mon, 7 December'), findsOneWidget);
    await tester.tap(find.byKey(const Key('jumpToday')));
    await tester.pumpAndSettle();
    expect(find.text('Today'), findsWidgets);
    expect(find.text('0 of 1 done'), findsOneWidget);
  });

  testWidgets('habit starting in the future is listed and can be edited', (tester) async {
    final app = await pumpApp(tester, seed: (a) async {
      await a.addHabit(
          name: 'Swim', emoji: '🏊', color: 0xFF22B8CF, weekdays: {1, 2, 3, 4, 5, 6, 7}, amount: 30,
          startDate: DateTime.utc(2026, 12, 20));
    });
    final h = app.data.habits.single;
    final list = find.byType(Scrollable).first;
    await tester.drag(list, const Offset(0, -500));
    await tester.pumpAndSettle();
    expect(find.text('NOT SCHEDULED ON THIS DAY'), findsOneWidget);
    expect(find.text('Starts Sun, 20 Dec'), findsOneWidget);
    await tester.tap(find.byKey(Key('editoff-${h.id}')));
    await tester.pumpAndSettle();
    expect(find.text('Edit habit'), findsOneWidget);
    await tester.enterText(find.byKey(const Key('habitName')), 'Swim laps');
    await tester.tap(find.byKey(const Key('saveHabit')));
    await tester.pumpAndSettle();
    expect(h.name, 'Swim laps');
    // Long-press also opens the editor.
    await tester.drag(list, const Offset(0, -500));
    await tester.pumpAndSettle();
    await tester.longPress(find.byKey(Key('offday-${h.id}')));
    await tester.pumpAndSettle();
    expect(find.text('Edit habit'), findsOneWidget);
  });

  testWidgets('habit can be created without deduction for misses', (tester) async {
    final app = await pumpApp(tester);
    await tester.tap(find.byKey(const Key('addHabit')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('habitName')), 'Read');
    await tester.enterText(find.byKey(const Key('habitAmount')), '20');
    await tester.scrollUntilVisible(find.byKey(const Key('deductSwitch')), 200,
        scrollable: find.byType(Scrollable).first);
    expect(find.text('Deduct cash if missed'), findsOneWidget);
    await tester.tap(find.byKey(const Key('deductSwitch')));
    await tester.pumpAndSettle();
    expect(find.text('Do it: earn the amount. Missing a day costs nothing.'), findsOneWidget);
    await tester.tap(find.byKey(const Key('saveHabit')));
    await tester.pumpAndSettle();
    final h = app.data.habits.single;
    expect(h.currentRule.deductOnMiss, isFalse);
    expect(find.text('+₹20 if done'), findsOneWidget);
  });

  testWidgets('marking a sick day excuses misses on that day', (tester) async {
    final app = await pumpApp(tester, seed: (a) async {
      await a.addHabit(
          name: 'Run', emoji: '🏃', color: 0xFF51CF66, weekdays: {1, 2, 3, 4, 5, 6, 7}, amount: 40,
          startDate: DateTime.utc(2026, 12, 12));
    });
    expect(app.wallet.balance, -40); // yesterday missed
    await tester.tap(find.byKey(Key('day-${dayKey(DateTime.utc(2026, 12, 12))}')));
    await tester.pumpAndSettle();
    expect(find.text('Not feeling well?'), findsOneWidget);
    await tester.tap(find.byKey(const Key('sickToggle')));
    await tester.pumpAndSettle();
    expect(app.isSick(DateTime.utc(2026, 12, 12)), isTrue);
    expect(app.wallet.balance, 0);
    expect(find.text('Sick day 🤒'), findsOneWidget);
    expect(find.text('Excused · sick day'), findsOneWidget);
    expect(find.text('🤒'), findsWidgets);
    // Undo.
    await tester.tap(find.byKey(const Key('sickToggle')));
    await tester.pumpAndSettle();
    expect(app.wallet.balance, -40);
  });

  testWidgets('a partly done sick day is not shown as "All done"', (tester) async {
    final app = await pumpApp(tester, seed: (a) async {
      for (final n in ['Run', 'Read']) {
        await a.addHabit(
            name: n, emoji: '⭐', color: 0xFF51CF66, weekdays: {1, 2, 3, 4, 5, 6, 7}, amount: 10,
            startDate: DateTime.utc(2026, 12, 1));
      }
    });
    await app.toggleDone(app.data.habits.first, app.today);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('sickToggle')));
    await tester.pumpAndSettle();
    expect(find.text('All done! 🎉'), findsNothing);
    expect(find.text('Sick day 🤒'), findsOneWidget);
    expect(find.text('1 excused'), findsOneWidget);
    expect(find.text('50%'), findsOneWidget);
  });

  test('Drive backup is off by default', () {
    expect(kDriveEnabled, isFalse);
  });

  testWidgets('without Drive, settings shows no Drive section and data stays local', (tester) async {
    final app = await pumpApp(tester);
    await tapText(tester, 'Settings');
    expect(find.text('Google Drive backup'), findsNothing);
    expect(find.byKey(const Key('connectDrive')), findsNothing);
    expect(find.text('Export backup file'), findsOneWidget);
    await tester.scrollUntilVisible(find.textContaining('stored only on this phone'), 200,
        scrollable: find.byType(Scrollable).last);
    expect(find.textContaining('stored only on this phone'), findsOneWidget);
    expect(await app.backupNow(), isFalse);
  });

  testWidgets('with Drive enabled, the connect button shows', (tester) async {
    await pumpApp(tester, cloud: _NoCloud());
    await tapText(tester, 'Settings');
    expect(find.byKey(const Key('connectDrive')), findsOneWidget);
  });
}

class _NoCloud implements CloudBackup {
  @override
  Future<String?> connect() async => null;
  @override
  Future<void> disconnect() async {}
  @override
  Future<String?> download() async => null;
  @override
  Future<void> upload(String json) async {}
}
