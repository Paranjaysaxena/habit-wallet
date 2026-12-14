import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:uuid/uuid.dart';

import '../data/storage.dart';
import '../logic/dates.dart';
import '../logic/ledger.dart';
import '../models/models.dart';
import '../services/drive_backup.dart';
import '../services/reminders.dart';

enum SyncState { idle, working, ok, error }

class AppState extends ChangeNotifier {
  final Storage storage;
  final CloudBackup? cloud;
  final Reminders reminders;
  final DateTime Function() clock;
  final Duration backupDelay;
  static const _uuid = Uuid();

  AppData data = AppData.empty();
  bool loaded = false;

  SyncState syncState = SyncState.idle;
  String? syncMessage;
  Timer? _backupTimer;

  List<LedgerEntry>? _ledger;
  Day? _ledgerDay;

  AppState({
    required this.storage,
    this.cloud,
    Reminders? reminders,
    DateTime Function()? clock,
    this.backupDelay = const Duration(seconds: 8),
  }) : reminders = reminders ?? NoopReminders(),
       clock = clock ?? DateTime.now;

  Day get today => dayOf(clock());
  AppSettings get settings => data.settings;
  String get currency => data.settings.currencyCode;

  List<Habit> get activeHabits =>
      data.habits.where((h) => !h.archived).toList()..sort((a, b) => a.order.compareTo(b.order));
  List<Habit> get archivedHabits => data.habits.where((h) => h.archived).toList();

  List<LedgerEntry> get ledger {
    final t = today;
    if (_ledger == null || _ledgerDay == null || !sameDay(_ledgerDay!, t)) {
      _ledger = buildLedger(data, t);
      _ledgerDay = t;
    }
    return _ledger!;
  }

  WalletSummary get wallet => summarize(data, ledger, today);

  Habit? habitById(String id) => data.habits.where((h) => h.id == id).firstOrNull;
  SpendCategory categoryById(String id) =>
      data.categories.where((c) => c.id == id).firstOrNull ??
      SpendCategory(id: id, name: 'Deleted category', emoji: '❔', color: 0xFF90A4AE);

  // ---------------------------------------------------------------- loading

  Future<void> load() async {
    final text = await storage.read();
    if (text != null) {
      try {
        data = AppData.fromJson(jsonDecode(text) as Map<String, dynamic>);
      } catch (e) {
        debugPrint('Could not read saved data: $e');
      }
    }
    loaded = true;
    notifyListeners();
    unawaited(_rescheduleReminders());
    // Back up at least once a day when the app is opened.
    final last = settings.lastDriveBackup;
    if (_canAutoBackup && (last == null || clock().difference(last) > const Duration(hours: 20))) {
      _scheduleBackup(immediate: true);
    }
  }

  /// Re-evaluates date-dependent values (e.g. after midnight).
  void refresh() {
    _ledger = null;
    notifyListeners();
  }

  Future<void> _commit({bool habitsChanged = false, bool backup = true}) async {
    data.updatedAt = clock();
    _ledger = null;
    notifyListeners();
    await storage.write(jsonEncode(data.toJson()));
    if (habitsChanged) unawaited(_rescheduleReminders());
    if (backup) _scheduleBackup();
  }

  Future<void> _rescheduleReminders() async {
    try {
      await reminders.reschedule(activeHabits, currency);
    } catch (e) {
      debugPrint('Reminder scheduling failed: $e');
    }
  }

  // ----------------------------------------------------------------- habits

  Future<Habit> addHabit({
    required String name,
    required String emoji,
    required int color,
    required Set<int> weekdays,
    required double amount,
    bool deductOnMiss = true,
    String note = '',
    int? reminderMinutes,
    Day? startDate,
  }) async {
    final start = startDate ?? today;
    final h = Habit(
      id: _uuid.v4(),
      name: name.trim(),
      emoji: emoji,
      color: color,
      note: note.trim(),
      startDate: start,
      order: data.habits.fold<int>(0, (m, h) => h.order >= m ? h.order + 1 : m),
      reminderMinutes: reminderMinutes,
      rules: [
        HabitRule(from: start, weekdays: {...weekdays}, amount: amount, deductOnMiss: deductOnMiss),
      ],
    );
    data.habits.add(h);
    await _commit(habitsChanged: true);
    return h;
  }

