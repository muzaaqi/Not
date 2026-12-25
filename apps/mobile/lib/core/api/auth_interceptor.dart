import 'package:dio/dio.dart';

import '../storage/token_storage.dart';

class AuthInterceptor extends QueuedInterceptor {
  AuthInterceptor({
    required this.tokenStorage,
    required this.onUnauthorized,
    this.baseUrl,
  });

  final TokenStorage tokenStorage;
  final Future<void> Function() onUnauthorized;
  final String? baseUrl;

  static const String _authHeader = 'Authorization';
  static const String _setAuthTokenHeader = 'set-auth-token';
  static const Set<String> _unauthenticatedPaths = {
    '/api/auth/sign-in/social',
    '/api/auth/sign-out',
  };

  @override
  Future<void> onRequest(
    RequestOptions options,
    RequestInterceptorHandler handler,
  ) async {
    if (!_matchesBaseOrigin(options)) {
      handler.next(options);
      return;
    }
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
    final options = response.requestOptions;
    final path = _normalizedPath(options);
    if (_matchesBaseOrigin(options) && path != '/api/auth/sign-in/social') {
      final refreshedToken = response.headers
          .value(_setAuthTokenHeader)
          ?.trim();
      if (refreshedToken != null && refreshedToken.isNotEmpty) {
        await tokenStorage.writeToken(refreshedToken);
      }
    }
    handler.next(response);
  }

  @override
  Future<void> onError(
    DioException err,
    ErrorInterceptorHandler handler,
  ) async {
    final options = err.requestOptions;
    final path = _normalizedPath(options);
    if (err.response?.statusCode == 401 &&
        _matchesBaseOrigin(options) &&
        !_unauthenticatedPaths.contains(path)) {
      final requestToken = _extractBearerToken(options);
      final currentToken = await tokenStorage.readToken();
      if (requestToken == null ||
          currentToken == null ||
          requestToken == currentToken) {
        await tokenStorage.clearToken();
        await onUnauthorized();
      }
    }
    handler.next(err);
  }

  bool _matchesBaseOrigin(RequestOptions options) {
    final effectiveBase = (baseUrl ?? options.baseUrl).trim();
    if (effectiveBase.isEmpty) {
      return false;
    }
    final baseUri = Uri.tryParse(effectiveBase);
    if (baseUri == null || !baseUri.hasScheme || baseUri.host.isEmpty) {
      return false;
    }
    final requestUri = options.uri;
    return requestUri.scheme == baseUri.scheme &&
        requestUri.host == baseUri.host &&
        requestUri.port == baseUri.port;
  }

  String _normalizedPath(RequestOptions options) {
    return options.uri.path;
  }

  String? _extractBearerToken(RequestOptions options) {
    for (final entry in options.headers.entries) {
      if (entry.key.toLowerCase() == _authHeader.toLowerCase() &&
          entry.value is String) {
        final raw = (entry.value as String).trim();
        if (raw.toLowerCase().startsWith('bearer ')) {
          final token = raw.substring(7).trim();
          return token.isEmpty ? null : token;
        }
      }
    }
    return null;
  }
}
