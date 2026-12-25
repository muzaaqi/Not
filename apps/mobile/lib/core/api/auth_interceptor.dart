import 'package:dio/dio.dart';

import '../storage/token_storage.dart';

class AuthInterceptor extends QueuedInterceptor {
  AuthInterceptor({required this.tokenStorage, required this.onUnauthorized});

  final TokenStorage tokenStorage;
  final Future<void> Function() onUnauthorized;

  static const String _authHeader = 'Authorization';
  static const String _setAuthTokenHeader = 'set-auth-token';

  @override
  Future<void> onRequest(
    RequestOptions options,
    RequestInterceptorHandler handler,
  ) async {
    final hasExplicitAuth = options.headers.keys.any(
      (key) => key.toLowerCase() == _authHeader.toLowerCase(),
    );
    if (!hasExplicitAuth) {
      final token = await tokenStorage.readToken();
      if (token != null) {
        options.headers[_authHeader] = 'Bearer $token';
      }
    }
    handler.next(options);
  }

  @override
  Future<void> onResponse(
    Response<dynamic> response,
    ResponseInterceptorHandler handler,
  ) async {
    final refreshedToken = response.headers.value(_setAuthTokenHeader)?.trim();
    if (refreshedToken != null && refreshedToken.isNotEmpty) {
      await tokenStorage.writeToken(refreshedToken);
    }
    handler.next(response);
  }

  @override
  Future<void> onError(
    DioException err,
    ErrorInterceptorHandler handler,
  ) async {
    if (err.response?.statusCode == 401) {
      await tokenStorage.clearToken();
      await onUnauthorized();
    }
    handler.next(err);
  }
}
