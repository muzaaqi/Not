import 'dart:async';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../../features/auth/data/auth_models.dart';
import '../../features/auth/providers/auth_controller.dart';
import '../api/api_providers.dart';
import '../router/app_router.dart';
import '../sync/sync_providers.dart';
import 'push_payload.dart';
import 'push_token_repository.dart';

part 'push_providers.g.dart';

abstract interface class PushMessagingGateway {
  Future<bool> requestPermission();
  Future<String?> getToken();
  Future<void> deleteToken();
  Stream<String> get onTokenRefresh;
  Stream<Map<String, dynamic>> get onMessageOpenedApp;
  Future<Map<String, dynamic>?> getInitialMessage();
}

class FirebasePushMessagingGateway implements PushMessagingGateway {
  bool get _isReady => Firebase.apps.isNotEmpty;

  @override
  Future<bool> requestPermission() async {
    if (!_isReady) {
      return false;
    }
    final settings = await FirebaseMessaging.instance.requestPermission();
    return settings.authorizationStatus == AuthorizationStatus.authorized ||
        settings.authorizationStatus == AuthorizationStatus.provisional;
  }

  @override
  Future<String?> getToken() async {
    if (!_isReady) {
      return null;
    }
    return FirebaseMessaging.instance.getToken();
  }

  @override
  Future<void> deleteToken() async {
    if (!_isReady) {
      return;
    }
    await FirebaseMessaging.instance.deleteToken();
  }

  @override
  Stream<String> get onTokenRefresh {
    if (!_isReady) {
      return const Stream<String>.empty();
    }
    return FirebaseMessaging.instance.onTokenRefresh;
  }

  @override
  Stream<Map<String, dynamic>> get onMessageOpenedApp {
    if (!_isReady) {
      return const Stream<Map<String, dynamic>>.empty();
    }
    return FirebaseMessaging.onMessageOpenedApp.map(
      (message) => Map<String, dynamic>.from(message.data),
    );
  }

  @override
  Future<Map<String, dynamic>?> getInitialMessage() async {
    if (!_isReady) {
      return null;
    }
    final message = await FirebaseMessaging.instance.getInitialMessage();
    if (message == null) {
      return null;
    }
    return Map<String, dynamic>.from(message.data);
  }
}

typedef PushTokenCallback = Future<void> Function(String token);
typedef PushSyncCallback = Future<void> Function();
typedef PushNavigateCallback = void Function(String route);

class PushTokenRegistrar {
  PushTokenRegistrar({
    required PushMessagingGateway gateway,
    required PushTokenCallback onRegisterToken,
    required PushTokenCallback onUnregisterToken,
    required PushSyncCallback onSyncRequested,
    required PushNavigateCallback onNavigate,
  }) : _gateway = gateway,
       _onRegisterToken = onRegisterToken,
       _onUnregisterToken = onUnregisterToken,
       _onSyncRequested = onSyncRequested,
       _onNavigate = onNavigate;

  final PushMessagingGateway _gateway;
  final PushTokenCallback _onRegisterToken;
  final PushTokenCallback _onUnregisterToken;
  final PushSyncCallback _onSyncRequested;
  final PushNavigateCallback _onNavigate;

  StreamSubscription<String>? _tokenRefreshSubscription;
  StreamSubscription<Map<String, dynamic>>? _openedAppSubscription;
  bool _started = false;
  bool _permissionRequested = false;
  bool _permissionGranted = false;
  String? _activeToken;

  Future<void> start() async {
    if (_started) {
      return;
    }
    _started = true;

    _openedAppSubscription = _gateway.onMessageOpenedApp.listen(
      _handleOpenedMessage,
    );
    final initialMessage = await _gateway.getInitialMessage();
    if (initialMessage != null) {
      _handleOpenedMessage(initialMessage);
    }

    if (!_permissionRequested) {
      _permissionRequested = true;
      _permissionGranted = await _gateway.requestPermission();
    }
    if (!_permissionGranted) {
      return;
    }

    _tokenRefreshSubscription = _gateway.onTokenRefresh.listen((token) {
      unawaited(_registerSafely(token));
    });
    final token = await _gateway.getToken();
    if (token != null && token.trim().isNotEmpty) {
      await _registerSafely(token.trim());
    }
  }

  Future<void> _registerSafely(String token) async {
    _activeToken = token;
    try {
      await _onRegisterToken(token);
    } on Object {
      return;
    }
  }

  void _handleOpenedMessage(Map<String, dynamic> data) {
    final payload = PushPayload.tryParse(data);
    if (payload == null) {
      return;
    }
    unawaited(_onSyncRequested());
    _onNavigate(resolvePushRoute(payload));
  }

  Future<void> unregisterCurrentToken() async {
    final token = _activeToken ?? await _gateway.getToken();
    _activeToken = null;
    if (token == null || token.trim().isEmpty) {
      return;
    }
    try {
      await _onUnregisterToken(token.trim());
    } on Object {
      return;
    }
  }

  Future<void> clearLocalPushToken() async {
    _activeToken = null;
    try {
      await _gateway.deleteToken();
    } on Object {
      return;
    }
  }

  Future<void> reset() async {
    _started = false;
    _activeToken = null;
    await _tokenRefreshSubscription?.cancel();
    _tokenRefreshSubscription = null;
    await _openedAppSubscription?.cancel();
    _openedAppSubscription = null;
  }

  Future<void> dispose() => reset();
}

@Riverpod(keepAlive: true)
PushMessagingGateway pushMessagingGateway(Ref ref) {
  return FirebasePushMessagingGateway();
}

@Riverpod(keepAlive: true)
PushTokenRepository pushTokenRepository(Ref ref) {
  return PushTokenRepository(apiClient: ref.watch(apiClientProvider));
}

@Riverpod(keepAlive: true)
PushTokenRegistrar pushTokenRegistrar(Ref ref) {
  final repository = ref.watch(pushTokenRepositoryProvider);
  final gateway = ref.watch(pushMessagingGatewayProvider);
  final syncEngine = ref.watch(syncEngineProvider);
  final router = ref.watch(appRouterProvider);

  final registrar = PushTokenRegistrar(
    gateway: gateway,
    onRegisterToken: repository.registerToken,
    onUnregisterToken: repository.unregisterToken,
    onSyncRequested: syncEngine.syncNow,
    onNavigate: router.go,
  );
  ref.onDispose(() {
    unawaited(registrar.dispose());
  });
  return registrar;
}

@Riverpod(keepAlive: true)
void pushNotificationController(Ref ref) {
  final registrar = ref.watch(pushTokenRegistrarProvider);
  final authAsync = ref.watch(authControllerProvider);
  final isAuthenticated = authAsync.asData?.value is AuthenticatedState;
  if (isAuthenticated) {
    unawaited(registrar.start());
  } else {
    unawaited(registrar.reset());
  }
}
