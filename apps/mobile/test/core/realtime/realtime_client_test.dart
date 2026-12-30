import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:not_mobile/core/realtime/realtime_client.dart';
import 'package:not_mobile/core/realtime/realtime_event.dart';

class FakeRealtimeSocket implements RealtimeSocket {
  final StreamController<dynamic> incoming =
      StreamController<dynamic>.broadcast();
  final List<String> sent = [];
  bool closed = false;

  @override
  Stream<dynamic> get stream => incoming.stream;

  @override
  void add(String message) {
    sent.add(message);
  }

  @override
  Future<void> close() async {
    closed = true;
    await incoming.close();
  }
}

void main() {
  group('buildRealtimeWebSocketUri', () {
    test('converts https and http base urls to wss and ws /realtime', () {
      expect(
        buildRealtimeWebSocketUri(
          'https://api.not.muzone.my.id',
          requireTls: true,
        ).toString(),
        'wss://api.not.muzone.my.id/realtime',
      );
      expect(
        buildRealtimeWebSocketUri(
          'https://api.not.muzone.my.id/',
          requireTls: true,
        ).toString(),
        'wss://api.not.muzone.my.id/realtime',
      );
      expect(
        buildRealtimeWebSocketUri(
          'http://10.0.2.2:3001',
          requireTls: false,
        ).toString(),
        'ws://10.0.2.2:3001/realtime',
      );
      expect(
        () =>
            buildRealtimeWebSocketUri('http://10.0.2.2:3001', requireTls: true),
        throwsStateError,
      );
    });
  });

  group('RealtimeEvent.tryParse', () {
    test(
      'parses valid snake_case event payload and ignores pong or invalid data',
      () {
        expect(RealtimeEvent.tryParse('pong'), isNull);
        expect(RealtimeEvent.tryParse('not json'), isNull);
        expect(RealtimeEvent.tryParse('{"type":"task.changed"}'), isNull);

        final event = RealtimeEvent.tryParse(
          jsonEncode({
            'type': 'task.changed',
            'action': 'created',
            'project_id': 'proj-1',
            'entity_id': 'task-1',
            'version': 2,
            'timestamp': '2026-12-31T00:00:00.000Z',
          }),
        );

        expect(event, isNotNull);
        expect(event!.type, 'task.changed');
        expect(event.action, 'created');
        expect(event.projectId, 'proj-1');
        expect(event.entityId, 'task-1');
        expect(event.version, 2);
        expect(event.timestamp, '2026-12-31T00:00:00.000Z');
      },
    );
  });

  group('RealtimeClient', () {
    test(
      'connects with Bearer header and emits parsed events while ignoring pong',
      () async {
        Uri? capturedUri;
        Map<String, dynamic>? capturedHeaders;
        final socket = FakeRealtimeSocket();

        final client = RealtimeClient(
          baseUrl: 'https://api.not.muzone.my.id',
          tokenReader: () async => 'secret-session-token',
          socketConnector: (uri, headers) async {
            capturedUri = uri;
            capturedHeaders = headers;
            return socket;
          },
          pingInterval: const Duration(minutes: 5),
        );

        final received = <RealtimeEvent>[];
        final subscription = client.events.listen(received.add);

        await client.connect();

        expect(capturedUri.toString(), 'wss://api.not.muzone.my.id/realtime');
        expect(capturedUri!.queryParameters, isEmpty);
        expect(capturedHeaders, {
          'Authorization': 'Bearer secret-session-token',
        });

        socket.incoming.add('pong');
        socket.incoming.add('{bad-json');
        socket.incoming.add(
          jsonEncode({
            'type': 'note.changed',
            'action': 'updated',
            'project_id': 'proj-9',
            'entity_id': 'note-7',
            'version': 4,
            'timestamp': '2026-12-31T00:01:00.000Z',
          }),
        );

        await Future<void>.delayed(Duration.zero);

        expect(received, hasLength(1));
        expect(received.first.entityId, 'note-7');

        await subscription.cancel();
        await client.dispose();
      },
    );

    test(
      'reconnects with exponential backoff when connection fails repeatedly',
      () async {
        final delays = <Duration>[];
        var connectCount = 0;

        final client = RealtimeClient(
          baseUrl: 'https://api.not.muzone.my.id',
          tokenReader: () async => 'token-123',
          socketConnector: (uri, headers) async {
            connectCount += 1;
            if (connectCount <= 3) {
              throw Exception('network down');
            }
            return FakeRealtimeSocket();
          },
          backoffDelayer: (delay) async {
            delays.add(delay);
          },
          pingInterval: const Duration(minutes: 5),
        );

        await client.connect();
        await Future<void>.delayed(const Duration(milliseconds: 20));

        expect(connectCount, 4);
        expect(delays, [
          const Duration(seconds: 1),
          const Duration(seconds: 2),
          const Duration(seconds: 4),
        ]);

        await client.dispose();
      },
    );

    test(
      'stops reconnecting on 401 auth rejection and calls onAuthRejected',
      () async {
        var connectCount = 0;
        var rejected = false;
        final delays = <Duration>[];

        final client = RealtimeClient(
          baseUrl: 'https://api.not.muzone.my.id',
          tokenReader: () async => 'expired-token',
          onAuthRejected: () async {
            rejected = true;
          },
          socketConnector: (uri, headers) async {
            connectCount += 1;
            throw const RealtimeAuthRejectedException(401);
          },
          backoffDelayer: (delay) async {
            delays.add(delay);
          },
        );

        await client.connect();
        await Future<void>.delayed(const Duration(milliseconds: 20));

        expect(connectCount, 1);
        expect(rejected, isTrue);
        expect(delays, isEmpty);

        await client.connect();
        await Future<void>.delayed(const Duration(milliseconds: 20));
        expect(connectCount, 1);

        await client.disconnect();
        await client.connect();
        await Future<void>.delayed(const Duration(milliseconds: 20));
        expect(connectCount, 2);

        await client.dispose();
      },
    );

    test('does not reconnect after pause or disconnect', () async {
      final sockets = <FakeRealtimeSocket>[];
      var connectCount = 0;

      final client = RealtimeClient(
        baseUrl: 'https://api.not.muzone.my.id',
        tokenReader: () async => 'token-123',
        socketConnector: (uri, headers) async {
          connectCount += 1;
          final socket = FakeRealtimeSocket();
          sockets.add(socket);
          return socket;
        },
        backoffDelayer: (_) async {},
        pingInterval: const Duration(minutes: 5),
      );

      await client.connect();
      await client.pause();
      expect(sockets.first.closed, isTrue);
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(connectCount, 1);

      await client.resume();
      expect(connectCount, 2);

      await client.disconnect();
      expect(sockets.last.closed, isTrue);
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(connectCount, 2);

      await client.dispose();
    });
  });
}
