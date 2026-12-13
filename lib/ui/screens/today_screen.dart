import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../logic/currency.dart';
import '../../logic/dates.dart';
import '../../logic/ledger.dart';
import '../../logic/stats.dart';
import '../../models/models.dart';
import '../../state/app_state.dart';
import '../theme.dart';
import '../widgets/common.dart';
import 'habit_detail.dart';
import 'habit_editor.dart';

class TodayScreen extends StatefulWidget {
  final VoidCallback onOpenWallet;
  const TodayScreen({super.key, required this.onOpenWallet});

  @override
  State<TodayScreen> createState() => _TodayScreenState();
}

class _TodayScreenState extends State<TodayScreen> {
  Day? _selected;

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    final today = app.today;
    final selected = _selected ?? today;
    final habits = app.activeHabits;
    final scheduled = habits.where((h) => h.isScheduled(selected)).toList();
    final notScheduled = habits.length - scheduled.length;
    final isToday = sameDay(selected, today);

    return Scaffold(
      floatingActionButton: FloatingActionButton.extended(
        key: const Key('addHabit'),
        heroTag: 'fab-habit',
        onPressed: () => openHabitEditor(context),
        icon: const Icon(Icons.add_rounded),
        label: const Text('New habit', style: TextStyle(fontWeight: FontWeight.w700)),
      ),
      body: SafeArea(
        child: CustomScrollView(
          slivers: [
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 16, 16, 4),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            isToday
                                ? 'Today'
                                : sameDay(selected, addDays(today, -1))
                                    ? 'Yesterday'
                                    : DateFormat('EEEE').format(selected),
                            style: context.text.headlineMedium,
                          ),
                          Text(DateFormat('EEE, d MMMM').format(selected),
                              style: context.text.bodyMedium?.copyWith(color: context.colors.muted)),
                        ],
                      ),
                    ),
                    _WalletChip(onTap: widget.onOpenWallet),
                  ],
                ),
              ),
            ),
            SliverToBoxAdapter(
              child: _WeekStrip(
                selected: selected,
                today: today,
                weekStart: app.settings.weekStart,
                habits: habits,
                onSelect: (d) => setState(() => _selected = d),
              ),
            ),
            if (habits.isEmpty)
              SliverFillRemaining(
                hasScrollBody: false,
                child: Center(
                  child: EmptyState(
                    emoji: '🌱',
                    title: 'Start your first habit',
                    message: 'Give it an emoji and a cash reward. Do it to earn, skip it and you pay.',
                    action: FilledButton.icon(
                      onPressed: () => openHabitEditor(context),
                      icon: const Icon(Icons.add_rounded),
                      label: const Text('Create a habit'),
                    ),
                  ),
                ),
              )
            else ...[
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
                  child: _DaySummary(day: selected, habits: scheduled),
                ),
              ),
              if (scheduled.isEmpty)
                const SliverToBoxAdapter(
                  child: EmptyState(
                    emoji: '🏖️',
                    title: 'Nothing scheduled',
                    message: 'No habits are planned for this day. Enjoy it!',
                  ),
                ),
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 4),
                sliver: SliverList.separated(
                  itemCount: scheduled.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 10),
                  itemBuilder: (_, i) => HabitTile(habit: scheduled[i], day: selected),
                ),
              ),
              if (notScheduled > 0 && scheduled.isNotEmpty)
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.only(top: 14),
                    child: Text(
                      '$notScheduled more ${notScheduled == 1 ? 'habit is' : 'habits are'} not scheduled on this day',
                      textAlign: TextAlign.center,
                      style: context.text.bodySmall?.copyWith(color: context.colors.muted),
                    ),
                  ),
                ),
              const SliverToBoxAdapter(child: SizedBox(height: 96)),
            ],
          ],
        ),
      ),
    );
  }
}

