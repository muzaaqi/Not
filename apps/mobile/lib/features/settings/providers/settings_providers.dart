import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../../../core/api/api_providers.dart';
import '../data/account_repository.dart';
import '../data/agent_activity_model.dart';
import '../data/agent_activity_repository.dart';
import '../data/api_key_model.dart';
import '../data/api_keys_repository.dart';
import '../data/trash_repository.dart';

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
    ApiKeyScope scope = ApiKeyScope.readOnly,
    List<String>? projectIds,
    int expiresInDays = 90,
  }) async {
    final created = await ref
        .read(apiKeysRepositoryProvider)
        .createKey(
          name: name,
          scope: scope,
          projectIds: projectIds,
          expiresInDays: expiresInDays,
        );
    ref.invalidate(apiKeysProvider);
    return created;
  }

  Future<void> revokeKey(String keyId) async {
    await ref.read(apiKeysRepositoryProvider).revokeKey(keyId);
    ref.invalidate(apiKeysProvider);
  }
}

@Riverpod(keepAlive: true)
AgentActivityRepository agentActivityRepository(Ref ref) {
  return AgentActivityRepository(dio: ref.watch(dioProvider));
}

@Riverpod(retry: _noRetry)
Future<List<AgentActivityItem>> agentActivity(Ref ref) {
  return ref.watch(agentActivityRepositoryProvider).list();
}

@Riverpod(keepAlive: true)
class AgentActivityController extends _$AgentActivityController {
  @override
  void build() {}

  Future<AgentActivityItem> revert(String activityId) async {
    final updated = await ref
        .read(agentActivityRepositoryProvider)
        .revert(activityId);
    ref.invalidate(agentActivityProvider);
    return updated;
  }
}

@Riverpod(keepAlive: true)
TrashRepository trashRepository(Ref ref) {
  return TrashRepository(dio: ref.watch(dioProvider));
}

@Riverpod(retry: _noRetry)
Future<List<TrashItem>> trashItems(Ref ref) {
  return ref.watch(trashRepositoryProvider).list();
}

@Riverpod(keepAlive: true)
AccountRepository accountRepository(Ref ref) {
  return AccountRepository(dio: ref.watch(dioProvider));
}
