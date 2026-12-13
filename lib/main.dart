import 'package:flutter/foundation.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import 'config.dart';
import 'data/storage_factory.dart';
import 'models/models.dart';
import 'services/drive_backup.dart';
import 'services/reminders.dart';
import 'state/app_state.dart';
import 'ui/screens/home_shell.dart';
import 'ui/theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await initializeDateFormatting();
  final state = AppState(
    storage: createStorage(),
    cloud: (kIsWeb || !kDriveEnabled) ? null : GoogleDriveBackup(),
    reminders: kIsWeb ? NoopReminders() : LocalReminders(),
  );
  await state.load();
  runApp(HabitWalletApp(state: state));
}

class HabitWalletApp extends StatefulWidget {
  final AppState state;
  const HabitWalletApp({super.key, required this.state});

  @override
  State<HabitWalletApp> createState() => _HabitWalletAppState();
}

class _HabitWalletAppState extends State<HabitWalletApp> with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState s) {
    if (s == AppLifecycleState.paused || s == AppLifecycleState.hidden) {
      widget.state.flushBackup();
    } else if (s == AppLifecycleState.resumed) {
      // Day may have changed while in background: refresh balances.
      widget.state.refresh();
    }
  }

  @override
  Widget build(BuildContext context) {
    return ChangeNotifierProvider.value(
      value: widget.state,
      child: Selector<AppState, ThemePref>(
        selector: (_, s) => s.settings.theme,
        builder: (context, pref, _) => MaterialApp(
          title: 'Habit Wallet',
          debugShowCheckedModeBanner: false,
          theme: buildTheme(Brightness.light),
          darkTheme: buildTheme(Brightness.dark),
          themeMode: switch (pref) {
            ThemePref.system => ThemeMode.system,
            ThemePref.light => ThemeMode.light,
            ThemePref.dark => ThemeMode.dark,
          },
          home: const HomeShell(),
        ),
      ),
    );
  }
}
