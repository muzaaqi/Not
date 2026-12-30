import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:not_mobile/core/realtime/realtime_client.dart';
import 'package:not_mobile/core/realtime/realtime_providers.dart';

class _StubRealtimeSocket implements RealtimeSocket {
  final StreamController<dynamic> controller =
      StreamController<dynamic>.broadcast();
  bool closed = false;

  @override
  Stream<dynamic> get stream => controller.stream;

  @override
  void add(String message) {}

  @override
  Future<void> close() async {
    closed = true;
    await controller.close();
  }
}

void main() {
  test('coalesces 10 rapid events into 1 syncNow after 300ms debounce', () async {
    final socket = _StubRealtimeSocket();
    final client = RealtimeClient(
      baseUrl: 'https://api.not.muzone.my.id',
      tokenReader: () async => 'token',
      socketConnector: (uri, headers) async => socket,
      pingInterval: const Duration(minutes: 5),
    );
    var syncCalls = 0;
    final coordinator = RealtimeSyncCoordinator(
      client: client,
      onSyncRequested: () async {
        syncCalls += 1;
      },
      debounceDuration: const Duration(milliseconds: 300),
    );

    await coordinator.setAuthenticated(true);
    await coordinator.setOnline(true);

    for (var index = 0; index < 10; index += 1) {
      socket.controller.add(
        '{"type":"task.changed","action":"created","project_id":"p1","entity_id":"t-$index","version":1,"timestamp":"2026-12-31T00:00:00.000Z"}',
      );
      await Future<void>.delayed(const Duration(milliseconds: 10));
    }

    expect(syncCalls, 0);
    await Future<void>.delayed(const Duration(milliseconds: 360));
    expect(syncCalls, 1);

    await coordinator.dispose();
    await client.dispose();
  });

  test('pauses on background, resumes and syncs on foreground, disconnects on sign out', () async {
    final sockets = <_StubRealtimeSocket>[];
    var syncCalls = 0;
    var connectCalls = 0;
    final client = RealtimeClient(
      baseUrl: 'https://api.not.muzone.my.id',
      tokenReader: () async => 'token',
      socketConnector: (uri, headers) async {
        connectCalls += 1;
        final socket = _StubRealtimeSocket();
        sockets.add(socket);
        return socket;
      },
      pingInterval: const Duration(minutes: 5),
    );
    final coordinator = RealtimeSyncCoordinator(
      client: client,
      onSyncRequested: () async {
        syncCalls += 1;
      },
      debounceDuration: const Duration(milliseconds: 300),
    );

    await coordinator.setAuthenticated(true);
    await coordinator.setOnline(true);
    expect(connectCalls, 1);

    await coordinator.onAppPaused();
    expect(sockets.first.closed, isTrue);

    await coordinator.onAppResumed();
    expect(connectCalls, 2);
    expect(syncCalls, 1);

    await coordinator.setAuthenticated(false);
    expect(sockets.last.closed, isTrue);

    await coordinator.dispose();
    await client.dispose();
  });
}
