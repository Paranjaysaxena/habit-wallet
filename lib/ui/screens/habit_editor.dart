import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../logic/currency.dart';
import '../../logic/dates.dart';
import '../../models/models.dart';
import '../../state/app_state.dart';
import '../theme.dart';
import '../widgets/common.dart';
import '../widgets/emoji_picker.dart';

Future<void> openHabitEditor(BuildContext context, {Habit? habit}) {
  return Navigator.of(context)
      .push(MaterialPageRoute(fullscreenDialog: true, builder: (_) => HabitEditorScreen(habit: habit)));
}

const _suggestions = [
  ('🧘', 'Meditate', 0xFF7C5CFF),
  ('💧', 'Drink 8 glasses of water', 0xFF22B8CF),
  ('🏋️', 'Workout', 0xFFFF6B6B),
  ('📚', 'Read 20 pages', 0xFFFCC419),
  ('🏃', 'Morning run', 0xFF51CF66),
  ('😴', 'Sleep before 11 pm', 0xFF5B8DEF),
  ('📵', 'No social media', 0xFFF06595),
  ('✍️', 'Journal', 0xFFA9784F),
  ('🥗', 'Eat healthy', 0xFF20C997),
  ('🚭', 'No smoking', 0xFF868E96),
];

class HabitEditorScreen extends StatefulWidget {
  final Habit? habit;
  const HabitEditorScreen({super.key, this.habit});

  @override
  State<HabitEditorScreen> createState() => _HabitEditorScreenState();
}

class _HabitEditorScreenState extends State<HabitEditorScreen> {
  late final TextEditingController _name;
  late final TextEditingController _amount;
  late final TextEditingController _note;
  late String _emoji;
  late int _color;
  late Set<int> _weekdays;
  late bool _everyDay;
  int? _reminder;
  late Day _start;
  bool _applyToPast = false;
  late bool _deduct;
  String? _nameError;

  bool get _editing => widget.habit != null;

  @override
  void initState() {
    super.initState();
    final h = widget.habit;
    final app = context.read<AppState>();
    _name = TextEditingController(text: h?.name ?? '');
    final amt = h?.currentRule.amount ?? 50;
    _amount = TextEditingController(text: amt == amt.roundToDouble() ? amt.toInt().toString() : amt.toString());
    _note = TextEditingController(text: h?.note ?? '');
    _emoji = h?.emoji ?? '✅';
    _color = h?.color ?? habitPalette.first;
    _weekdays = {...?h?.currentRule.weekdays};
    if (_weekdays.isEmpty) _weekdays = {1, 2, 3, 4, 5, 6, 7};
    _everyDay = _weekdays.length == 7;
    _reminder = h?.reminderMinutes;
    _start = h?.startDate ?? app.today;
    _deduct = h?.currentRule.deductOnMiss ?? true;
  }

  @override
  void dispose() {
    _name.dispose();
    _amount.dispose();
    _note.dispose();
    super.dispose();
  }

  double get _amountValue => double.tryParse(_amount.text.replaceAll(',', '').trim()) ?? 0;

  bool get _scheduleChanged {
    final h = widget.habit;
    if (h == null) return false;
    return !setEquals(h.currentRule.weekdays, _weekdays) ||
        h.currentRule.amount != _amountValue ||
        h.currentRule.deductOnMiss != _deduct;
  }

