import 'dart:convert';
import 'dart:io';

import 'package:path_provider/path_provider.dart';

import 'storage.dart';

Storage createStorage() => FileStorage();

/// Stores data in the app's private documents folder. Writes go to a temp
/// file first and are then renamed, so a crash never leaves a half-written
/// file. The previous version is kept as a `.bak` file.
class FileStorage implements Storage {
  final Future<Directory> Function() _dir;
  FileStorage({Future<Directory> Function()? dir}) : _dir = dir ?? getApplicationDocumentsDirectory;

  Future<File> _file() async => File('${(await _dir()).path}/habit_wallet.json');

  @override
  Future<String?> read() async {
    final f = await _file();
    for (final candidate in [f, File('${f.path}.bak')]) {
      if (await candidate.exists()) {
        final text = await candidate.readAsString();
        try {
          jsonDecode(text);
          return text;
        } catch (_) {
          // corrupt, try the backup
        }
      }
    }
    return null;
  }

  @override
  Future<void> write(String json) async {
    final f = await _file();
    final tmp = File('${f.path}.tmp');
    await tmp.writeAsString(json, flush: true);
    if (await f.exists()) {
      await f.copy('${f.path}.bak');
    }
    await tmp.rename(f.path);
  }
}
