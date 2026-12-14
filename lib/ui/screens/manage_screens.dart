import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../models/models.dart';
import '../../state/app_state.dart';
import '../theme.dart';
import '../widgets/common.dart';
import '../widgets/emoji_picker.dart';
import 'habit_detail.dart';

class ReorderHabitsScreen extends StatelessWidget {
  const ReorderHabitsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    final habits = app.activeHabits;
    return Scaffold(
      appBar: AppBar(title: const Text('Reorder habits')),
      body: habits.isEmpty
          ? const Center(
              child: EmptyState(emoji: '🌱', title: 'No habits', message: 'Create a habit first.'),
            )
          : ReorderableListView.builder(
              padding: const EdgeInsets.all(16),
              itemCount: habits.length,
              onReorderItem: (from, to) {
                final list = [...habits];
                list.insert(to, list.removeAt(from));
                app.reorderHabits(list);
              },
              itemBuilder: (_, i) {
                final h = habits[i];
                return Padding(
                  key: ValueKey(h.id),
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Card(
                    child: ListTile(
                      leading: EmojiAvatar(emoji: h.emoji, color: Color(h.color), size: 40),
                      title: Text(h.name),
                      trailing: ReorderableDragStartListener(index: i, child: const Icon(Icons.drag_handle_rounded)),
                    ),
                  ),
                );
              },
            ),
    );
  }
}

class ArchivedHabitsScreen extends StatelessWidget {
  const ArchivedHabitsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    final habits = app.archivedHabits;
    return Scaffold(
      appBar: AppBar(title: const Text('Archived habits')),
      body: habits.isEmpty
          ? const Center(
              child: EmptyState(
                emoji: '🗃️',
                title: 'Nothing archived',
                message: 'Habits you archive keep their history and show up here.',
              ),
            )
          : ListView.separated(
              padding: const EdgeInsets.all(16),
              itemCount: habits.length,
              separatorBuilder: (_, _) => const SizedBox(height: 8),
              itemBuilder: (_, i) {
                final h = habits[i];
                return Card(
                  child: ListTile(
                    leading: EmojiAvatar(emoji: h.emoji, color: Color(h.color), size: 40),
                    title: Text(h.name),
                    subtitle: Text('Archived ${DateFormat('d MMM yyyy').format(h.archivedFrom!)}'),
                    onTap: () =>
                        Navigator.of(context).push(MaterialPageRoute(builder: (_) => HabitDetailScreen(habitId: h.id))),
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        TextButton(
                          key: Key('restore-${h.id}'),
                          onPressed: () async {
                            await app.restoreHabit(h);
                            if (context.mounted) showSnack(context, '${h.name} restored');
                          },
                          child: const Text('Restore'),
                        ),
                        IconButton(
                          icon: Icon(Icons.delete_outline_rounded, color: context.colors.miss),
                          onPressed: () async {
                            final ok = await confirmDialog(
                              context,
                              title: 'Delete “${h.name}” forever?',
                              message: 'Its history and all wallet credits and deductions it made are removed.',
                              confirm: 'Delete',
                              destructive: true,
                            );
                            if (ok) await app.deleteHabit(h);
                          },
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
    );
  }
}

class CategoriesScreen extends StatelessWidget {
  const CategoriesScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    final cats = app.data.categories;
    return Scaffold(
      appBar: AppBar(title: const Text('Spend categories')),
      floatingActionButton: FloatingActionButton(
        key: const Key('addCategory'),
        heroTag: 'fab-category',
        onPressed: () => _edit(context, app, null),
        child: const Icon(Icons.add_rounded),
      ),
      body: ListView.separated(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 96),
        itemCount: cats.length,
        separatorBuilder: (_, _) => const SizedBox(height: 8),
        itemBuilder: (_, i) {
          final c = cats[i];
          final count = app.data.spends.where((s) => s.categoryId == c.id).length;
          return Card(
            child: ListTile(
              leading: EmojiAvatar(emoji: c.emoji, color: Color(c.color), size: 40),
              title: Text(c.name),
              subtitle: Text('$count ${count == 1 ? 'spend' : 'spends'}'),
              trailing: const Icon(Icons.edit_outlined),
              onTap: () => _edit(context, app, c),
            ),
          );
        },
      ),
    );
  }

  Future<void> _edit(BuildContext context, AppState app, SpendCategory? c) async {
    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (_) => ChangeNotifierProvider.value(
        value: app,
        child: _CategorySheet(category: c),
      ),
    );
  }
}

class _CategorySheet extends StatefulWidget {
  final SpendCategory? category;
  const _CategorySheet({this.category});

  @override
  State<_CategorySheet> createState() => _CategorySheetState();
}

class _CategorySheetState extends State<_CategorySheet> {
  late final _name = TextEditingController(text: widget.category?.name ?? '');
  late String _emoji = widget.category?.emoji ?? '🏷️';
  late int _color = widget.category?.color ?? categoryPalette.first;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    final c = widget.category;
    return Padding(
      padding: EdgeInsets.fromLTRB(20, 0, 20, 24 + MediaQuery.of(context).viewInsets.bottom),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(c == null ? 'New category' : 'Edit category', style: context.text.titleLarge),
          const SizedBox(height: 18),
          Row(
            children: [
              GestureDetector(
                onTap: () async {
                  final e = await pickEmoji(context, current: _emoji);
                  if (e != null) setState(() => _emoji = e);
                },
                child: EmojiAvatar(emoji: _emoji, color: Color(_color), size: 54),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: TextField(
                  key: const Key('categoryName'),
                  controller: _name,
                  autofocus: c == null,
                  textCapitalization: TextCapitalization.words,
                  decoration: const InputDecoration(hintText: 'Category name'),
                ),
              ),
            ],
          ),
          const SizedBox(height: 18),
          ColorPickerRow(selected: _color, palette: categoryPalette, onChanged: (v) => setState(() => _color = v)),
          const SizedBox(height: 22),
          FilledButton(
            key: const Key('saveCategory'),
            onPressed: () async {
              if (_name.text.trim().isEmpty) return;
              if (c == null) {
                await app.addCategory(_name.text, _emoji, _color);
              } else {
                await app.updateCategory(c, _name.text, _emoji, _color);
              }
              if (context.mounted) Navigator.pop(context);
            },
            child: const Text('Save'),
          ),
          if (c != null && app.data.categories.length > 1) ...[
            const SizedBox(height: 8),
            TextButton.icon(
              style: TextButton.styleFrom(foregroundColor: context.colors.miss),
              icon: const Icon(Icons.delete_outline_rounded),
              label: const Text('Delete category'),
              onPressed: () async {
                final others = app.data.categories.where((x) => x.id != c.id).toList();
                final moveTo = others.firstWhere((x) => x.id == 'other', orElse: () => others.first);
                final ok = await confirmDialog(
                  context,
                  title: 'Delete “${c.name}”?',
                  message: 'Its spends will move to “${moveTo.name}”.',
                  confirm: 'Delete',
                  destructive: true,
                );
                if (!ok) return;
                await app.deleteCategory(c, moveTo);
                if (context.mounted) Navigator.pop(context);
              },
            ),
          ],
        ],
      ),
    );
  }
}
