import '../logic/dates.dart';

/// A habit's schedule + reward that is in effect from [from] onwards.
/// When the user edits a habit's weekdays or cash amount, a new rule is
/// appended so that past days keep the values that applied at the time.
class HabitRule {
  final Day from;
  final Set<int> weekdays; // 1 = Mon ... 7 = Sun
  final double amount;
  final bool deductOnMiss; // false = missing costs nothing, doing still earns

  const HabitRule({required this.from, required this.weekdays, required this.amount, this.deductOnMiss = true});

  bool get everyDay => weekdays.length == 7;

  Map<String, dynamic> toJson() => {
        'from': dayKey(from),
        'weekdays': (weekdays.toList()..sort()),
        'amount': amount,
        'deductOnMiss': deductOnMiss,
      };

  factory HabitRule.fromJson(Map<String, dynamic> j) => HabitRule(
        from: parseDay(j['from'] as String),
        weekdays: (j['weekdays'] as List).map((e) => (e as num).toInt()).toSet(),
        amount: (j['amount'] as num).toDouble(),
        deductOnMiss: (j['deductOnMiss'] as bool?) ?? true,
      );
}

class Habit {
  final String id;
  String name;
  String emoji;
  int color;
  String note;
  Day startDate;
  Day? archivedFrom; // first day the habit no longer counts
  int order;
  int? reminderMinutes; // minutes after midnight, null = no reminder
  List<HabitRule> rules; // sorted by from, rules.first.from == startDate
  Set<String> done; // day keys

  Habit({
    required this.id,
    required this.name,
    required this.emoji,
    required this.color,
    this.note = '',
    required this.startDate,
    this.archivedFrom,
    this.order = 0,
    this.reminderMinutes,
    required this.rules,
    Set<String>? done,
  }) : done = done ?? <String>{};

  bool get archived => archivedFrom != null;

  HabitRule get currentRule => rules.last;

  HabitRule ruleOn(Day d) {
    var r = rules.first;
    for (final rule in rules) {
      if (!rule.from.isAfter(d)) {
        r = rule;
      } else {
        break;
      }
    }
    return r;
  }

  /// Whether this habit is expected to be done on [d].
  bool isScheduled(Day d) {
    if (d.isBefore(startDate)) return false;
    if (archivedFrom != null && !d.isBefore(archivedFrom!)) return false;
    return ruleOn(d).weekdays.contains(d.weekday);
  }

  bool isDone(Day d) => done.contains(dayKey(d));

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'emoji': emoji,
        'color': color,
        'note': note,
        'startDate': dayKey(startDate),
        'archivedFrom': archivedFrom == null ? null : dayKey(archivedFrom!),
        'order': order,
        'reminderMinutes': reminderMinutes,
        'rules': rules.map((r) => r.toJson()).toList(),
        'done': (done.toList()..sort()),
      };

  factory Habit.fromJson(Map<String, dynamic> j) => Habit(
        id: j['id'] as String,
        name: j['name'] as String,
        emoji: j['emoji'] as String,
        color: (j['color'] as num).toInt(),
        note: (j['note'] as String?) ?? '',
        startDate: parseDay(j['startDate'] as String),
        archivedFrom: j['archivedFrom'] == null ? null : parseDay(j['archivedFrom'] as String),
        order: (j['order'] as num?)?.toInt() ?? 0,
        reminderMinutes: (j['reminderMinutes'] as num?)?.toInt(),
        rules: (j['rules'] as List).map((e) => HabitRule.fromJson(Map<String, dynamic>.from(e as Map))).toList()
          ..sort((a, b) => a.from.compareTo(b.from)),
        done: (j['done'] as List? ?? const []).map((e) => e as String).toSet(),
      );
}

class SpendCategory {
  final String id;
  String name;
  String emoji;
  int color;

  SpendCategory({required this.id, required this.name, required this.emoji, required this.color});

  Map<String, dynamic> toJson() => {'id': id, 'name': name, 'emoji': emoji, 'color': color};

  factory SpendCategory.fromJson(Map<String, dynamic> j) => SpendCategory(
        id: j['id'] as String,
        name: j['name'] as String,
        emoji: j['emoji'] as String,
        color: (j['color'] as num).toInt(),
      );
}

class Spend {
  final String id;
  double amount;
  String categoryId;
  String note;
  Day date;
  DateTime createdAt;

