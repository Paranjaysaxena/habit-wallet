import 'dart:convert';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';

import '../../logic/currency.dart';
import '../../logic/dates.dart';
import '../../models/models.dart';
import '../../state/app_state.dart';
import '../theme.dart';
import '../widgets/common.dart';
import 'manage_screens.dart';

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    final s = app.settings;

    return SafeArea(
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 40),
        children: [
          Padding(
            padding: const EdgeInsets.only(left: 4, bottom: 4),
            child: Text('Settings', style: context.text.headlineMedium),
          ),
          const SectionTitle('Appearance'),
          Card(
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
                  child: Row(
                    children: [
                      const Icon(Icons.palette_outlined),
                      const SizedBox(width: 16),
                      const Text('Theme'),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Align(
                          alignment: Alignment.centerRight,
                          child: SegmentedButton<ThemePref>(
                            showSelectedIcon: false,
                            style: const ButtonStyle(visualDensity: VisualDensity.compact),
                            segments: const [
                              ButtonSegment(value: ThemePref.system, label: Text('Auto')),
                              ButtonSegment(value: ThemePref.light, label: Text('Light')),
                              ButtonSegment(value: ThemePref.dark, label: Text('Dark')),
                            ],
                            selected: {s.theme},
                            onSelectionChanged: (v) => app.setTheme(v.first),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const Divider(indent: 16, endIndent: 16),
                _SettingRow(
                  icon: Icons.payments_outlined,
                  title: 'Currency',
                  child: DropdownButtonHideUnderline(
                    child: DropdownButton<String>(
                      key: const Key('currencyDropdown'),
                      value: s.currencyCode,
                      isExpanded: true,
                      alignment: AlignmentDirectional.centerEnd,
                      borderRadius: BorderRadius.circular(14),
                      selectedItemBuilder: (_) => [
                        for (final c in currencies)
                          Align(
                            alignment: AlignmentDirectional.centerEnd,
                            child: Text(
                              c.code == 'COIN' || c.code == 'PTS' ? c.name : '${c.symbol.trim()}  ${c.code}',
                              style: const TextStyle(fontWeight: FontWeight.w600),
                            ),
                          ),
                      ],
                      items: [
                        for (final c in currencies)
                          DropdownMenuItem(value: c.code, child: Text('${c.symbol.trim()}  ${c.name}')),
                      ],
                      onChanged: (v) {
                        if (v != null) app.setCurrency(v);
                      },
                    ),
                  ),
                ),
                const Divider(indent: 16, endIndent: 16),
                _SettingRow(
                  icon: Icons.calendar_view_week_outlined,
                  title: 'Week starts on',
                  child: DropdownButtonHideUnderline(
                    child: DropdownButton<int>(
                      value: s.weekStart,
                      isExpanded: true,
                      alignment: AlignmentDirectional.centerEnd,
                      selectedItemBuilder: (_) => [
                        for (final d in ['Monday', 'Sunday', 'Saturday'])
                          Align(
                            alignment: AlignmentDirectional.centerEnd,
                            child: Text(d, style: const TextStyle(fontWeight: FontWeight.w600)),
                          ),
                      ],
                      borderRadius: BorderRadius.circular(14),
                      items: const [
                        DropdownMenuItem(value: 1, child: Text('Monday')),
                        DropdownMenuItem(value: 7, child: Text('Sunday')),
                        DropdownMenuItem(value: 6, child: Text('Saturday')),
                      ],
                      onChanged: (v) {
                        if (v != null) app.setWeekStart(v);
                      },
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SectionTitle('Habits & wallet'),
          Card(
            child: Column(
              children: [
                ListTile(
                  leading: const Icon(Icons.swap_vert_rounded),
                  title: const Text('Reorder habits'),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: () => _push(context, const ReorderHabitsScreen()),
                ),
                const Divider(indent: 16, endIndent: 16),
                ListTile(
                  key: const Key('archivedHabits'),
                  leading: const Icon(Icons.archive_outlined),
                  title: const Text('Archived habits'),
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text('${app.archivedHabits.length}', style: TextStyle(color: context.colors.muted)),
                      const Icon(Icons.chevron_right_rounded),
                    ],
                  ),
                  onTap: () => _push(context, const ArchivedHabitsScreen()),
                ),
                const Divider(indent: 16, endIndent: 16),
                ListTile(
                  key: const Key('manageCategories'),
                  leading: const Icon(Icons.category_outlined),
                  title: const Text('Spend categories'),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: () => _push(context, const CategoriesScreen()),
                ),
                const Divider(indent: 16, endIndent: 16),
                ListTile(
                  key: const Key('startingBalance'),
                  leading: const Icon(Icons.savings_outlined),
                  title: const Text('Starting balance'),
                  trailing: Text(
                    formatMoney(s.startingBalance, app.currency),
                    style: context.text.titleSmall?.copyWith(color: accent),
                  ),
                  onTap: () => _editStartingBalance(context, app),
                ),
              ],
            ),
          ),
          const SectionTitle('Backup'),
          if (app.cloud != null) ...[
            const _DriveCard(),
            const SizedBox(height: 12),
          ],
          Card(
            child: Column(
              children: [
                ListTile(
                  leading: const Icon(Icons.ios_share_rounded),
                  title: const Text('Export backup file'),
                  subtitle: const Text('Save or share a copy of all your data'),
                  onTap: () => _export(context, app),
                ),
                const Divider(indent: 16, endIndent: 16),
                ListTile(
                  leading: const Icon(Icons.file_open_outlined),
                  title: const Text('Import backup file'),
                  subtitle: const Text('Replace data on this phone with a backup'),
                  onTap: () => _import(context, app),
                ),
              ],
            ),
          ),
          const SizedBox(height: 28),
          Center(
            child: Text(
              app.cloud == null
                  ? 'Habit Wallet · all cash is virtual 🪙\nYour data is stored only on this phone. Use Export to keep a copy.'
                  : 'Habit Wallet · all cash is virtual 🪙\nYour data lives on this phone, with a copy in your Google Drive if you connect it.',
              textAlign: TextAlign.center,
              style: context.text.bodySmall?.copyWith(color: context.colors.muted),
            ),
          ),
        ],
      ),
    );
  }

  void _push(BuildContext context, Widget w) => Navigator.of(context).push(MaterialPageRoute(builder: (_) => w));

  Future<void> _editStartingBalance(BuildContext context, AppState app) async {
    final c = TextEditingController(text: app.settings.startingBalance.toStringAsFixed(0));
    final v = await showDialog<double>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Starting balance'),
        content: TextField(
          controller: c,
          autofocus: true,
          keyboardType: const TextInputType.numberWithOptions(decimal: true, signed: true),
          inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9.\-]'))],
          decoration: InputDecoration(prefixText: currencyFor(app.currency).symbol),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          TextButton(onPressed: () => Navigator.pop(ctx, double.tryParse(c.text) ?? 0), child: const Text('Save')),
        ],
      ),
    );
    if (v != null) await app.setStartingBalance(v);
  }

  Future<void> _export(BuildContext context, AppState app) async {
    final name = 'habit_wallet_${dayKey(app.today)}.json';
    final bytes = Uint8List.fromList(utf8.encode(app.exportJson()));
    try {
      await SharePlus.instance.share(
        ShareParams(
          files: [XFile.fromData(bytes, mimeType: 'application/json', name: name)],
          fileNameOverrides: [name],
          subject: 'Habit Wallet backup',
        ),
      );
    } catch (e) {
      if (context.mounted) showSnack(context, 'Could not export: $e');
    }
  }

  Future<void> _import(BuildContext context, AppState app) async {
    final files = await FilePicker.pickFiles(type: FileType.any);
    final bytes = files.isEmpty ? null : await files.single.readAsBytes();
    if (bytes == null || !context.mounted) return;
    final ok = await confirmDialog(
      context,
      title: 'Replace all data?',
      message: 'Everything on this phone will be replaced with the contents of this backup file.',
      confirm: 'Replace',
      destructive: true,
    );
    if (!ok) return;
    try {
      await app.importJson(utf8.decode(bytes));
      if (context.mounted) showSnack(context, 'Backup imported');
    } catch (e) {
      if (context.mounted) showSnack(context, 'That file isn’t a valid Habit Wallet backup.');
    }
  }
}

