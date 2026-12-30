import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';

class Store {
  static const _secure = FlutterSecureStorage();

  static const _tokenKey = 'gh_token';

  static Future<String?> readToken() async {
    try {
      return await _secure.read(key: _tokenKey);
    } catch (_) {
      return null;
    }
  }

  static Future<void> writeToken(String token) async {
    await _secure.write(key: _tokenKey, value: token);
  }

  static Future<void> clearToken() async {
    try {
      await _secure.delete(key: _tokenKey);
    } catch (_) {}
  }

  static Future<String?> readSecret(String key) => _secure.read(key: key);
  static Future<void> writeSecret(String key, String value) =>
      _secure.write(key: key, value: value);

  static Future<String?> readPref(String key) async {
    final p = await SharedPreferences.getInstance();
    return p.getString(key);
  }

  static Future<void> writePref(String key, String value) async {
    final p = await SharedPreferences.getInstance();
    await p.setString(key, value);
  }
}
