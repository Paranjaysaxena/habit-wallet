import 'package:shared_preferences/shared_preferences.dart';

import 'storage.dart';

Storage createStorage() => PrefsStorage();

/// Browser storage, used only for the web preview build.
class PrefsStorage implements Storage {
  static const _key = 'habit_wallet_json';
  @override
  Future<String?> read() async => (await SharedPreferences.getInstance()).getString(_key);
  @override
  Future<void> write(String json) async => (await SharedPreferences.getInstance()).setString(_key, json);
}