  /// Updates a habit. Schedule/amount changes apply from today onwards unless
  /// [applyToPast] is true, in which case they replace the whole history.
  Future<void> updateHabit(
    Habit h, {
    required String name,
    required String emoji,
    required int color,
    required Set<int> weekdays,
    required double amount,
    bool deductOnMiss = true,
    String note = '',
    int? reminderMinutes,
    required Day startDate,
    bool applyToPast = false,
  }) async {
    h
      ..name = name.trim()
      ..emoji = emoji
      ..color = color
      ..note = note.trim()
      ..reminderMinutes = reminderMinutes;

    final t = today;
    final ruleChanged =
        !setEquals(h.currentRule.weekdays, weekdays) ||
        h.currentRule.amount != amount ||
        h.currentRule.deductOnMiss != deductOnMiss;
    if (applyToPast) {
      h.rules = [
        HabitRule(from: startDate, weekdays: {...weekdays}, amount: amount, deductOnMiss: deductOnMiss),
      ];
    } else if (ruleChanged) {
      final from = startDate.isAfter(t) ? startDate : t;
      h.rules = [
        ...h.rules.where((r) => r.from.isBefore(from)),
        HabitRule(from: from, weekdays: {...weekdays}, amount: amount, deductOnMiss: deductOnMiss),
      ];
    }
    h.startDate = startDate;
    _normalizeRules(h);
    // Completions before the start date no longer count.
    h.done.removeWhere((k) => parseDay(k).isBefore(startDate));
    await _commit(habitsChanged: true);
  }

  /// Ensures rules are sorted and the first one starts on the start date.
  void _normalizeRules(Habit h) {
    h.rules.sort((a, b) => a.from.compareTo(b.from));
    // Drop rules fully superseded by the start date, keeping the latest one.
    final before = h.rules.where((r) => !r.from.isAfter(h.startDate)).toList();
    final after = h.rules.where((r) => r.from.isAfter(h.startDate)).toList();
    final base = before.isNotEmpty ? before.last : after.removeAt(0);
    h.rules = [
      HabitRule(from: h.startDate, weekdays: base.weekdays, amount: base.amount, deductOnMiss: base.deductOnMiss),
      ...after,
    ];
  }

  Set<String> get sickDays => data.sickDays;
  bool isSick(Day d) => data.sickDays.contains(dayKey(d));

  /// Marks or unmarks a whole day as a sick day: habits not done that day
  /// cost nothing and don't break streaks.
  Future<void> toggleSickDay(Day d) async {
    final k = dayKey(d);
    if (!data.sickDays.remove(k)) data.sickDays.add(k);
    await _commit();
  }

  int sickDaysBetween(Day from, Day to) =>
      data.sickDays.where((k) => !parseDay(k).isBefore(from) && !parseDay(k).isAfter(to)).length;

  /// Marks a habit done/undone on a day. Only scheduled days up to today.
  Future<bool> toggleDone(Habit h, Day d) async {
    if (d.isAfter(today) || !h.isScheduled(d)) return false;
    final k = dayKey(d);
    if (!h.done.remove(k)) h.done.add(k);
    await _commit();
    return true;
  }

  Future<void> archiveHabit(Habit h) async {
    // If already done today, keep today's credit and stop from tomorrow.
    h.archivedFrom = h.isDone(today) ? addDays(today, 1) : today;
    await _commit(habitsChanged: true);
  }

  Future<void> restoreHabit(Habit h) async {
    final from = h.archivedFrom!;
    h.archivedFrom = null;
    // Days while archived should not count as missed: restart the schedule
    // from today with the habit's current rule.
    if (from.isBefore(today)) {
      final rule = h.currentRule;
      h.rules = [
        ...h.rules,
        HabitRule(from: today, weekdays: rule.weekdays, amount: rule.amount, deductOnMiss: rule.deductOnMiss),
      ];
      // Mark the archived gap as not scheduled.
      h.rules.insert(h.rules.length - 1, HabitRule(from: from, weekdays: const {}, amount: rule.amount));
      h.rules.sort((a, b) => a.from.compareTo(b.from));
    }
    h.order = data.habits.fold<int>(0, (m, x) => x.order >= m ? x.order + 1 : m);
    await _commit(habitsChanged: true);
  }

  Future<void> deleteHabit(Habit h) async {
    data.habits.remove(h);
    await _commit(habitsChanged: true);
  }

  Future<void> reorderHabits(List<Habit> ordered) async {
    for (var i = 0; i < ordered.length; i++) {
      ordered[i].order = i;
    }
    await _commit();
  }

  // ----------------------------------------------------------------- spends

  Future<Spend> addSpend({required double amount, required String categoryId, String note = '', Day? date}) async {
    final s = Spend(
      id: _uuid.v4(),
      amount: amount,
      categoryId: categoryId,
      note: note.trim(),
      date: date ?? today,
      createdAt: clock(),
    );
    data.spends.add(s);
    await _commit();
    return s;
  }

  Future<void> updateSpend(
    Spend s, {
    required double amount,
    required String categoryId,
    String note = '',
    required Day date,
  }) async {
    s
      ..amount = amount
      ..categoryId = categoryId
      ..note = note.trim()
      ..date = date;
    await _commit();
  }

  Future<void> deleteSpend(Spend s) async {
    data.spends.remove(s);
    await _commit();
  }

  // ------------------------------------------------------------- categories

  Future<SpendCategory> addCategory(String name, String emoji, int color) async {
    final c = SpendCategory(id: _uuid.v4(), name: name.trim(), emoji: emoji, color: color);
    data.categories.add(c);
    await _commit();
    return c;
  }

  Future<void> updateCategory(SpendCategory c, String name, String emoji, int color) async {
    c
      ..name = name.trim()
      ..emoji = emoji
      ..color = color;
    await _commit();
  }

