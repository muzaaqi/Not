import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:path_provider/path_provider.dart';
import 'package:flutter/foundation.dart';
import 'package:google_sign_in/google_sign_in.dart';

import '../../../core/api/api_error.dart';
import '../../../core/database/app_database.dart';
import '../../../core/storage/token_storage.dart';
import '../../../core/strings/app_strings.dart';
import '../../../core/sync/sync_engine.dart';
import 'auth_models.dart';

abstract interface class GoogleIdTokenProvider {
  Future<String?> getIdToken();
  Future<void> signOut();
}

class NativeGoogleIdTokenProvider implements GoogleIdTokenProvider {
  NativeGoogleIdTokenProvider({this.serverClientId});

  final String? serverClientId;
  bool _initialized = false;

  Future<void> _ensureInitialized() async {
    if (_initialized) {
      return;
    }
    await GoogleSignIn.instance.initialize(serverClientId: serverClientId);
    _initialized = true;
  }

  @override
  Future<String?> getIdToken() async {
    await _ensureInitialized();
    try {
      final account = await GoogleSignIn.instance.authenticate();
      return account.authentication.idToken;
    } on GoogleSignInException catch (error) {
      if (kDebugMode) {
        debugPrint(
          'GoogleSignInException code=${error.code} description=${error.description}',
        );
      }
      if (error.code == GoogleSignInExceptionCode.canceled) {
        throw StateError(AppStrings.signInCancelled);
      }
      rethrow;
    }
  }

  @override
  Future<void> signOut() async {
    await _ensureInitialized();
    await GoogleSignIn.instance.signOut();
  }
}

class AuthRepository {
  AuthRepository({
    required this.dio,
    required this.tokenStorage,
    required this.database,
    required this.googleIdTokenProvider,
    this.syncEngine,
  });

  final Dio dio;
  final TokenStorage tokenStorage;
  final AppDatabase database;
  final GoogleIdTokenProvider googleIdTokenProvider;
  final SyncEngine? syncEngine;

  Future<AuthUser> signInWithGoogle() async {
    final idToken = await googleIdTokenProvider.getIdToken();
    if (idToken == null || idToken.trim().isEmpty) {
      throw StateError(AppStrings.signInCancelled);
    }

    try {
      final response = await dio.post<Map<String, Object?>>(
        '/api/auth/sign-in/social',
        data: {
          'provider': 'google',
          'idToken': {'token': idToken},
        },
      );
      final data = response.data ?? const <String, Object?>{};
      final userMap = data['user'];
      if (userMap is! Map<Object?, Object?>) {
        throw StateError(AppStrings.signInFailed);
      }
      final parsedUser = _parseUser(userMap);
      final token =
          response.headers.value('set-auth-token')?.trim() ??
          (data['token'] is String ? (data['token'] as String).trim() : null);
      if (token == null || token.isEmpty) {
        throw StateError(AppStrings.signInFailed);
      }
      await tokenStorage.writeToken(token);
      await _persistCachedUser(parsedUser);
      return parsedUser;
    } on DioException catch (error) {
      throw ApiError.fromDioException(error);
    }
  }

  Future<AuthState> restoreSession() async {
    final storedToken = await tokenStorage.readToken();
    if (storedToken == null) {
      await clearLocalSession();
      return const AuthState.unauthenticated();
    }
    try {
      final response = await dio.get<Map<String, Object?>>(
        '/api/auth/get-session',
        options: Options(headers: {'Authorization': 'Bearer $storedToken'}),
      );
      final data = response.data;
      final userMap = data?['user'];
      if (userMap is! Map<Object?, Object?>) {
        await clearLocalSession();
        return const AuthState.unauthenticated();
      }
      final remoteUser = _parseUser(userMap);
      final cachedUser = await _readCachedUser();
      if (cachedUser != null && cachedUser.id != remoteUser.id) {
        await database.clearAllUserData();
      }
      await _persistCachedUser(remoteUser);
      return AuthState.authenticated(remoteUser);
    } on DioException catch (error) {
      final mapped = ApiError.fromDioException(error);
      if (mapped is NetworkError) {
        final cachedUser = await _readCachedUser();
        return AuthState.authenticated(
          cachedUser ??
              const AuthUser(id: 'offline', email: '', name: 'Offline user'),
          isOfflineSession: true,
        );
      }
      if (mapped is UnauthorizedError) {
        await clearLocalSession();
        return const AuthState.unauthenticated();
      }
      throw mapped;
    }
  }

  Future<void> signOut() async {
    final token = await tokenStorage.readToken();
    try {
      if (token != null) {
        await dio.post<Object?>(
          '/api/auth/sign-out',
          options: Options(headers: {'Authorization': 'Bearer $token'}),
        );
      }
    } on DioException {
      await clearLocalSession();
      try {
        await googleIdTokenProvider.signOut();
      } on Object {
        return;
      }
      return;
    }
    try {
      await googleIdTokenProvider.signOut();
    } on Object {
      await clearLocalSession();
      return;
    }
    await clearLocalSession();
  }

  Future<void> clearLocalSession() async {
    syncEngine?.resetForSignOut();
    await tokenStorage.clearToken();
    await tokenStorage.clearCachedUserJson();
    await database.clearAllUserData();
    try {
      final directory = await getApplicationDocumentsDirectory();
      final entries = directory.listSync();
      for (final entry in entries) {
        if (entry is File &&
            entry.uri.pathSegments.last.startsWith('not-export-') &&
            entry.uri.pathSegments.last.endsWith('.zip')) {
          await entry.delete();
        }
      }
    } on Object {
      return;
    }
  }

  Future<void> _persistCachedUser(AuthUser user) {
    return tokenStorage.writeCachedUserJson(
      jsonEncode({
        'id': user.id,
        'email': user.email,
        'name': user.name,
        'image': user.image,
      }),
    );
  }

  Future<AuthUser?> _readCachedUser() async {
    final raw = await tokenStorage.readCachedUserJson();
    if (raw == null) {
      return null;
    }
    try {
      final decoded = jsonDecode(raw);
      if (decoded is Map<Object?, Object?>) {
        return _parseUser(decoded);
      }
      return null;
    } on Object {
      return null;
    }
  }

  AuthUser _parseUser(Map<Object?, Object?> map) {
    return AuthUser(
      id: map['id'] as String,
      email: map['email'] as String,
      name: (map['name'] as String?) ?? (map['email'] as String),
      image: map['image'] as String?,
    );
  }
}
