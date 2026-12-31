import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:not_mobile/core/notifications/push_providers.dart';

class _FakePushMessagingGateway implements PushMessagingGateway {
  final StreamController<String> tokenRefreshController =
      StreamController<String>.broadcast();
  final StreamController<Map<String, dynamic>> openedAppController =
      StreamController<Map<String, dynamic>>.broadcast();

  bool permissionGranted = true;
  int permissionRequestCount = 0;
  int deleteTokenCount = 0;
  String? currentToken = 'fcm-token-initial-1234567890';
  Map<String, dynamic>? initialMessage;

  @override
  Future<bool> requestPermission() async {
    permissionRequestCount += 1;
    return permissionGranted;
  }

  @override
  Future<String?> getToken() async => currentToken;

  @override
  Future<void> deleteToken() async {
    deleteTokenCount += 1;
    currentToken = null;
  }

  @override
  Stream<String> get onTokenRefresh => tokenRefreshController.stream;

  @override
  Stream<Map<String, dynamic>> get onMessageOpenedApp =>
      openedAppController.stream;

  @override
  Future<Map<String, dynamic>?> getInitialMessage() async => initialMessage;

  Future<void> dispose() async {
    await tokenRefreshController.close();
    await openedAppController.close();
  }
}

void main() {
  test(
    'requests permission once, registers token, and re-registers on refresh',
    () async {
      final gateway = _FakePushMessagingGateway();
      final registered = <String>[];
      final unregistered = <String>[];
      final navigated = <String>[];
      var syncCalls = 0;

      final registrar = PushTokenRegistrar(
        gateway: gateway,
        onRegisterToken: (token) async => registered.add(token),
        onUnregisterToken: (token) async => unregistered.add(token),
        onSyncRequested: () async => syncCalls += 1,
        onNavigate: navigated.add,
      );

      await registrar.start();
      await registrar.start();
      expect(gateway.permissionRequestCount, 1);
      expect(registered, ['fcm-token-initial-1234567890']);

      gateway.tokenRefreshController.add('fcm-token-refreshed-1234567890');
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(registered, [
        'fcm-token-initial-1234567890',
        'fcm-token-refreshed-1234567890',
      ]);

      await registrar.unregisterCurrentToken();
      expect(unregistered, ['fcm-token-refreshed-1234567890']);
      expect(syncCalls, 0);
      expect(navigated, isEmpty);

      await registrar.dispose();
      await gateway.dispose();
    },
  );

  test(
    'handles denied permission safely without throwing or looping',
    () async {
      final gateway = _FakePushMessagingGateway()..permissionGranted = false;
      final registered = <String>[];

      final registrar = PushTokenRegistrar(
        gateway: gateway,
        onRegisterToken: (token) async => registered.add(token),
        onUnregisterToken: (_) async {},
        onSyncRequested: () async {},
        onNavigate: (_) {},
      );

      await registrar.start();
      await registrar.start();
      await registrar.reset();
      await registrar.start();

      expect(gateway.permissionRequestCount, 1);
      expect(registered, isEmpty);

      await registrar.dispose();
      await gateway.dispose();
    },
  );

  test('navigates and syncs on valid notification tap and ignores malformed payloads', () async {
    final gateway = _FakePushMessagingGateway()
      ..initialMessage = {
        'type': 'note.changed',
        'action': 'updated',
        'project_id': 'proj-1',
        'entity_id': 'note-42',
      };
    final navigated = <String>[];
    var syncCalls = 0;

    final registrar = PushTokenRegistrar(
      gateway: gateway,
      onRegisterToken: (_) async {},
      onUnregisterToken: (_) async {},
      onSyncRequested: () async => syncCalls += 1,
      onNavigate: navigated.add,
    );

    await registrar.start();
    expect(syncCalls, 1);
    expect(navigated, ['/notes/note-42']);

    gateway.openedAppController.add({'type': 'task.changed'});
    gateway.openedAppController.add({
      'type': 'task.changed',
      'action': 'created',
      'project_id': 'proj-9',
      'entity_id': 'task-3',
    });
    await Future<void>.delayed(const Duration(milliseconds: 20));

    expect(syncCalls, 2);
    expect(navigated, ['/notes/note-42', '/projects/proj-9']);

    await registrar.dispose();
    await gateway.dispose();
  });

  test('swallows unregister errors so sign-out never blocks', () async {
    final gateway = _FakePushMessagingGateway();
    final registrar = PushTokenRegistrar(
      gateway: gateway,
      onRegisterToken: (_) async {},
      onUnregisterToken: (_) async {
        throw Exception('network down');
      },
      onSyncRequested: () async {},
      onNavigate: (_) {},
    );

    await registrar.start();
    await expectLater(registrar.unregisterCurrentToken(), completes);

    await registrar.dispose();
    await gateway.dispose();
  });

  test('deletes local FCM token on unauthorized session cleanup', () async {
    final gateway = _FakePushMessagingGateway();
    final registrar = PushTokenRegistrar(
      gateway: gateway,
      onRegisterToken: (_) async {},
      onUnregisterToken: (_) async {},
      onSyncRequested: () async {},
      onNavigate: (_) {},
    );

    await registrar.start();
    await registrar.clearLocalPushToken();

    expect(gateway.deleteTokenCount, 1);
    expect(gateway.currentToken, isNull);

    await registrar.dispose();
    await gateway.dispose();
  });
}
