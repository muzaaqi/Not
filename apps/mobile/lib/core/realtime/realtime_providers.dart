import 'dart:async';

import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../../features/auth/data/auth_models.dart';
import '../../features/auth/providers/auth_controller.dart';
import '../api/api_providers.dart';
import '../storage/storage_providers.dart';
import '../sync/connectivity_provider.dart';
import '../sync/sync_providers.dart';
import 'realtime_client.dart';
import 'realtime_event.dart';

part 'realtime_providers.g.dart';

typedef RealtimeSyncCallback = Future<void> Function();

class RealtimeSyncCoordinator {
  RealtimeSyncCoordinator({
    required RealtimeClient client,
    required RealtimeSyncCallback onSyncRequested,
    Duration debounceDuration = const Duration(milliseconds: 300),
  }) : _client = client,
       _onSyncRequested = onSyncRequested,
       _debounceDuration = debounceDuration {
    _eventsSubscription = _client.events.listen(_onEvent);
  }

  final RealtimeClient _client;
  final RealtimeSyncCallback _onSyncRequested;
  final Duration _debounceDuration;

  StreamSubscription<RealtimeEvent>? _eventsSubscription;
  Timer? _debounceTimer;
  bool _isAuthenticated = false;
  bool _isOnline = true;
  bool _isPaused = false;

  void _onEvent(RealtimeEvent _) {
    _debounceTimer?.cancel();
    _debounceTimer = Timer(_debounceDuration, () {
      unawaited(_onSyncRequested());
    });
  }

  Future<void> setAuthenticated(bool authenticated) async {
    _isAuthenticated = authenticated;
    if (!authenticated) {
      _debounceTimer?.cancel();
      await _client.disconnect();
      return;
    }
    if (_isOnline && !_isPaused) {
      await _client.connect();
    }
  }

  Future<void> setOnline(bool online) async {
    _isOnline = online;
    if (!online) {
      await _client.pause();
      return;
    }
    if (_isAuthenticated && !_isPaused) {
      await _client.resume();
    }
  }

  Future<void> onAppPaused() async {
    _isPaused = true;
    await _client.pause();
  }

  Future<void> onAppResumed() async {
    _isPaused = false;
    if (_isAuthenticated && _isOnline) {
      await _client.resume();
      await _onSyncRequested();
    }
  }

  Future<void> dispose() async {
    _debounceTimer?.cancel();
    _debounceTimer = null;
    await _eventsSubscription?.cancel();
    _eventsSubscription = null;
    await _client.disconnect();
  }
}

@Riverpod(keepAlive: true)
RealtimeClient realtimeClient(Ref ref) {
  final config = ref.watch(apiConfigProvider);
  final tokenStorage = ref.watch(tokenStorageProvider);
  final onUnauthorized = ref.watch(unauthorizedHandlerProvider);
  final client = RealtimeClient(
    baseUrl: config.baseUrl,
    tokenReader: tokenStorage.readToken,
    onAuthRejected: onUnauthorized,
  );
  ref.onDispose(() {
    unawaited(client.dispose());
  });
  return client;
}

@Riverpod(keepAlive: true)
class RealtimeController extends _$RealtimeController {
  RealtimeSyncCoordinator? _coordinator;

  @override
  void build() {
    final client = ref.watch(realtimeClientProvider);
    final syncEngine = ref.watch(syncEngineProvider);
    final coordinator = RealtimeSyncCoordinator(
      client: client,
      onSyncRequested: syncEngine.syncNow,
    );
    _coordinator = coordinator;

    final authAsync = ref.watch(authControllerProvider);
    final isAuthenticated = authAsync.asData?.value is AuthenticatedState;
    final onlineAsync = ref.watch(connectivityStatusProvider);
    final isOnline = onlineAsync.asData?.value ?? true;

    unawaited(coordinator.setAuthenticated(isAuthenticated));
    unawaited(coordinator.setOnline(isOnline));

    ref.onDispose(() {
      _coordinator = null;
      unawaited(coordinator.dispose());
    });
  }

  void onAppPaused() {
    final coordinator = _coordinator;
    if (coordinator != null) {
      unawaited(coordinator.onAppPaused());
    }
  }

  void onAppResumed() {
    final coordinator = _coordinator;
    if (coordinator != null) {
      unawaited(coordinator.onAppResumed());
    }
  }
}
