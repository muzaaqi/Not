import 'package:dio/dio.dart';
import 'package:not_api_client/not_api_client.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../database/database_provider.dart';
import '../storage/storage_providers.dart';
import 'api_config.dart';
import 'auth_interceptor.dart';

part 'api_providers.g.dart';

typedef UnauthorizedHandler = Future<void> Function();

class UnauthorizedCallbackRegistry {
  UnauthorizedCallbackRegistry({this.fallbackHandler});

  final UnauthorizedHandler? fallbackHandler;
  UnauthorizedHandler? _handler;

  void register(UnauthorizedHandler handler) {
    _handler = handler;
  }

  Future<void> notifyUnauthorized() async {
    final handler = _handler ?? fallbackHandler;
    if (handler != null) {
      await handler();
    }
  }
}

@Riverpod(keepAlive: true)
ApiConfig apiConfig(Ref ref) {
  return ApiConfig.fromEnvironment();
}

@Riverpod(keepAlive: true)
UnauthorizedCallbackRegistry unauthorizedCallbackRegistry(Ref ref) {
  final database = ref.watch(appDatabaseProvider);
  return UnauthorizedCallbackRegistry(
    fallbackHandler: database.clearAllUserData,
  );
}

@Riverpod(keepAlive: true)
UnauthorizedHandler unauthorizedHandler(Ref ref) {
  final registry = ref.watch(unauthorizedCallbackRegistryProvider);
  return registry.notifyUnauthorized;
}

@Riverpod(keepAlive: true)
Dio dio(Ref ref) {
  final config = ref.watch(apiConfigProvider);
  final tokenStorage = ref.watch(tokenStorageProvider);
  final onUnauthorized = ref.watch(unauthorizedHandlerProvider);

  final dio = Dio(
    BaseOptions(
      baseUrl: config.baseUrl,
      connectTimeout: const Duration(seconds: 15),
      receiveTimeout: const Duration(seconds: 20),
      headers: const {'Accept': 'application/json'},
    ),
  );
  dio.interceptors.add(
    AuthInterceptor(
      tokenStorage: tokenStorage,
      onUnauthorized: onUnauthorized,
      baseUrl: config.baseUrl,
    ),
  );
  ref.onDispose(dio.close);
  return dio;
}

@Riverpod(keepAlive: true)
ApiClient apiClient(Ref ref) {
  return ApiClient(ref.watch(dioProvider));
}
