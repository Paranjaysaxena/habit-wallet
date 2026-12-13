import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:timezone/data/latest_all.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

import '../logic/currency.dart';
import '../models/models.dart';

abstract class Reminders {
  Future<void> init();

  /// Asks for notification permission. Returns false if it was refused.
  Future<bool> requestPermission();

  /// Replaces all scheduled reminders with ones for the given habits.
  Future<void> reschedule(List<Habit> habits, String currencyCode);
}

class NoopReminders implements Reminders {
  int rescheduleCount = 0;
  @override
  Future<void> init() async {}
  @override
  Future<bool> requestPermission() async => true;
  @override
  Future<void> reschedule(List<Habit> habits, String currencyCode) async => rescheduleCount++;
}

/// Weekly repeating notifications: one per habit per scheduled weekday.
class LocalReminders implements Reminders {
  final _plugin = FlutterLocalNotificationsPlugin();
  bool _ready = false;

  @override
  Future<void> init() async {
    if (_ready || kIsWeb) return;
    tzdata.initializeTimeZones();
    try {
      final info = await FlutterTimezone.getLocalTimezone();
      tz.setLocalLocation(tz.getLocation(info.identifier));
    } catch (_) {
      tz.setLocalLocation(tz.UTC);
    }
    await _plugin.initialize(
      settings: const InitializationSettings(android: AndroidInitializationSettings('@drawable/ic_stat_habit')),
    );
    _ready = true;
  }

  AndroidFlutterLocalNotificationsPlugin? get _android =>
      _plugin.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();

  @override
  Future<bool> requestPermission() async {
    if (kIsWeb) return false;
    await init();
    return await _android?.requestNotificationsPermission() ?? true;
  }

  @override
  Future<void> reschedule(List<Habit> habits, String currencyCode) async {
    if (kIsWeb) return;
    await init();
    await _plugin.cancelAll();
    const details = NotificationDetails(
      android: AndroidNotificationDetails(
        'habit_reminders',
        'Habit reminders',
        channelDescription: 'Reminders for your habits',
        importance: Importance.high,
        priority: Priority.high,
      ),
    );
    final now = tz.TZDateTime.now(tz.local);
    for (final h in habits) {
      final minutes = h.reminderMinutes;
      if (h.archived || minutes == null) continue;
      final rule = h.currentRule;
      for (final weekday in rule.weekdays) {
        var when = tz.TZDateTime(tz.local, now.year, now.month, now.day, minutes ~/ 60, minutes % 60);
        while (when.weekday != weekday || !when.isAfter(now)) {
          when = when.add(const Duration(days: 1));
        }
        final reward = rule.amount > 0 ? ' · ${formatMoney(rule.amount, currencyCode, signed: true)}' : '';
        await _plugin.zonedSchedule(
          id: notificationId(h.id, weekday),
          title: '${h.emoji} ${h.name}',
          body: 'Time for your habit$reward',
          scheduledDate: when,
          notificationDetails: details,
          androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
          matchDateTimeComponents: DateTimeComponents.dayOfWeekAndTime,
        );
      }
    }
  }

  /// Stable id for a habit+weekday pair, kept within 31-bit range.
  static int notificationId(String habitId, int weekday) {
    var hash = 0;
    for (final c in habitId.codeUnits) {
      hash = (hash * 31 + c) & 0x0FFFFFFF;
    }
    return hash * 8 + weekday;
  }
}
