import 'package:material_ui/material_ui.dart';

import '../theme.dart';

const emojiGroups = <String, List<String>>{
  'Health': [
    '💧',
    '🏃',
    '🏋️',
    '🧘',
    '🚴',
    '🏊',
    '🚶',
    '🤸',
    '🧗',
    '⚽',
    '🏸',
    '🎾',
    '🥗',
    '🍎',
    '🥦',
    '🥑',
    '😴',
    '🛌',
    '💊',
    '🦷',
    '🧴',
    '🚿',
    '❤️',
    '🫀',
    '🧠',
    '🌞',
    '🥛',
    '🍵',
    '⚖️',
    '🩺',
  ],
  'Mind': [
    '📚',
    '📖',
    '✍️',
    '📝',
    '🧠',
    '🎯',
    '🧩',
    '♟️',
    '🎓',
    '🗣️',
    '🌍',
    '💡',
    '🔬',
    '🧪',
    '🧑‍💻',
    '💻',
    '🎨',
    '🎸',
    '🎹',
    '🎤',
    '📷',
    '🙏',
    '🕉️',
    '☮️',
    '🌱',
    '🪴',
    '🌸',
    '🕯️',
    '📿',
    '🤔',
  ],
  'Life': [
    '🧹',
    '🧺',
    '🛏️',
    '🍳',
    '🥘',
    '🛒',
    '💰',
    '💵',
    '📈',
    '🗂️',
    '📅',
    '⏰',
    '📞',
    '💌',
    '👨‍👩‍👧',
    '🐶',
    '🐱',
    '🚗',
    '🏠',
    '🧾',
    '🔧',
    '🪥',
    '👔',
    '🎁',
    '🤝',
    '😊',
    '🌅',
    '🌙',
    '⭐',
    '🔥',
  ],
  'Quit': [
    '🚭',
    '🚫',
    '📵',
    '🍺',
    '🍷',
    '🥤',
    '🍔',
    '🍟',
    '🍫',
    '🍬',
    '🎮',
    '📺',
    '📱',
    '💸',
    '🛍️',
    '😤',
    '☕',
    '🌶️',
    '🧂',
    '🍕',
  ],
  'Other': [
    '✅',
    '⚡',
    '💪',
    '🏆',
    '🥇',
    '🎉',
    '🚀',
    '🌈',
    '💎',
    '🧭',
    '🗺️',
    '✈️',
    '🏕️',
    '⛰️',
    '🌊',
    '🍀',
    '🦋',
    '🐝',
    '🌻',
    '🍉',
    '🎈',
    '🪙',
    '🎬',
    '🚕',
    '🍔',
    '🛍️',
    '☕',
    '💡',
    '🎮',
    '📱',
  ],
};

/// Shows a bottom sheet to pick an emoji. Also lets the user type any emoji.
Future<String?> pickEmoji(BuildContext context, {String? current}) {
  return showModalBottomSheet<String>(
    context: context,
    isScrollControlled: true,
    builder: (ctx) => _EmojiSheet(current: current),
  );
}

class _EmojiSheet extends StatefulWidget {
  final String? current;
  const _EmojiSheet({this.current});

  @override
  State<_EmojiSheet> createState() => _EmojiSheetState();
}

class _EmojiSheetState extends State<_EmojiSheet> {
  final _custom = TextEditingController();

  @override
  void dispose() {
    _custom.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final groups = emojiGroups.entries.toList();
    return DefaultTabController(
      length: groups.length,
      child: SizedBox(
        height: MediaQuery.of(context).size.height * 0.62 + MediaQuery.of(context).viewInsets.bottom,
        child: Padding(
          padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
                child: Row(
                  children: [Expanded(child: Text('Choose an icon', style: context.text.titleLarge))],
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 4, 20, 4),
                child: TextField(
                  key: const Key('customEmoji'),
                  controller: _custom,
                  decoration: InputDecoration(
                    hintText: 'Or type any emoji here',
                    prefixIcon: const Icon(Icons.emoji_emotions_outlined),
                    suffixIcon: IconButton(
                      icon: const Icon(Icons.check_rounded),
                      onPressed: () {
                        final v = _custom.text.trim();
                        if (v.isNotEmpty) Navigator.pop(context, v.characters.first);
                      },
                    ),
                  ),
                  onSubmitted: (v) {
                    if (v.trim().isNotEmpty) Navigator.pop(context, v.trim().characters.first);
                  },
                ),
              ),
              TabBar(
                isScrollable: true,
                tabAlignment: TabAlignment.start,
                dividerColor: Colors.transparent,
                tabs: [for (final g in groups) Tab(text: g.key)],
              ),
              Expanded(
                child: TabBarView(
                  children: [
                    for (final g in groups)
                      GridView.builder(
                        padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
                        gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                          maxCrossAxisExtent: 56,
                          mainAxisSpacing: 6,
                          crossAxisSpacing: 6,
                        ),
                        itemCount: g.value.length,
                        itemBuilder: (_, i) {
                          final e = g.value[i];
                          final sel = e == widget.current;
                          return InkWell(
                            borderRadius: BorderRadius.circular(14),
                            onTap: () => Navigator.pop(context, e),
                            child: Container(
                              alignment: Alignment.center,
                              decoration: BoxDecoration(
                                color: sel ? accent.withValues(alpha: 0.2) : context.colors.surface2,
                                borderRadius: BorderRadius.circular(14),
                              ),
                              child: Text(e, style: const TextStyle(fontSize: 26)),
                            ),
                          );
                        },
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
