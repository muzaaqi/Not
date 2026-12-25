import 'package:flutter_secure_storage/flutter_secure_storage.dart';

abstract interface class TokenStorage {
  Future<String?> readToken();
  Future<void> writeToken(String token);
  Future<void> clearToken();
}

class SecureTokenStorage implements TokenStorage {
  SecureTokenStorage(this._secureStorage);

  static const String tokenKey = 'not_session_bearer_token';

  final FlutterSecureStorage _secureStorage;

  @override
  Future<String?> readToken() async {
    final stored = await _secureStorage.read(key: tokenKey);
    if (stored == null || stored.trim().isEmpty) {
      return null;
    }
    return stored.trim();
  }

  @override
  Future<void> writeToken(String token) async {
    final trimmed = token.trim();
    if (trimmed.isEmpty) {
      throw ArgumentError.value(token, 'token', 'Bearer token cannot be empty');
    }
    await _secureStorage.write(key: tokenKey, value: trimmed);
  }

  @override
  Future<void> clearToken() {
    return _secureStorage.delete(key: tokenKey);
  }
}
