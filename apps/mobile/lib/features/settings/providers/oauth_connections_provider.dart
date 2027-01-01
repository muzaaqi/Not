import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../../../core/api/api_providers.dart';
import '../data/oauth_connections_repository.dart';

part 'oauth_connections_provider.g.dart';

Duration? _noRetry(int retryCount, Object error) => null;

@Riverpod(keepAlive: true)
OAuthConnectionsRepository oauthConnectionsRepository(Ref ref) {
  return OAuthConnectionsRepository(apiClient: ref.watch(apiClientProvider));
}

@Riverpod(retry: _noRetry)
Future<List<OAuthConnection>> oauthConnections(Ref ref) {
  return ref.watch(oauthConnectionsRepositoryProvider).listConnections();
}

@Riverpod(keepAlive: true)
class OAuthConnectionsController extends _$OAuthConnectionsController {
  @override
  void build() {}

  Future<void> revokeConnection(String clientId) async {
    await ref
        .read(oauthConnectionsRepositoryProvider)
        .revokeConnection(clientId);
    ref.invalidate(oauthConnectionsProvider);
  }
}