  Spend({
    required this.id,
    required this.amount,
    required this.categoryId,
    this.note = '',
    required this.date,
    required this.createdAt,
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'amount': amount,
        'categoryId': categoryId,
        'note': note,
        'date': dayKey(date),
        'createdAt': createdAt.toIso8601String(),
      };

  factory Spend.fromJson(Map<String, dynamic> j) => Spend(
        id: j['id'] as String,
        amount: (j['amount'] as num).toDouble(),
        categoryId: j['categoryId'] as String,
        note: (j['note'] as String?) ?? '',
        date: parseDay(j['date'] as String),
        createdAt: DateTime.parse(j['createdAt'] as String),
      );
}

enum ThemePref { system, light, dark }

class AppSettings {
  String currencyCode;
  ThemePref theme;
  int weekStart; // 1 = Monday, 7 = Sunday
  double startingBalance;
  bool driveConnected;
  bool driveAutoBackup;
  String? driveEmail;
  DateTime? lastDriveBackup;

  AppSettings({
    this.currencyCode = 'INR',
    this.theme = ThemePref.system,
    this.weekStart = 1,
    this.startingBalance = 0,
    this.driveConnected = false,
    this.driveAutoBackup = true,
    this.driveEmail,
    this.lastDriveBackup,
  });

  Map<String, dynamic> toJson() => {
        'currencyCode': currencyCode,
        'theme': theme.name,
        'weekStart': weekStart,
        'startingBalance': startingBalance,
        'driveConnected': driveConnected,
        'driveAutoBackup': driveAutoBackup,
        'driveEmail': driveEmail,
        'lastDriveBackup': lastDriveBackup?.toIso8601String(),
      };

  factory AppSettings.fromJson(Map<String, dynamic> j) => AppSettings(
        currencyCode: (j['currencyCode'] as String?) ?? 'INR',
        theme: ThemePref.values.firstWhere((t) => t.name == j['theme'], orElse: () => ThemePref.system),
        weekStart: (j['weekStart'] as num?)?.toInt() ?? 1,
        startingBalance: (j['startingBalance'] as num?)?.toDouble() ?? 0,
        driveConnected: (j['driveConnected'] as bool?) ?? false,
        driveAutoBackup: (j['driveAutoBackup'] as bool?) ?? true,
        driveEmail: j['driveEmail'] as String?,
        lastDriveBackup: j['lastDriveBackup'] == null ? null : DateTime.tryParse(j['lastDriveBackup'] as String),
      );
}

const _defaultCategories = [
  ('food', 'Food', '🍔', 0xFF338CED),
  ('treats', 'Treats', '☕', 0xFFE76624),
  ('shopping', 'Shopping', '🛍️', 0xFF00A888),
  ('fun', 'Entertainment', '🎬', 0xFFD28E05),
  ('games', 'Games', '🎮', 0xFFE24D8B),
  ('travel', 'Travel', '🚕', 0xFF0AAC23),
  ('gadgets', 'Gadgets', '📱', 0xFF9887EF),
  ('other', 'Other', '💡', 0xFF8A8F98),
];

class AppData {
  static const schemaVersion = 1;

  List<Habit> habits;
  List<Spend> spends;
  List<SpendCategory> categories;
  AppSettings settings;
  DateTime updatedAt;

  AppData({
    required this.habits,
    required this.spends,
    required this.categories,
    required this.settings,
    required this.updatedAt,
  });

  factory AppData.empty() => AppData(
        habits: [],
        spends: [],
        categories: [
          for (final c in _defaultCategories) SpendCategory(id: c.$1, name: c.$2, emoji: c.$3, color: c.$4),
        ],
        settings: AppSettings(),
        updatedAt: DateTime.now(),
      );

  Map<String, dynamic> toJson() => {
        'app': 'habit_wallet',
        'schemaVersion': schemaVersion,
        'updatedAt': updatedAt.toIso8601String(),
        'habits': habits.map((h) => h.toJson()).toList(),
        'spends': spends.map((s) => s.toJson()).toList(),
        'categories': categories.map((c) => c.toJson()).toList(),
        'settings': settings.toJson(),
      };

  factory AppData.fromJson(Map<String, dynamic> j) {
    if (j['app'] != 'habit_wallet') {
      throw const FormatException('This file is not a Habit Wallet backup.');
    }
    return AppData(
      habits: (j['habits'] as List).map((e) => Habit.fromJson(Map<String, dynamic>.from(e as Map))).toList(),
      spends: (j['spends'] as List).map((e) => Spend.fromJson(Map<String, dynamic>.from(e as Map))).toList(),
      categories:
          (j['categories'] as List).map((e) => SpendCategory.fromJson(Map<String, dynamic>.from(e as Map))).toList(),
      settings: AppSettings.fromJson(Map<String, dynamic>.from(j['settings'] as Map)),
      updatedAt: DateTime.tryParse(j['updatedAt'] as String? ?? '') ?? DateTime.now(),
    );
  }
}
