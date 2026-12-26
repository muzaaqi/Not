import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:not_mobile/core/api/api_error.dart';
import 'package:not_mobile/features/settings/data/api_keys_repository.dart';

class _CapturedRequest {
  _CapturedRequest(this.options);
  final RequestOptions options;
}

class _StubAdapter implements HttpClientAdapter {
  _StubAdapter(this._handler);

  final Future<ResponseBody> Function(RequestOptions options) _handler;
  final List<_CapturedRequest> requests = [];

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) {
    requests.add(_CapturedRequest(options));
    return _handler(options);
  }

  @override
  void close({bool force = false}) {}
}

ResponseBody _jsonResponse(Object body, {int statusCode = 200}) {
  return ResponseBody.fromString(
    jsonEncode(body),
    statusCode,
    headers: {
      Headers.contentTypeHeader: [Headers.jsonContentType],
    },
  );
}

void main() {
  group('ApiKeysRepository', () {
    test(
      'listKeys parses Better Auth /api/auth/api-key/list response',
      () async {
        final adapter = _StubAdapter((options) async {
          expect(options.method, 'GET');
          expect(options.path, '/api/auth/api-key/list');
          return _jsonResponse({
            'apiKeys': [
              {
                'id': 'key_1',
                'name': 'Claude Desktop',
                'start': 'not_abcd12',
                'prefix': 'not_',
                'enabled': true,
                'createdAt': '2026-12-20T10:00:00.000Z',
                'expiresAt': '2027-03-20T10:00:00.000Z',
              },
              {
                'id': 'key_2',
                'name': null,
                'start': 'not_efgh34',
                'enabled': false,
                'createdAt': '2026-12-21T10:00:00.000Z',
                'expiresAt': null,
              },
            ],
            'total': 2,
          });
        });

        final dio = Dio()..httpClientAdapter = adapter;
        final repository = ApiKeysRepository(dio: dio);

        final keys = await repository.listKeys();

        expect(keys, hasLength(2));
        expect(keys[0].id, 'key_1');
        expect(keys[0].name, 'Claude Desktop');
        expect(keys[0].start, 'not_abcd12');
        expect(keys[0].enabled, isTrue);
        expect(keys[0].createdAt, DateTime.utc(2026, 12, 20, 10, 0));
        expect(keys[0].expiresAt, DateTime.utc(2027, 3, 20, 10, 0));
        expect(keys[1].id, 'key_2');
        expect(keys[1].name, 'not_efgh34');
        expect(keys[1].enabled, isFalse);
        expect(keys[1].expiresAt, isNull);
      },
    );

    test(
      'createKey sends name and not_ prefix and returns one-time rawKey',
      () async {
        final adapter = _StubAdapter((options) async {
          expect(options.method, 'POST');
          expect(options.path, '/api/auth/api-key/create');
          expect(options.data, {
            'name': 'Cursor MCP',
            'prefix': 'not_',
            'expiresIn': 60 * 60 * 24 * 30,
          });
          return _jsonResponse({
            'id': 'key_new',
            'name': 'Cursor MCP',
            'start': 'not_secret',
            'prefix': 'not_',
            'key': 'not_secret_full_one_time_value',
            'enabled': true,
            'createdAt': '2026-12-26T05:00:00.000Z',
            'expiresAt': '2027-01-25T05:00:00.000Z',
          });
        });

        final dio = Dio()..httpClientAdapter = adapter;
        final repository = ApiKeysRepository(dio: dio);

        final created = await repository.createKey(
          name: '  Cursor MCP  ',
          expiresInDays: 30,
        );

        expect(created.summary.id, 'key_new');
        expect(created.summary.name, 'Cursor MCP');
        expect(created.summary.start, 'not_secret');
        expect(created.summary.enabled, isTrue);
        expect(created.rawKey, 'not_secret_full_one_time_value');
      },
    );

    test('createKey rejects blank name without hitting network', () async {
      final adapter = _StubAdapter((_) async {
        return _jsonResponse({});
      });
      final dio = Dio()..httpClientAdapter = adapter;
      final repository = ApiKeysRepository(dio: dio);

      await expectLater(
        () => repository.createKey(name: '   '),
        throwsA(isA<ArgumentError>()),
      );
      expect(adapter.requests, isEmpty);
    });

    test('revokeKey posts keyId to /api/auth/api-key/delete', () async {
      final adapter = _StubAdapter((options) async {
        expect(options.method, 'POST');
        expect(options.path, '/api/auth/api-key/delete');
        expect(options.data, {'keyId': 'key_1'});
        return _jsonResponse({'success': true});
      });

      final dio = Dio()..httpClientAdapter = adapter;
      final repository = ApiKeysRepository(dio: dio);

      await repository.revokeKey('key_1');
      expect(adapter.requests, hasLength(1));
    });

    test('maps DioException errors to ApiError', () async {
      final adapter = _StubAdapter((_) async {
        return _jsonResponse({'message': 'Rate limited'}, statusCode: 429);
      });
      final dio = Dio()..httpClientAdapter = adapter;
      final repository = ApiKeysRepository(dio: dio);

      await expectLater(
        () => repository.listKeys(),
        throwsA(isA<RateLimitedError>()),
      );
    });

    test('listKeys skips entries with missing or empty id and handles non-string fields safely', () async {
      final adapter = _StubAdapter((_) async {
        return _jsonResponse({
          'apiKeys': [
            {'id': '', 'name': 'Missing ID'},
            {'id': 123, 'name': 'Non-string ID'},
            {
              'id': 'key_valid',
              'name': 42,
              'start': null,
              'prefix': 'not_',
              'enabled': true,
              'createdAt': '2026-12-20T10:00:00.000Z',
            },
          ],
        });
      });
      final dio = Dio()..httpClientAdapter = adapter;
      final repository = ApiKeysRepository(dio: dio);

      final keys = await repository.listKeys();
      expect(keys, hasLength(1));
      expect(keys.single.id, 'key_valid');
      expect(keys.single.name, 'not_');
    });

    test('createKey throws UnknownApiError when response omits id', () async {
      final adapter = _StubAdapter((_) async {
        return _jsonResponse({
          'name': 'Bad Key',
          'key': 'not_secret_without_id',
        });
      });
      final dio = Dio()..httpClientAdapter = adapter;
      final repository = ApiKeysRepository(dio: dio);

      await expectLater(
        () => repository.createKey(name: 'Bad Key'),
        throwsA(isA<UnknownApiError>()),
      );
    });
  });
}
