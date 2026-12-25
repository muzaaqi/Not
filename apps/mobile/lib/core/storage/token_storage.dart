import 'package:flutter_secure_storage/flutter_secure_storage.dart';

abstract interface class TokenStorage {
  Future<String?> readToken();
  Future<void> writeToken(String token);
  Future<void> clearToken();
  Future<String?> readCachedUserJson();
  Future<void> writeCachedUserJson(String userJson);
  Future<void> clearCachedUserJson();
}

class SecureTokenStorage implements TokenStorage {
  SecureTokenStorage(this._secureStorage);

  static const String tokenKey = 'not_session_bearer_token';
  static const String cachedUserKey = 'not_cached_auth_user';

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

  @override
  Future<String?> readCachedUserJson() async {
    final stored = await _secureStorage.read(key: cachedUserKey);
    if (stored == null || stored.trim().isEmpty) {
      return null;
    }
    return stored.trim();
  }

  @override
  Future<void> writeCachedUserJson(String userJson) async {
    final trimmed = userJson.trim();
    if (trimmed.isEmpty) {
      throw ArgumentError.value(
        userJson,
        'userJson',
        'Cached user JSON cannot be empty',
      );
    }
    await _secureStorage.write(key: cachedUserKey, value: trimmed);
  }

  @override
  Future<void> clearCachedUserJson() {
    return _secureStorage.delete(key: cachedUserKey);
  }
}
