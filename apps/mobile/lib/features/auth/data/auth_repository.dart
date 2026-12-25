import 'package:dio/dio.dart';
import 'package:google_sign_in/google_sign_in.dart';

import '../../../core/api/api_error.dart';
import '../../../core/database/app_database.dart';
import '../../../core/storage/token_storage.dart';
import '../../../core/strings/app_strings.dart';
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
    final account = await GoogleSignIn.instance.authenticate();
    return account.authentication.idToken;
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
  });

  final Dio dio;
  final TokenStorage tokenStorage;
  final AppDatabase database;
  final GoogleIdTokenProvider googleIdTokenProvider;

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
      final token =
          response.headers.value('set-auth-token')?.trim() ??
          (data['token'] is String ? (data['token'] as String).trim() : null);
      if (token != null && token.isNotEmpty) {
        await tokenStorage.writeToken(token);
      }
      final userMap = data['user'];
      if (userMap is! Map<Object?, Object?>) {
        throw StateError(AppStrings.signInFailed);
      }
      return _parseUser(userMap);
    } on DioException catch (error) {
      throw ApiError.fromDioException(error);
    }
  }

  Future<AuthState> restoreSession() async {
    final storedToken = await tokenStorage.readToken();
    if (storedToken == null) {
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
      return AuthState.authenticated(_parseUser(userMap));
    } on DioException catch (error) {
      final mapped = ApiError.fromDioException(error);
      if (mapped is NetworkError) {
        return const AuthState.authenticated(
          AuthUser(id: 'offline', email: '', name: 'Offline user'),
          isOfflineSession: true,
        );
      }
      if (mapped is UnauthorizedError) {
        await clearLocalSession();
        return const AuthState.unauthenticated();
      }
      return const AuthState.authenticated(
        AuthUser(id: 'offline', email: '', name: 'Offline user'),
        isOfflineSession: true,
      );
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
    await tokenStorage.clearToken();
    await database.clearAllUserData();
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
