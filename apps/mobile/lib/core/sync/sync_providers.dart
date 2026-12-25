import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../api/api_providers.dart';
import '../database/database_provider.dart';
import 'conflict_resolver.dart';
import 'connectivity_provider.dart';
import 'sync_engine.dart';
import 'sync_status.dart';

part 'sync_providers.g.dart';

@Riverpod(keepAlive: true)
ConflictResolver conflictResolver(Ref ref) {
  return ConflictResolver(
    database: ref.watch(appDatabaseProvider),
    apiClient: ref.watch(apiClientProvider),
  );
}

@Riverpod(keepAlive: true)
SyncEngine syncEngine(Ref ref) {
  final connectivity = ref.watch(connectivityProvider);
  final engine = SyncEngine(
    database: ref.watch(appDatabaseProvider),
    apiClient: ref.watch(apiClientProvider),
    conflictResolver: ref.watch(conflictResolverProvider),
    isOnlineReader: () async {
      final results = await connectivity.checkConnectivity();
      return isOnlineFromResults(results);
    },
  );
  ref.onDispose(engine.dispose);
  return engine;
}

@riverpod
Stream<SyncStatus> syncStatus(Ref ref) {
  return ref.watch(syncEngineProvider).watchStatus();
}