  /// Deletes a category; its spends move to [moveTo].
  Future<void> deleteCategory(SpendCategory c, SpendCategory moveTo) async {
    for (final s in data.spends) {
      if (s.categoryId == c.id) s.categoryId = moveTo.id;
    }
    data.categories.remove(c);
    await _commit();
  }

  // --------------------------------------------------------------- settings

  Future<void> setCurrency(String code) async {
    settings.currencyCode = code;
    await _commit(habitsChanged: true);
  }

  Future<void> setTheme(ThemePref t) async {
    settings.theme = t;
    await _commit();
  }

  Future<void> setWeekStart(int weekday) async {
    settings.weekStart = weekday;
    await _commit();
  }

  Future<void> setStartingBalance(double v) async {
    settings.startingBalance = v;
    await _commit();
  }

  // ----------------------------------------------------------- backup/sync

  String exportJson() => const JsonEncoder.withIndent('  ').convert(data.toJson());

  /// Replaces all data with a backup. Drive connection settings on this
  /// device are kept.
  Future<void> importJson(String text) async {
    final incoming = AppData.fromJson(jsonDecode(text) as Map<String, dynamic>);
    final s = settings;
    incoming.settings
      ..driveConnected = s.driveConnected
      ..driveEmail = s.driveEmail
      ..driveAutoBackup = s.driveAutoBackup
      ..lastDriveBackup = s.lastDriveBackup;
    data = incoming;
    await _commit(habitsChanged: true, backup: false);
  }

  bool get _canAutoBackup => cloud != null && settings.driveConnected && settings.driveAutoBackup;

  void _scheduleBackup({bool immediate = false}) {
    if (!_canAutoBackup) return;
    _backupTimer?.cancel();
    _backupTimer = Timer(immediate ? Duration.zero : backupDelay, () => backupNow(silent: true));
  }

  /// Runs any pending backup right away (e.g. when the app goes to background).
  Future<void> flushBackup() async {
    if (_backupTimer?.isActive ?? false) {
      _backupTimer!.cancel();
      await backupNow(silent: true);
    }
  }

  void _setSync(SyncState s, [String? msg]) {
    syncState = s;
    syncMessage = msg;
    notifyListeners();
  }

  /// Connects Google Drive. Returns true if a backup already exists there and
  /// this device has no habits yet (so the UI can offer a restore).
  Future<bool> connectDrive() async {
    final c = cloud;
    if (c == null) return false;
    _setSync(SyncState.working, 'Connecting…');
    try {
      final email = await c.connect();
      settings
        ..driveConnected = true
        ..driveEmail = email;
      final existing = await c.download();
      await storage.write(jsonEncode(data.toJson()));
      if (existing != null && data.habits.isEmpty && data.spends.isEmpty) {
        _setSync(SyncState.ok, 'Connected');
        return true;
      }
      await backupNow();
      return false;
    } catch (e) {
      _setSync(SyncState.error, _friendly(e));
      return false;
    }
  }

  Future<void> disconnectDrive() async {
    _backupTimer?.cancel();
    try {
      await cloud?.disconnect();
    } catch (_) {}
    settings
      ..driveConnected = false
      ..driveEmail = null;
    _setSync(SyncState.idle);
    await _commit(backup: false);
  }

  Future<void> setAutoBackup(bool on) async {
    settings.driveAutoBackup = on;
    await _commit(backup: false);
    if (on) _scheduleBackup(immediate: true);
  }

  Future<bool> backupNow({bool silent = false}) async {
    final c = cloud;
    if (c == null || !settings.driveConnected) return false;
    _setSync(SyncState.working, 'Backing up…');
    try {
      settings.lastDriveBackup = clock();
      await c.upload(exportJson());
      await storage.write(jsonEncode(data.toJson()));
      _setSync(SyncState.ok, 'Backed up');
      return true;
    } catch (e) {
      _setSync(SyncState.error, _friendly(e));
      return false;
    }
  }

  Future<bool> restoreFromDrive() async {
    final c = cloud;
    if (c == null || !settings.driveConnected) return false;
    _setSync(SyncState.working, 'Restoring…');
    try {
      final text = await c.download();
      if (text == null) {
        _setSync(SyncState.error, 'No backup found in your Drive yet.');
        return false;
      }
      await importJson(text);
      _setSync(SyncState.ok, 'Restored from Drive');
      return true;
    } catch (e) {
      _setSync(SyncState.error, _friendly(e));
      return false;
    }
  }

  String _friendly(Object e) {
    final s = e.toString();
    if (s.contains('canceled') || s.contains('cancelled')) return 'Sign-in was cancelled.';
    if (s.contains('SocketException') || s.contains('ClientException') || s.contains('Failed host lookup')) {
      return 'No internet connection. Will retry later.';
    }
    if (e is CloudBackupException) return e.message;
    return s.length > 160 ? '${s.substring(0, 160)}…' : s;
  }

  @override
  void dispose() {
    _backupTimer?.cancel();
    super.dispose();
  }
}
