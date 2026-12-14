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

Future<void> openSpendEditor(BuildContext context, {Spend? spend}) {
  return showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    builder: (_) => SpendEditorSheet(spend: spend),
  );
}

class SpendEditorSheet extends StatefulWidget {
  final Spend? spend;
  const SpendEditorSheet({super.key, this.spend});

  @override
  State<SpendEditorSheet> createState() => _SpendEditorSheetState();
}

class _SpendEditorSheetState extends State<SpendEditorSheet> {
  late final TextEditingController _amount;
  late final TextEditingController _note;
  late String _category;
  late Day _date;
  String? _error;

  @override
  void initState() {
    super.initState();
    final app = context.read<AppState>();
    final s = widget.spend;
    _amount = TextEditingController(
      text: s == null ? '' : (s.amount == s.amount.roundToDouble() ? s.amount.toInt().toString() : '${s.amount}'),
    );
    _note = TextEditingController(text: s?.note ?? '');
    _category = s?.categoryId ?? app.data.categories.first.id;
    _date = s?.date ?? app.today;
  }

  @override
  void dispose() {
    _amount.dispose();
    _note.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final v = double.tryParse(_amount.text.replaceAll(',', '').trim()) ?? 0;
    if (v <= 0) {
      setState(() => _error = 'Enter an amount');
      return;
    }
    final app = context.read<AppState>();
    if (widget.spend == null) {
      await app.addSpend(amount: v, categoryId: _category, note: _note.text, date: _date);
    } else {
      await app.updateSpend(widget.spend!, amount: v, categoryId: _category, note: _note.text, date: _date);
    }
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    final cur = currencyFor(app.currency);
    final balance = app.wallet.balance + (widget.spend?.amount ?? 0);
    final v = double.tryParse(_amount.text.replaceAll(',', '').trim()) ?? 0;
    final after = balance - v;

    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(widget.spend == null ? 'Spend from wallet' : 'Edit spend', style: context.text.titleLarge),
            const SizedBox(height: 4),
            Text(
              'Log something you bought in real life. It comes out of your virtual cash.',
              style: context.text.bodySmall?.copyWith(color: context.colors.muted),
            ),
            const SizedBox(height: 18),
            TextField(
              key: const Key('spendAmount'),
              controller: _amount,
              autofocus: widget.spend == null,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]'))],
              style: context.text.headlineMedium,
              decoration: InputDecoration(
                prefixText: cur.symbol,
                prefixStyle: context.text.headlineMedium?.copyWith(color: context.colors.muted),
                hintText: '0',
                errorText: _error,
              ),
              onChanged: (_) => setState(() => _error = null),
            ),
            const SizedBox(height: 8),
            Text(
              'Balance after: ${formatMoney(after, app.currency)}',
              style: context.text.bodySmall?.copyWith(
                color: after < 0 ? context.colors.miss : context.colors.muted,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 18),
            Text(
              'CATEGORY',
              style: context.text.labelSmall?.copyWith(
                color: context.colors.muted,
                fontWeight: FontWeight.w700,
                letterSpacing: 0.8,
              ),
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final c in app.data.categories)
                  ChoiceChip(
                    key: Key('cat-${c.id}'),
                    label: Text('${c.emoji}  ${c.name}'),
                    selected: c.id == _category,
                    showCheckmark: false,
                    selectedColor: Color(c.color).withValues(alpha: 0.25),
                    side: BorderSide(color: c.id == _category ? Color(c.color) : context.colors.outline),
                    onSelected: (_) => setState(() => _category = c.id),
                  ),
              ],
            ),
            const SizedBox(height: 18),
            TextField(
              key: const Key('spendNote'),
              controller: _note,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(
                hintText: 'What was it? (optional)',
                prefixIcon: Icon(Icons.notes_rounded),
              ),
            ),
            const SizedBox(height: 12),
            Card(
              color: context.colors.surface2,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
              child: ListTile(
                leading: const Icon(Icons.event_rounded),
                title: Text(sameDay(_date, app.today) ? 'Today' : DateFormat('EEE, d MMM yyyy').format(_date)),
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: () async {
                  final t = app.today;
                  final p = await showDatePicker(
                    context: context,
                    initialDate: _date,
                    firstDate: DateTime(t.year - 3),
                    lastDate: DateTime(t.year, t.month, t.day),
                  );
                  if (p != null) setState(() => _date = dayOf(p));
                },
              ),
            ),
            const SizedBox(height: 20),
            FilledButton(
              key: const Key('saveSpend'),
              onPressed: _save,
              child: Text(widget.spend == null ? 'Spend' : 'Save'),
            ),
            if (widget.spend != null) ...[
              const SizedBox(height: 8),
              TextButton.icon(
                key: const Key('deleteSpend'),
                style: TextButton.styleFrom(foregroundColor: context.colors.miss),
                icon: const Icon(Icons.delete_outline_rounded),
                label: const Text('Delete'),
                onPressed: () async {
                  final ok = await confirmDialog(
                    context,
                    title: 'Delete this spend?',
                    message: 'The amount goes back into your wallet.',
                    confirm: 'Delete',
                    destructive: true,
                  );
                  if (!ok || !context.mounted) return;
                  await app.deleteSpend(widget.spend!);
                  if (context.mounted) Navigator.pop(context);
                },
              ),
            ],
          ],
        ),
      ),
    );
  }
}
