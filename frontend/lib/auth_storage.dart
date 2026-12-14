import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// Wraps flutter_secure_storage for the auth token and phone number so
/// no other file talks to secure storage directly.
class AuthStorage {
  static const _storage = FlutterSecureStorage();
  static const _tokenKey = 'auth_token';
  static const _phoneKey = 'phone_number';

  // Used instead of secure storage when the woman turned "remember me" off:
  // she stays signed in until the app is closed, and is asked again next time.
  static String? _sessionOnlyToken;

  static Future<void> saveSession(
    String token,
    String phoneNumber, {
    bool remember = true,
  }) async {
    if (remember) {
      _sessionOnlyToken = null;
      await _storage.write(key: _tokenKey, value: token);
      await _storage.write(key: _phoneKey, value: phoneNumber);
    } else {
      _sessionOnlyToken = token;
      // Also forget any earlier remembered login on this device.
      await _storage.delete(key: _tokenKey);
      await _storage.delete(key: _phoneKey);
    }
  }

  static Future<String?> readToken() async =>
      _sessionOnlyToken ?? await _storage.read(key: _tokenKey);

  static Future<void> clearSession() async {
    _sessionOnlyToken = null;
    await _storage.delete(key: _tokenKey);
    await _storage.delete(key: _phoneKey);
  }
}
