import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'connectivity_provider.g.dart';

bool isOnlineFromResults(List<ConnectivityResult> results) {
  return results.any((result) => result != ConnectivityResult.none);
}

@Riverpod(keepAlive: true)
Connectivity connectivity(Ref ref) {
  return Connectivity();
}

@Riverpod(keepAlive: true)
Stream<bool> connectivityStatus(Ref ref) async* {
  final instance = ref.watch(connectivityProvider);
  final initial = await instance.checkConnectivity();
  yield isOnlineFromResults(initial);
  await for (final results in instance.onConnectivityChanged) {
    yield isOnlineFromResults(results);
  }
}
