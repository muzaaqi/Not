import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../../../core/api/api_providers.dart';
import '../../../core/database/database_provider.dart';
import '../../../core/notifications/push_providers.dart';
import '../../../core/storage/storage_providers.dart';
import '../../../core/sync/sync_providers.dart';
import '../data/auth_models.dart';
import '../data/auth_repository.dart';

part 'auth_controller.g.dart';

@Riverpod(keepAlive: true)
GoogleIdTokenProvider googleIdTokenProvider(Ref ref) {
  final config = ref.watch(apiConfigProvider);
  return NativeGoogleIdTokenProvider(
    serverClientId: config.googleServerClientId,
  );
}

@Riverpod(keepAlive: true)
AuthRepository authRepository(Ref ref) {
  return AuthRepository(
    dio: ref.watch(dioProvider),
    tokenStorage: ref.watch(tokenStorageProvider),
    database: ref.watch(appDatabaseProvider),
    googleIdTokenProvider: ref.watch(googleIdTokenProviderProvider),
    syncEngine: ref.watch(syncEngineProvider),
  );
}

Duration? _noAuthRetry(int retryCount, Object error) => null;

@Riverpod(keepAlive: true, retry: _noAuthRetry)
class AuthController extends _$AuthController {
  @override
  Future<AuthState> build() {
    ref
        .watch(unauthorizedCallbackRegistryProvider)
        .register(handleUnauthorized);
    return ref.watch(authRepositoryProvider).restoreSession();
  }

  Future<void> signInWithGoogle() async {
    state = const AsyncValue.loading();
    state = await AsyncValue.guard(() async {
      final user = await ref.read(authRepositoryProvider).signInWithGoogle();
      return AuthState.authenticated(user);
    });
  }

  Future<void> signOut() async {
    await ref.read(pushTokenRegistrarProvider).unregisterCurrentToken();
    await ref.read(authRepositoryProvider).signOut();
    state = const AsyncValue.data(AuthState.unauthenticated());
  }

  Future<void> handleUnauthorized() async {
    await ref.read(pushTokenRegistrarProvider).clearLocalPushToken();
    await ref.read(authRepositoryProvider).clearLocalSession();
    state = const AsyncValue.data(AuthState.unauthenticated());
  }
}
