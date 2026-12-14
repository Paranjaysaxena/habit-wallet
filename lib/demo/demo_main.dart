// Preview entry point with sample data, used only to check the UI in a
// browser (flutter build web -t lib/demo/demo_main.dart). Not used by the APK.
import 'dart:math';

import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';

import '../data/storage.dart';
import '../logic/dates.dart';
import '../main.dart';
import '../models/models.dart';
import '../services/reminders.dart';
import '../state/app_state.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await initializeDateFormatting();
  final theme = Uri.base.queryParameters['theme'];
  final empty = Uri.base.queryParameters['empty'] == '1';
  final app = AppState(storage: MemoryStorage(), reminders: NoopReminders());
  await app.load();
  if (!empty) await seed(app);
  app.settings.theme = theme == 'light' ? ThemePref.light : ThemePref.dark;
  runApp(HabitWalletApp(state: app));
}

Future<void> seed(AppState app) async {
  final rnd = Random(7);
  final t = app.today;
  final start = addDays(t, -62);
  final specs = [
    ('🧘', 'Meditate 10 min', 0xFF7C5CFF, {1, 2, 3, 4, 5, 6, 7}, 30.0, 0.85),
    ('🏋️', 'Gym workout', 0xFFFF6B6B, {1, 3, 5}, 100.0, 0.75),
    ('📚', 'Read 20 pages', 0xFFFCC419, {1, 2, 3, 4, 5, 6, 7}, 40.0, 0.7),
    ('💧', 'Drink 3L water', 0xFF22B8CF, {1, 2, 3, 4, 5, 6, 7}, 20.0, 0.9),
    ('📵', 'No phone after 10 pm', 0xFFF06595, {1, 2, 3, 4, 5}, 50.0, 0.55),
  ];
  for (final s in specs) {
    final h = await app.addHabit(name: s.$2, emoji: s.$1, color: s.$3, weekdays: s.$4, amount: s.$5, startDate: start);
    for (final d in dayRange(start, addDays(t, -1))) {
      if (h.isScheduled(d) && rnd.nextDouble() < s.$6) h.done.add(dayKey(d));
    }
  }
  await app.addHabit(
    name: 'Swimming',
    emoji: '🏊',
    color: 0xFF5B8DEF,
    weekdays: {2, 4, 6},
    amount: 60,
    startDate: addDays(t, 5),
  );
  final read = app.data.habits[2];
  read.rules = [HabitRule(from: read.startDate, weekdays: read.currentRule.weekdays, amount: 40, deductOnMiss: false)];
  final sickDay = addDays(t, -2);
  app.data.sickDays.add(dayKey(sickDay));
  for (final h in app.data.habits) {
    h.done.remove(dayKey(sickDay));
  }
  app.data.habits[0].done.add(dayKey(t));
  app.data.habits[3].done.add(dayKey(t));
  final spends = [
    (350.0, 'food', 'Biryani night', 2),
    (180.0, 'treats', 'Cold coffee', 5),
    (1200.0, 'shopping', 'Running shoes', 9),
    (499.0, 'fun', 'Movie tickets', 12),
    (250.0, 'food', 'Pizza', 16),
    (799.0, 'games', 'New game', 20),
    (120.0, 'treats', 'Ice cream', 24),
    (300.0, 'travel', 'Cab to the mall', 33),
    (650.0, 'food', 'Dinner with friends', 40),
    (999.0, 'gadgets', 'Earbuds', 47),
  ];
  for (final s in spends) {
    await app.addSpend(amount: s.$1, categoryId: s.$2, note: s.$3, date: addDays(t, -s.$4));
  }
  app.refresh();
}
