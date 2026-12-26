import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../../../core/api/api_providers.dart';
import '../data/api_key_model.dart';
import '../data/api_keys_repository.dart';

part 'settings_providers.g.dart';

Duration? _noRetry(int retryCount, Object error) => null;

@Riverpod(keepAlive: true)
ApiKeysRepository apiKeysRepository(Ref ref) {
  return ApiKeysRepository(dio: ref.watch(dioProvider));
}

@Riverpod(retry: _noRetry)
Future<List<ApiKeySummary>> apiKeys(Ref ref) {
  return ref.watch(apiKeysRepositoryProvider).listKeys();
}

@Riverpod(keepAlive: true)
class ApiKeysController extends _$ApiKeysController {
  @override
  void build() {}

  Future<CreatedApiKey> createKey({
    required String name,
    int expiresInDays = 90,
  }) async {
    final created = await ref
        .read(apiKeysRepositoryProvider)
        .createKey(name: name, expiresInDays: expiresInDays);
    ref.invalidate(apiKeysProvider);
    return created;
  }

  Future<void> revokeKey(String keyId) async {
    await ref.read(apiKeysRepositoryProvider).revokeKey(keyId);
    ref.invalidate(apiKeysProvider);
  }
}