class _DriveCard extends StatelessWidget {
  const _DriveCard();

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    final s = app.settings;
    final busy = app.syncState == SyncState.working;

    if (app.cloud == null) {
      return Card(
        child: ListTile(
          leading: const Text('☁️', style: TextStyle(fontSize: 22)),
          title: const Text('Google Drive backup'),
          subtitle: Text('Available in the Android app', style: TextStyle(color: context.colors.muted)),
        ),
      );
    }

    if (!s.driveConnected) {
      return Card(
        child: Padding(
          padding: const EdgeInsets.all(18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Text('☁️', style: TextStyle(fontSize: 26)),
                  const SizedBox(width: 12),
                  Expanded(child: Text('Google Drive backup', style: context.text.titleMedium)),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                'Keep a copy of your data in a “Habit Wallet” folder in your Drive. '
                'It updates automatically after changes. The app can only see files it creates.',
                style: context.text.bodySmall?.copyWith(color: context.colors.muted),
              ),
              if (app.syncState == SyncState.error && app.syncMessage != null) ...[
                const SizedBox(height: 10),
                Text(app.syncMessage!, style: context.text.bodySmall?.copyWith(color: context.colors.miss)),
              ],
              const SizedBox(height: 14),
              FilledButton.icon(
                key: const Key('connectDrive'),
                onPressed: busy ? null : () => _connect(context, app),
                icon: busy
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                      )
                    : const Icon(Icons.add_to_drive_rounded),
                label: const Text('Connect Google Drive'),
              ),
            ],
          ),
        ),
      );
    }

    final last = s.lastDriveBackup;
    final status = switch (app.syncState) {
      SyncState.working => app.syncMessage ?? 'Working…',
      SyncState.error => app.syncMessage ?? 'Backup failed',
      _ => last == null ? 'Not backed up yet' : 'Last backup ${_ago(last, app.clock())}',
    };

    return Card(
      child: Column(
        children: [
          ListTile(
            leading: const Text('☁️', style: TextStyle(fontSize: 24)),
            title: Text(s.driveEmail ?? 'Google Drive'),
            subtitle: Text(
              status,
              style: TextStyle(color: app.syncState == SyncState.error ? context.colors.miss : context.colors.muted),
            ),
            trailing: busy
                ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))
                : Icon(Icons.check_circle_rounded, color: context.colors.earn),
          ),
          const Divider(indent: 16, endIndent: 16),
          SwitchListTile(
            secondary: const Icon(Icons.sync_rounded),
            title: const Text('Automatic backup'),
            subtitle: const Text('After changes and once a day'),
            value: s.driveAutoBackup,
            onChanged: (v) => app.setAutoBackup(v),
          ),
          const Divider(indent: 16, endIndent: 16),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
            child: Row(
              children: [
                Expanded(
                  child: FilledButton.icon(
                    key: const Key('backupNow'),
                    onPressed: busy
                        ? null
                        : () async {
                            final ok = await app.backupNow();
                            if (context.mounted)
                              showSnack(context, ok ? 'Backed up to Drive' : app.syncMessage ?? 'Failed');
                          },
                    icon: const Icon(Icons.cloud_upload_outlined),
                    label: const Text('Back up'),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: OutlinedButton.icon(
                    key: const Key('restoreDrive'),
                    onPressed: busy ? null : () => _restore(context, app),
                    icon: const Icon(Icons.cloud_download_outlined),
                    label: const Text('Restore'),
                  ),
                ),
              ],
            ),
          ),
          TextButton(
            onPressed: busy
                ? null
                : () async {
                    final ok = await confirmDialog(
                      context,
                      title: 'Disconnect Google Drive?',
                      message: 'Automatic backups stop. The backup file stays in your Drive.',
                      confirm: 'Disconnect',
                    );
                    if (ok) await app.disconnectDrive();
                  },
            child: Text('Disconnect', style: TextStyle(color: context.colors.muted)),
          ),
          const SizedBox(height: 4),
        ],
      ),
    );
  }

  static String _ago(DateTime t, DateTime now) {
    final d = now.difference(t);
    if (d.inMinutes < 1) return 'just now';
    if (d.inMinutes < 60) return '${d.inMinutes} min ago';
    if (d.inHours < 24) return '${d.inHours} h ago';
    return DateFormat('d MMM, HH:mm').format(t);
  }

  Future<void> _connect(BuildContext context, AppState app) async {
    final hasBackup = await app.connectDrive();
    if (!context.mounted) return;
    if (app.syncState == SyncState.error) {
      showSnack(context, app.syncMessage ?? 'Could not connect');
      return;
    }
    if (hasBackup) {
      final ok = await confirmDialog(
        context,
        title: 'Backup found',
        message: 'Your Drive already has a Habit Wallet backup. Restore it to this phone?',
        confirm: 'Restore',
      );
      if (ok) {
        await app.restoreFromDrive();
      } else {
        await app.backupNow();
      }
      if (context.mounted) showSnack(context, app.syncMessage ?? '');
    } else {
      showSnack(context, 'Google Drive connected');
    }
  }

  Future<void> _restore(BuildContext context, AppState app) async {
    final ok = await confirmDialog(
      context,
      title: 'Restore from Drive?',
      message: 'Data on this phone will be replaced with the copy in your Google Drive.',
      confirm: 'Restore',
      destructive: true,
    );
    if (!ok) return;
    final done = await app.restoreFromDrive();
    if (context.mounted) showSnack(context, done ? 'Restored from Drive' : app.syncMessage ?? 'Restore failed');
  }
}

class _SettingRow extends StatelessWidget {
  final IconData icon;
  final String title;
  final Widget child;
  const _SettingRow({required this.icon, required this.title, required this.child});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 12, 4),
      child: Row(
        children: [
          Icon(icon, color: context.colors.muted),
          const SizedBox(width: 16),
          Text(title, style: context.text.bodyLarge),
          const SizedBox(width: 16),
          Expanded(child: child),
        ],
      ),
    );
  }
}
