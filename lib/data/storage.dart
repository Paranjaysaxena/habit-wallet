/// Persists the app's single JSON document.
abstract class Storage {
  Future<String?> read();
  Future<void> write(String json);
}

class MemoryStorage implements Storage {
  String? value;
  MemoryStorage([this.value]);
  @override
  Future<String?> read() async => value;
  @override
  Future<void> write(String json) async => value = json;
}