class _WalletChip extends StatelessWidget {
  final VoidCallback onTap;
  const _WalletChip({required this.onTap});

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    final balance = app.wallet.balance;
    return Material(
      color: context.colors.surface2,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        key: const Key('walletChip'),
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text('👛', style: TextStyle(fontSize: 18)),
              const SizedBox(width: 8),
              Text(
                formatMoney(balance, app.currency),
                style: context.text.titleMedium?.copyWith(
                  fontWeight: FontWeight.w800,
                  color: balance < 0 ? context.colors.miss : null,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _WeekStrip extends StatelessWidget {
  final Day selected;
  final Day today;
  final int weekStart;
  final List<Habit> habits;
  final ValueChanged<Day> onSelect;

  const _WeekStrip({
    required this.selected,
    required this.today,
    required this.weekStart,
    required this.habits,
    required this.onSelect,
  });

  @override
  Widget build(BuildContext context) {
    final start = startOfWeek(selected, weekStart);
    final canNext = addDays(start, 7).isBefore(today) || sameDay(addDays(start, 7), today);
    return GestureDetector(
      onHorizontalDragEnd: (d) {
        final v = d.primaryVelocity ?? 0;
        if (v > 200) onSelect(addDays(selected, -7));
        if (v < -200 && canNext) {
          final n = addDays(selected, 7);
          onSelect(n.isAfter(today) ? today : n);
        }
      },
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 12, 12, 4),
        child: Row(
          children: [
            for (var i = 0; i < 7; i++)
              Expanded(
                child: Builder(builder: (context) {
                  final d = addDays(start, i);
                  final future = d.isAfter(today);
                  final isSel = sameDay(d, selected);
                  final p = dayProgress(habits, d);
                  return GestureDetector(
                    key: Key('day-${dayKey(d)}'),
                    onTap: future ? null : () => onSelect(d),
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 180),
                      margin: const EdgeInsets.symmetric(horizontal: 3),
                      padding: const EdgeInsets.symmetric(vertical: 10),
                      decoration: BoxDecoration(
                        color: isSel ? accent : Colors.transparent,
                        borderRadius: BorderRadius.circular(16),
                      ),
                      child: Opacity(
                        opacity: future ? 0.35 : 1,
                        child: Column(
                          children: [
                            Text(
                              weekdayShort[d.weekday - 1],
                              style: context.text.labelSmall?.copyWith(
                                color: isSel ? Colors.white70 : context.colors.muted,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            const SizedBox(height: 6),
                            ProgressRing(
                              size: 32,
                              stroke: 3,
                              value: future ? 0 : p.rate,
                              color: isSel ? Colors.white : accent,
                              track: isSel ? Colors.white24 : null,
                              child: Text(
                                '${d.day}',
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700,
                                  color: isSel ? Colors.white : null,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  );
                }),
              ),
          ],
        ),
      ),
    );
  }
}

class _DaySummary extends StatelessWidget {
  final Day day;
  final List<Habit> habits;
  const _DaySummary({required this.day, required this.habits});

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    final today = app.today;
    int done = 0;
    double earned = 0, atStake = 0, lost = 0;
    for (final h in habits) {
      final amt = h.ruleOn(day).amount;
      switch (statusOn(h, day, today)) {
        case DayStatus.done:
          done++;
          earned += amt;
        case DayStatus.pending:
          atStake += amt;
        case DayStatus.missed:
          lost += amt;
        default:
      }
    }
    final total = habits.length;
    final rate = total == 0 ? 0.0 : done / total;
    final allDone = total > 0 && done == total;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Row(
          children: [
            ProgressRing(
              value: rate,
              size: 64,
              stroke: 7,
              color: allDone ? context.colors.earn : accent,
              child: Text('${(rate * 100).round()}%',
                  style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14)),
            ),
            const SizedBox(width: 18),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    allDone ? 'All done! 🎉' : '$done of $total done',
                    style: context.text.titleMedium?.copyWith(fontWeight: FontWeight.w800),
                  ),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 12,
                    runSpacing: 4,
                    children: [
                      if (earned > 0 || (lost == 0 && atStake == 0))
                        _pill(context, '${formatMoney(earned, app.currency, signed: true)} earned', context.colors.earn),
                      if (atStake > 0) _pill(context, '${formatMoney(atStake, app.currency)} to earn', context.colors.muted),
                      if (lost > 0) _pill(context, '${formatMoney(-lost, app.currency)} lost', context.colors.miss),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _pill(BuildContext context, String text, Color color) =>
      Text(text, style: context.text.bodySmall?.copyWith(color: color, fontWeight: FontWeight.w700));
}

class HabitTile extends StatelessWidget {
  final Habit habit;
  final Day day;
  const HabitTile({super.key, required this.habit, required this.day});

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    final today = app.today;
    final status = statusOn(habit, day, today);
    final done = status == DayStatus.done;
    final color = Color(habit.color);
    final stats = habitStats(habit, today);
    final amount = habit.ruleOn(day).amount;
    final canToggle = status != DayStatus.future && status != DayStatus.notScheduled;

    return AnimatedContainer(
      duration: const Duration(milliseconds: 200),
      decoration: BoxDecoration(
        color: done ? color.withValues(alpha: 0.12) : Theme.of(context).cardTheme.color,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: done ? color.withValues(alpha: 0.5) : context.colors.outline,
        ),
      ),
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          key: Key('habit-${habit.id}'),
          borderRadius: BorderRadius.circular(20),
          onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => HabitDetailScreen(habitId: habit.id))),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 12, 12, 12),
            child: Row(
              children: [
                EmojiAvatar(emoji: habit.emoji, color: color),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        habit.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: context.text.titleMedium?.copyWith(fontWeight: FontWeight.w700),
                      ),
                      const SizedBox(height: 4),
                      Row(
                        children: [
                          if (stats.currentStreak > 0) ...[
                            Text('🔥 ${stats.currentStreak}',
                                style: context.text.bodySmall?.copyWith(fontWeight: FontWeight.w700)),
                            const SizedBox(width: 10),
                          ],
                          if (amount > 0)
                            Text(
                              switch (status) {
                                DayStatus.done => formatMoney(amount, app.currency, signed: true),
                                DayStatus.missed => formatMoney(-amount, app.currency),
                                _ => '${formatMoney(amount, app.currency)} at stake',
                              },
                              style: context.text.bodySmall?.copyWith(
                                fontWeight: FontWeight.w700,
                                color: switch (status) {
                                  DayStatus.done => context.colors.earn,
                                  DayStatus.missed => context.colors.miss,
                                  _ => context.colors.muted,
                                },
                              ),
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
                _CheckButton(
                  key: Key('check-${habit.id}'),
                  done: done,
                  missed: status == DayStatus.missed,
                  color: color,
                  enabled: canToggle,
                  onTap: () async {
                    HapticFeedback.lightImpact();
                    await app.toggleDone(habit, day);
                  },
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _CheckButton extends StatelessWidget {
  final bool done;
  final bool missed;
  final bool enabled;
  final Color color;
  final VoidCallback onTap;
  const _CheckButton({
    super.key,
    required this.done,
    required this.missed,
    required this.color,
    required this.enabled,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: enabled ? onTap : null,
      behavior: HitTestBehavior.opaque,
      child: Padding(
        padding: const EdgeInsets.all(4),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          curve: Curves.easeOutBack,
          width: 40,
          height: 40,
          decoration: BoxDecoration(
            color: done ? color : Colors.transparent,
            shape: BoxShape.circle,
            border: Border.all(
              color: done ? color : (missed ? context.colors.miss.withValues(alpha: 0.6) : context.colors.muted.withValues(alpha: 0.5)),
              width: 2,
            ),
          ),
          child: AnimatedSwitcher(
            duration: const Duration(milliseconds: 150),
            child: done
                ? const Icon(Icons.check_rounded, key: ValueKey('d'), color: Colors.white, size: 24)
                : missed
                    ? Icon(Icons.close_rounded, key: const ValueKey('m'), color: context.colors.miss, size: 20)
                    : const SizedBox(key: ValueKey('n')),
          ),
        ),
      ),
    );
  }
}
