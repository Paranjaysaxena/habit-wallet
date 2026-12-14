import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:http/http.dart' as http;

/// Something that can keep one copy of the app data in the cloud.
abstract class CloudBackup {
  /// Asks the user to pick an account and grant access. Returns the account email.
  Future<String?> connect();
  Future<void> disconnect();
  Future<void> upload(String json);

  /// Returns the stored backup, or null if there is none.
  Future<String?> download();
}

class CloudBackupException implements Exception {
  final String message;
  CloudBackupException(this.message);
  @override
  String toString() => message;
}

/// Stores `Habit Wallet/habit_wallet_backup.json` in the user's Google Drive.
///
/// Uses the `drive.file` scope: the app can only see files it created itself,
/// never the rest of the user's Drive. Only an Android OAuth client (package
/// name + signing SHA-1) is needed in Google Cloud; no client id lives in code.
class GoogleDriveBackup implements CloudBackup {
  static const scopes = ['https://www.googleapis.com/auth/drive.file'];
  static const folderName = 'Habit Wallet';
  static const fileName = 'habit_wallet_backup.json';
  static const _api = 'https://www.googleapis.com/drive/v3';
  static const _upload = 'https://www.googleapis.com/upload/drive/v3';

  final http.Client _http;
  bool _initialized = false;
  String? _fileId;

  GoogleDriveBackup({http.Client? client}) : _http = client ?? http.Client();

  Future<void> _init() async {
    if (_initialized) return;
    await GoogleSignIn.instance.initialize();
    _initialized = true;
  }

  Future<String> _token({bool interactive = false}) async {
    await _init();
    final client = GoogleSignIn.instance.authorizationClient;
    GoogleSignInClientAuthorization? auth = await client.authorizationForScopes(scopes);
    if (auth == null && interactive) {
      auth = await client.authorizeScopes(scopes);
    }
    if (auth == null) {
      throw CloudBackupException('Google Drive access expired. Open Settings and tap “Connect Google Drive” again.');
    }
    return auth.accessToken;
  }

  /// Sends a request, refreshing the token once if Google says it is stale.
  Future<http.Response> _send(
    Future<http.Response> Function(Map<String, String> headers) request, {
    bool interactive = false,
  }) async {
    var token = await _token(interactive: interactive);
    var res = await request({'Authorization': 'Bearer $token'});
    if (res.statusCode == 401) {
      await GoogleSignIn.instance.authorizationClient.clearAuthorizationToken(accessToken: token);
      token = await _token(interactive: interactive);
      res = await request({'Authorization': 'Bearer $token'});
    }
    if (res.statusCode >= 300) {
      debugPrint('Drive error ${res.statusCode}: ${res.body}');
      throw CloudBackupException('Google Drive returned an error (${res.statusCode}).');
    }
    return res;
  }

  Future<List<dynamic>> _search(String q) async {
    final uri = Uri.parse('$_api/files').replace(
      queryParameters: {
        'q': q,
        'spaces': 'drive',
        'fields': 'files(id,name,modifiedTime)',
        'orderBy': 'modifiedTime desc',
      },
    );
    final res = await _send((h) => _http.get(uri, headers: h));
    return (jsonDecode(res.body)['files'] as List?) ?? const [];
  }

  Future<String?> _findFile() async {
    if (_fileId != null) return _fileId;
    final files = await _search("name = '$fileName' and trashed = false");
    if (files.isNotEmpty) _fileId = files.first['id'] as String;
    return _fileId;
  }

  Future<String> _folderId() async {
    final found = await _search(
      "name = '$folderName' and mimeType = 'application/vnd.google-apps.folder' and trashed = false",
    );
    if (found.isNotEmpty) return found.first['id'] as String;
    final res = await _send(
      (h) => _http.post(
        Uri.parse('$_api/files?fields=id'),
        headers: {...h, 'Content-Type': 'application/json'},
        body: jsonEncode({'name': folderName, 'mimeType': 'application/vnd.google-apps.folder'}),
      ),
    );
    return jsonDecode(res.body)['id'] as String;
  }

  @override
  Future<String?> connect() async {
    await _token(interactive: true);
    final res = await _send((h) => _http.get(Uri.parse('$_api/about?fields=user(emailAddress)'), headers: h));
    return (jsonDecode(res.body)['user']?['emailAddress']) as String?;
  }

  @override
  Future<void> disconnect() async {
    await _init();
    _fileId = null;
    try {
      await GoogleSignIn.instance.disconnect();
    } catch (_) {
      // Already disconnected.
    }
  }

  @override
  Future<void> upload(String json) async {
    final existing = await _findFile();
    if (existing != null) {
      try {
        await _send(
          (h) => _http.patch(
            Uri.parse('$_upload/files/$existing?uploadType=media'),
            headers: {...h, 'Content-Type': 'application/json'},
            body: utf8.encode(json),
          ),
        );
        return;
      } on CloudBackupException {
        _fileId = null; // file may have been deleted; recreate below
      }
    }
    final folder = await _folderId();
    const boundary = 'habit_wallet_boundary_7f3a';
    final meta = jsonEncode({
      'name': fileName,
      'parents': [folder],
      'mimeType': 'application/json',
    });
    final body =
        '--$boundary\r\nContent-Type: application/json; charset=UTF-8\r\n\r\n$meta\r\n'
        '--$boundary\r\nContent-Type: application/json\r\n\r\n$json\r\n--$boundary--';
    final res = await _send(
      (h) => _http.post(
        Uri.parse('$_upload/files?uploadType=multipart&fields=id'),
        headers: {...h, 'Content-Type': 'multipart/related; boundary=$boundary'},
        body: utf8.encode(body),
      ),
    );
    _fileId = jsonDecode(res.body)['id'] as String;
  }

  @override
  Future<String?> download() async {
    final id = await _findFile();
    if (id == null) return null;
    final res = await _send((h) => _http.get(Uri.parse('$_api/files/$id?alt=media'), headers: h));
    return utf8.decode(res.bodyBytes);
  }
}