  Future<void> _save() async {
    final name = _name.text.trim();
    if (name.isEmpty) {
      setState(() => _nameError = 'Give your habit a name');
      return;
    }
    if (_weekdays.isEmpty) {
      showSnack(context, 'Pick at least one day');
      return;
    }
    final app = context.read<AppState>();
    if (_reminder != null) {
      final ok = await app.reminders.requestPermission();
      if (!ok && mounted) showSnack(context, 'Notifications are off for this app, so reminders won’t show.');
    }
    if (_editing) {
      await app.updateHabit(
        widget.habit!,
        name: name,
        emoji: _emoji,
        color: _color,
        weekdays: _weekdays,
        amount: _amountValue,
        deductOnMiss: _deduct,
        note: _note.text,
        reminderMinutes: _reminder,
        startDate: _start,
        applyToPast: _applyToPast,
      );
    } else {
      await app.addHabit(
        name: name,
        emoji: _emoji,
        color: _color,
        weekdays: _weekdays,
        amount: _amountValue,
        deductOnMiss: _deduct,
        note: _note.text,
        reminderMinutes: _reminder,
        startDate: _start,
      );
    }
    if (mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    final cur = currencyFor(app.currency);
    final color = Color(_color);

    return Scaffold(
      appBar: AppBar(
        leading: IconButton(icon: const Icon(Icons.close_rounded), onPressed: () => Navigator.pop(context)),
        title: Text(_editing ? 'Edit habit' : 'New habit'),
        actions: [
          TextButton(
            key: const Key('saveHabit'),
            onPressed: _save,
            child: const Text('Save', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 40),
        children: [
          Center(
            child: GestureDetector(
              key: const Key('emojiButton'),
              onTap: () async {
                final e = await pickEmoji(context, current: _emoji);
                if (e != null) setState(() => _emoji = e);
              },
              child: Stack(
                clipBehavior: Clip.none,
                children: [
                  EmojiAvatar(emoji: _emoji, color: color, size: 92),
                  Positioned(
                    right: -4,
                    bottom: -4,
                    child: Container(
                      padding: const EdgeInsets.all(6),
                      decoration: BoxDecoration(color: color, shape: BoxShape.circle),
                      child: const Icon(Icons.edit_rounded, size: 16, color: Colors.white),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 8),
          Center(
            child: Text('Tap to change icon', style: context.text.bodySmall?.copyWith(color: context.colors.muted)),
          ),
          const SizedBox(height: 20),
          FormSection(
            label: 'Name',
            child: TextField(
              key: const Key('habitName'),
              controller: _name,
              textCapitalization: TextCapitalization.sentences,
              decoration: InputDecoration(hintText: 'e.g. Meditate for 10 minutes', errorText: _nameError),
              onChanged: (_) {
                if (_nameError != null) setState(() => _nameError = null);
              },
            ),
          ),
          if (!_editing) ...[
            SizedBox(
              height: 40,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: _suggestions.length,
                separatorBuilder: (_, _) => const SizedBox(width: 8),
                itemBuilder: (_, i) {
                  final s = _suggestions[i];
                  return ActionChip(
                    label: Text('${s.$1} ${s.$2}'),
                    onPressed: () => setState(() {
                      _emoji = s.$1;
                      _name.text = s.$2;
                      _color = s.$3;
                      _nameError = null;
                    }),
                  );
                },
              ),
            ),
            const SizedBox(height: 22),
          ],
          FormSection(
            label: 'Colour',
            child: ColorPickerRow(selected: _color, onChanged: (c) => setState(() => _color = c)),
          ),
          FormSection(
            label: 'Repeat',
            hint: _everyDay
                ? 'Every day of the week.'
                : _weekdays.isEmpty
                ? 'Pick at least one day.'
                : 'Only on ${(_weekdays.toList()..sort()).map((d) => weekdayAbbr[d - 1]).join(', ')}. Other days cost nothing.',
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SegmentedButton<bool>(
                  showSelectedIcon: false,
                  segments: const [
                    ButtonSegment(value: true, label: Text('Every day')),
                    ButtonSegment(value: false, label: Text('Specific days')),
                  ],
                  selected: {_everyDay},
                  onSelectionChanged: (v) => setState(() {
                    _everyDay = v.first;
                    if (_everyDay) _weekdays = {1, 2, 3, 4, 5, 6, 7};
                  }),
                ),
                if (!_everyDay) ...[
                  const SizedBox(height: 14),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      for (var d = 1; d <= 7; d++)
                        _DayChip(
                          key: Key('wd-$d'),
                          label: weekdayShort[d - 1],
                          selected: _weekdays.contains(d),
                          color: color,
                          onTap: () => setState(() {
                            if (!_weekdays.remove(d)) _weekdays.add(d);
                          }),
                        ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 8,
                    children: [
                      ActionChip(
                        label: const Text('Weekdays'),
                        onPressed: () => setState(() => _weekdays = {1, 2, 3, 4, 5}),
                      ),
                      ActionChip(label: const Text('Weekends'), onPressed: () => setState(() => _weekdays = {6, 7})),
                      ActionChip(
                        label: const Text('Mon · Wed · Fri'),
                        onPressed: () => setState(() => _weekdays = {1, 3, 5}),
                      ),
                    ],
                  ),
                ],
              ],
            ),
          ),
          FormSection(
            label: 'Virtual cash per day',
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                TextField(
                  key: const Key('habitAmount'),
                  controller: _amount,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]'))],
                  decoration: InputDecoration(prefixText: cur.symbol, hintText: '0'),
                  onChanged: (_) => setState(() {}),
                ),
                const SizedBox(height: 12),
                Card(
                  child: SwitchListTile(
                    key: const Key('deductSwitch'),
                    value: _deduct,
                    onChanged: (v) => setState(() => _deduct = v),
                    secondary: Icon(
                      Icons.remove_circle_outline_rounded,
                      color: _deduct ? context.colors.miss : context.colors.muted,
                    ),
                    title: const Text('Deduct cash if missed'),
                    subtitle: Text(
                      _deduct
                          ? 'Do it: earn the amount. Miss a scheduled day: lose the same amount.'
                          : 'Do it: earn the amount. Missing a day costs nothing.',
                      style: context.text.bodySmall?.copyWith(color: context.colors.muted),
                    ),
                  ),
                ),
              ],
            ),
          ),
          if (_editing && _scheduleChanged)
            Padding(
              padding: const EdgeInsets.only(bottom: 22),
              child: Card(
                child: SwitchListTile(
                  key: const Key('applyToPast'),
                  value: _applyToPast,
                  onChanged: (v) => setState(() => _applyToPast = v),
                  title: const Text('Also apply to past days'),
                  subtitle: Text(
                    _applyToPast
                        ? 'Your wallet history will be recalculated with the new settings.'
                        : 'New settings apply from today. Past days stay as they were.',
                    style: context.text.bodySmall?.copyWith(color: context.colors.muted),
                  ),
                ),
              ),
            ),
          FormSection(
            label: 'Reminder',
            child: Card(
              child: Column(
                children: [
                  SwitchListTile(
                    key: const Key('reminderSwitch'),
                    value: _reminder != null,
                    title: const Text('Remind me'),
                    secondary: const Icon(Icons.notifications_none_rounded),
                    onChanged: (v) async {
                      if (v) {
                        final t = await showTimePicker(
                          context: context,
                          initialTime: const TimeOfDay(hour: 8, minute: 0),
                        );
                        if (t != null) setState(() => _reminder = t.hour * 60 + t.minute);
                      } else {
                        setState(() => _reminder = null);
                      }
                    },
                  ),
                  if (_reminder != null)
                    ListTile(
                      leading: const Icon(Icons.schedule_rounded),
                      title: const Text('Time'),
                      trailing: Text(
                        TimeOfDay(hour: _reminder! ~/ 60, minute: _reminder! % 60).format(context),
                        style: context.text.titleMedium?.copyWith(color: accent),
                      ),
                      onTap: () async {
                        final t = await showTimePicker(
                          context: context,
                          initialTime: TimeOfDay(hour: _reminder! ~/ 60, minute: _reminder! % 60),
                        );
                        if (t != null) setState(() => _reminder = t.hour * 60 + t.minute);
                      },
                    ),
                ],
              ),
            ),
          ),
          FormSection(
            label: 'Start date',
            hint: 'Pick a past date to fill in earlier days, or a future date to start later.',
            child: Card(
              child: ListTile(
                key: const Key('startDate'),
                leading: const Icon(Icons.event_rounded),
                title: Text(DateFormat('EEE, d MMM yyyy').format(_start)),
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: () async {
                  final t = app.today;
                  final picked = await showDatePicker(
                    context: context,
                    initialDate: _start,
                    firstDate: DateTime(t.year - 3),
                    lastDate: DateTime(t.year + 1),
                  );
                  if (picked != null) setState(() => _start = dayOf(picked));
                },
              ),
            ),
          ),
          FormSection(
            label: 'Note (optional)',
            child: TextField(
              controller: _note,
              maxLines: 3,
              minLines: 1,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(hintText: 'Why does this habit matter to you?'),
            ),
          ),
          FilledButton(onPressed: _save, child: Text(_editing ? 'Save changes' : 'Create habit')),
          if (_editing) ...[
            const SizedBox(height: 12),
            OutlinedButton.icon(
              key: const Key('archiveHabit'),
              icon: const Icon(Icons.archive_outlined),
              label: const Text('Archive habit'),
              onPressed: () async {
                final ok = await confirmDialog(
                  context,
                  title: 'Archive “${widget.habit!.name}”?',
                  message:
                      'It stops showing up and stops earning or costing cash. Its history and past cash stay. '
                      'You can restore it from Settings.',
                  confirm: 'Archive',
                );
                if (!ok || !context.mounted) return;
                await app.archiveHabit(widget.habit!);
                if (context.mounted) Navigator.of(context).popUntil((r) => r.isFirst);
              },
            ),
            const SizedBox(height: 12),
            TextButton.icon(
              key: const Key('deleteHabit'),
              style: TextButton.styleFrom(foregroundColor: context.colors.miss, minimumSize: const Size(64, 48)),
              icon: const Icon(Icons.delete_outline_rounded),
              label: const Text('Delete habit'),
              onPressed: () async {
                final ok = await confirmDialog(
                  context,
                  title: 'Delete “${widget.habit!.name}”?',
                  message:
                      'This removes the habit and all its history, including every credit and deduction it '
                      'made in your wallet. To keep history, archive it instead.',
                  confirm: 'Delete',
                  destructive: true,
                );
                if (!ok || !context.mounted) return;
                await app.deleteHabit(widget.habit!);
                if (context.mounted) Navigator.of(context).popUntil((r) => r.isFirst);
              },
            ),
          ],
        ],
      ),
    );
  }
}

class _DayChip extends StatelessWidget {
  final String label;
  final bool selected;
  final Color color;
  final VoidCallback onTap;
  const _DayChip({super.key, required this.label, required this.selected, required this.color, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        width: 40,
        height: 40,
        alignment: Alignment.center,
        decoration: BoxDecoration(color: selected ? color : context.colors.surface2, shape: BoxShape.circle),
        child: Text(
          label,
          style: TextStyle(fontWeight: FontWeight.w700, color: selected ? Colors.white : context.colors.muted),
        ),
      ),
    );
  }
}
