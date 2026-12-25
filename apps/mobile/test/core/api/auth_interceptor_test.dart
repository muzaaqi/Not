import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:not_mobile/core/api/auth_interceptor.dart';
import 'package:not_mobile/core/storage/token_storage.dart';

class MockTokenStorage extends Mock implements TokenStorage {}

class _FakeAdapter implements HttpClientAdapter {
  _FakeAdapter(this._responder);

  final ResponseBody Function(RequestOptions options) _responder;
  RequestOptions? lastRequest;

  @override
  void close({bool force = false}) {}

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    lastRequest = options;
    return _responder(options);
  }
}

void main() {
  late MockTokenStorage tokenStorage;
  late int unauthorizedCalls;

  setUp(() {
    tokenStorage = MockTokenStorage();
    unauthorizedCalls = 0;
  });

  Dio createDio(_FakeAdapter adapter) {
    final dio = Dio(BaseOptions(baseUrl: 'https://api.example.com'));
    dio.httpClientAdapter = adapter;
    dio.interceptors.add(
      AuthInterceptor(
        tokenStorage: tokenStorage,
        onUnauthorized: () async {
          unauthorizedCalls += 1;
        },
      ),
    );
    return dio;
  }

  test('attaches bearer token when storage returns one', () async {
    when(() => tokenStorage.readToken()).thenAnswer((_) async => 'tok_abc');
    final adapter = _FakeAdapter(
      (_) => ResponseBody.fromString(jsonEncode({'ok': true}), 200),
    );
    final dio = createDio(adapter);

    await dio.get<Object?>('/projects');

    expect(adapter.lastRequest?.headers['Authorization'], 'Bearer tok_abc');
  });

  test('preserves explicit Authorization header on request', () async {
    final adapter = _FakeAdapter(
      (_) => ResponseBody.fromString(jsonEncode({'ok': true}), 200),
    );
    final dio = createDio(adapter);

    await dio.get<Object?>(
      '/projects',
      options: Options(headers: {'Authorization': 'Bearer not_override'}),
    );

    expect(
      adapter.lastRequest?.headers['Authorization'],
      'Bearer not_override',
    );
    verifyNever(() => tokenStorage.readToken());
  });

  test(
    'persists refreshed token from set-auth-token response header',
    () async {
      when(() => tokenStorage.readToken()).thenAnswer((_) async => null);
      when(() => tokenStorage.writeToken('tok_fresh')).thenAnswer((_) async {});
      final adapter = _FakeAdapter(
        (_) => ResponseBody.fromString(
          jsonEncode({'ok': true}),
          200,
          headers: {
            'set-auth-token': ['tok_fresh'],
          },
        ),
      );
      final dio = createDio(adapter);

      await dio.get<Object?>('/projects');

      verify(() => tokenStorage.writeToken('tok_fresh')).called(1);
    },
  );

  test('clears token and notifies once on 401 response', () async {
    when(() => tokenStorage.readToken()).thenAnswer((_) async => 'tok_old');
    when(() => tokenStorage.clearToken()).thenAnswer((_) async {});
    final adapter = _FakeAdapter(
      (_) =>
          ResponseBody.fromString(jsonEncode({'message': 'Unauthorized'}), 401),
    );
    final dio = createDio(adapter);

    await expectLater(
      dio.get<Object?>('/projects'),
      throwsA(isA<DioException>()),
    );

    verify(() => tokenStorage.clearToken()).called(1);
    expect(unauthorizedCalls, 1);
  });

  test(
    'does not wipe session on 401 from sign-in endpoint or stale token',
    () async {
      when(() => tokenStorage.readToken()).thenAnswer((_) async => 'tok_new');
      final adapter = _FakeAdapter(
        (_) => ResponseBody.fromString(
          jsonEncode({'message': 'Unauthorized'}),
          401,
        ),
      );
      final dio = createDio(adapter);

      await expectLater(
        dio.post<Object?>('/api/auth/sign-in/social'),
        throwsA(isA<DioException>()),
      );
      await expectLater(
        dio.get<Object?>(
          '/projects',
          options: Options(headers: {'Authorization': 'Bearer tok_old'}),
        ),
        throwsA(isA<DioException>()),
      );

      verifyNever(() => tokenStorage.clearToken());
      expect(unauthorizedCalls, 0);
    },
  );

  test(
    'does not attach bearer token or persist set-auth-token on foreign origin',
    () async {
      when(() => tokenStorage.readToken())
          .thenAnswer((_) async => 'tok_secret');
      final adapter = _FakeAdapter(
        (_) => ResponseBody.fromString(
          jsonEncode({'ok': true}),
          200,
          headers: {
            'set-auth-token': ['tok_evil'],
          },
        ),
      );
      final dio = createDio(adapter);

      await dio.get<Object?>('https://other.example.com/data');

      expect(adapter.lastRequest?.headers['Authorization'], isNull);
      verifyNever(() => tokenStorage.writeToken('tok_evil'));
    },
  );

  test(
    'does not auto-save set-auth-token on sign-in route before payload check',
    () async {
      when(() => tokenStorage.readToken()).thenAnswer((_) async => null);
      final adapter = _FakeAdapter(
        (_) => ResponseBody.fromString(
          jsonEncode({'ok': true}),
          200,
          headers: {
            'set-auth-token': ['tok_unverified'],
          },
        ),
      );
      final dio = createDio(adapter);

      await dio.post<Object?>('/api/auth/sign-in/social');

      verifyNever(() => tokenStorage.writeToken('tok_unverified'));
    },
  );
}
