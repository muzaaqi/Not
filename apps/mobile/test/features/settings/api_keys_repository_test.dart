import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:not_mobile/core/api/api_error.dart';
import 'package:not_mobile/features/settings/data/api_key_model.dart';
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
  group('ApiKeysRepository (/agent-keys)', () {
    test(
      'listKeys parses /agent-keys response with scope and project_ids',
      () async {
        final adapter = _StubAdapter((options) async {
          expect(options.method, 'GET');
          expect(options.path, '/agent-keys');
          return _jsonResponse({
            'items': [
              {
                'id': 'key_1',
                'name': 'Claude Desktop',
                'start': 'not_abcd12',
                'scope': 'read_write',
                'project_ids': ['11111111-1111-4111-8111-111111111111'],
                'enabled': true,
                'created_at': '2026-12-20T10:00:00.000Z',
                'expires_at': '2027-03-20T10:00:00.000Z',
              },
              {
                'id': 'key_2',
                'name': 'Read bot',
                'start': 'not_efgh34',
                'scope': 'read_only',
                'project_ids': null,
                'enabled': false,
                'created_at': '2026-12-21T10:00:00.000Z',
                'expires_at': null,
              },
            ],
          });
        });

        final dio = Dio()..httpClientAdapter = adapter;
        final repository = ApiKeysRepository(dio: dio);

        final keys = await repository.listKeys();

        expect(keys, hasLength(2));
        expect(keys[0].id, 'key_1');
        expect(keys[0].name, 'Claude Desktop');
        expect(keys[0].scope, ApiKeyScope.readWrite);
        expect(keys[0].projectIds, ['11111111-1111-4111-8111-111111111111']);
        expect(keys[0].enabled, isTrue);
        expect(keys[1].scope, ApiKeyScope.readOnly);
        expect(keys[1].projectIds, isNull);
        expect(keys[1].enabled, isFalse);
      },
    );

    test('createKey posts scope and project_ids to /agent-keys and returns one-time rawKey', () async {
      final adapter = _StubAdapter((options) async {
        expect(options.method, 'POST');
        expect(options.path, '/agent-keys');
        expect(options.data, {
          'name': 'Cursor MCP',
          'scope': 'read_write',
          'project_ids': ['11111111-1111-4111-8111-111111111111'],
          'expires_in_days': 30,
        });
        return _jsonResponse({
          'api_key': {
            'id': 'key_new',
            'name': 'Cursor MCP',
            'start': 'not_secret',
            'scope': 'read_write',
            'project_ids': ['11111111-1111-4111-8111-111111111111'],
            'enabled': true,
            'created_at': '2026-12-26T05:00:00.000Z',
            'expires_at': '2027-01-25T05:00:00.000Z',
          },
          'key': 'not_secret_full_one_time_value',
        }, statusCode: 201);
      });

      final dio = Dio()..httpClientAdapter = adapter;
      final repository = ApiKeysRepository(dio: dio);

      final created = await repository.createKey(
        name: '  Cursor MCP  ',
        scope: ApiKeyScope.readWrite,
        projectIds: ['11111111-1111-4111-8111-111111111111'],
        expiresInDays: 30,
      );

      expect(created.summary.id, 'key_new');
      expect(created.summary.scope, ApiKeyScope.readWrite);
      expect(created.rawKey, 'not_secret_full_one_time_value');
    });

    test('createKey rejects blank name without hitting network', () async {
      final adapter = _StubAdapter((_) async => _jsonResponse({}));
      final dio = Dio()..httpClientAdapter = adapter;
      final repository = ApiKeysRepository(dio: dio);

      await expectLater(
        () => repository.createKey(name: '   '),
        throwsA(isA<ArgumentError>()),
      );
      expect(adapter.requests, isEmpty);
    });

    test('revokeKey sends DELETE /agent-keys/:keyId', () async {
      final adapter = _StubAdapter((options) async {
        expect(options.method, 'DELETE');
        expect(options.path, '/agent-keys/key_1');
        return _jsonResponse({'deleted': true, 'id': 'key_1'});
      });

      final dio = Dio()..httpClientAdapter = adapter;
      final repository = ApiKeysRepository(dio: dio);

      await repository.revokeKey('key_1');
      expect(adapter.requests, hasLength(1));
    });

    test('maps DioException errors to ApiError', () async {
      final adapter = _StubAdapter(
        (_) async => _jsonResponse({'error': 'Rate limited'}, statusCode: 429),
      );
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
          'items': [
            {'id': '', 'name': 'Missing ID'},
            {'id': 123, 'name': 'Non-string ID'},
            {
              'id': 'key_valid',
              'name': 42,
              'start': null,
              'scope': 'read_only',
              'enabled': true,
              'created_at': '2026-12-20T10:00:00.000Z',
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
          'api_key': {'name': 'Bad Key'},
          'key': 'not_secret_without_id',
        }, statusCode: 201);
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
