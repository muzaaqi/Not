import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:drift/drift.dart' show DatabaseConnection;
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:not_mobile/core/api/api_providers.dart';
import 'package:not_mobile/core/database/app_database.dart';
import 'package:not_mobile/core/database/database_provider.dart';
import 'package:not_mobile/core/storage/storage_providers.dart';
import 'package:not_mobile/core/storage/token_storage.dart';
import 'package:not_mobile/features/auth/data/auth_models.dart';
import 'package:not_mobile/features/auth/data/auth_repository.dart';
import 'package:not_mobile/features/auth/providers/auth_controller.dart';

class MockTokenStorage extends Mock implements TokenStorage {}

class MockGoogleIdTokenProvider extends Mock implements GoogleIdTokenProvider {}

class _FakeAuthAdapter implements HttpClientAdapter {
  _FakeAuthAdapter(this._responder);

  final Future<ResponseBody> Function(RequestOptions options) _responder;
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
  late AppDatabase database;
  late MockTokenStorage tokenStorage;
  late MockGoogleIdTokenProvider googleProvider;

  setUp(() {
    database = AppDatabase(
      DatabaseConnection(
        NativeDatabase.memory(),
        closeStreamsSynchronously: true,
      ),
    );
    tokenStorage = MockTokenStorage();
    when(() => tokenStorage.clearToken()).thenAnswer((_) async {});
    when(() => tokenStorage.readCachedUserJson()).thenAnswer((_) async => null);
    when(() => tokenStorage.writeCachedUserJson(any()))
        .thenAnswer((_) async {});
    when(() => tokenStorage.clearCachedUserJson()).thenAnswer((_) async {});
    googleProvider = MockGoogleIdTokenProvider();
  });

  tearDown(() async {
    await database.close();
  });

  ProviderContainer createContainer(_FakeAuthAdapter adapter) {
    final dio = Dio(BaseOptions(baseUrl: 'https://api.example.com'));
    dio.httpClientAdapter = adapter;
    return ProviderContainer(
      overrides: [
        appDatabaseProvider.overrideWithValue(database),
        tokenStorageProvider.overrideWithValue(tokenStorage),
        dioProvider.overrideWithValue(dio),
        googleIdTokenProviderProvider.overrideWithValue(googleProvider),
      ],
    );
  }

  test('signInWithGoogle exchanges idToken and stores bearer token', () async {
    when(() => tokenStorage.readToken()).thenAnswer((_) async => null);
    when(() => tokenStorage.writeToken('tok_google')).thenAnswer((_) async {});
    when(() => googleProvider.getIdToken()).thenAnswer((_) async => 'gid_123');

    final adapter = _FakeAuthAdapter((options) async {
      if (options.path == '/api/auth/sign-in/social') {
        expect(options.data, {
          'provider': 'google',
          'idToken': {'token': 'gid_123'},
        });
        return ResponseBody.fromString(
          jsonEncode({
            'token': 'tok_google',
            'user': {
              'id': 'user_1',
              'email': 'pilot@example.com',
              'name': 'Pilot',
            },
          }),
          200,
          headers: {
            'content-type': ['application/json'],
            'set-auth-token': ['tok_google'],
          },
        );
      }
      throw StateError('Unexpected path: ${options.path}');
    });

    final container = createContainer(adapter);
    addTearDown(container.dispose);

    final initial = await container.read(authControllerProvider.future);
    expect(initial, isA<UnauthenticatedState>());

    await container.read(authControllerProvider.notifier).signInWithGoogle();
    final updated = await container.read(authControllerProvider.future);

    expect(updated, isA<AuthenticatedState>());
    final auth = updated as AuthenticatedState;
    expect(auth.user.email, 'pilot@example.com');
    expect(auth.isOfflineSession, isFalse);
    verify(() => tokenStorage.writeToken('tok_google')).called(1);
  });

  test(
    'stays authenticated offline when restoreSession hits network error',
    () async {
      when(() => tokenStorage.readToken())
          .thenAnswer((_) async => 'tok_cached');
      final now = DateTime.utc(2026, 12, 25, 10, 0);
      await database.upsertProject(
        id: 'proj_keep',
        name: 'Keep Me',
        isInbox: false,
        createdBy: 'human',
        version: 1,
        createdAt: now,
        updatedAt: now,
      );

      final adapter = _FakeAuthAdapter((options) async {
        throw DioException(
          requestOptions: options,
          type: DioExceptionType.connectionError,
        );
      });

      final container = createContainer(adapter);
      addTearDown(container.dispose);

      final state = await container.read(authControllerProvider.future);

      expect(state, isA<AuthenticatedState>());
      expect((state as AuthenticatedState).isOfflineSession, isTrue);
      verifyNever(() => tokenStorage.clearToken());
      expect(await database.getProjectById('proj_keep'), isNotNull);
    },
  );

  test('signOut clears token and wipes all local Drift tables', () async {
    when(() => tokenStorage.readToken()).thenAnswer((_) async => 'tok_live');
    when(() => tokenStorage.clearToken()).thenAnswer((_) async {});
    when(() => googleProvider.signOut()).thenAnswer((_) async {});
    final now = DateTime.utc(2026, 12, 25, 10, 0);
    await database.upsertProject(
      id: 'proj_wipe',
      name: 'Wipe Me',
      isInbox: false,
      createdBy: 'human',
      version: 1,
      createdAt: now,
      updatedAt: now,
    );

    final adapter = _FakeAuthAdapter((options) async {
      if (options.path == '/api/auth/get-session') {
        return ResponseBody.fromString(
          jsonEncode({
            'user': {
              'id': 'user_1',
              'email': 'pilot@example.com',
              'name': 'Pilot',
            },
          }),
          200,
          headers: {
            'content-type': ['application/json'],
          },
        );
      }
      if (options.path == '/api/auth/sign-out') {
        return ResponseBody.fromString(
          jsonEncode({'success': true}),
          200,
          headers: {
            'content-type': ['application/json'],
          },
        );
      }
      throw StateError('Unexpected path: ${options.path}');
    });

    final container = createContainer(adapter);
    addTearDown(container.dispose);

    final initial = await container.read(authControllerProvider.future);
    expect(initial, isA<AuthenticatedState>());

    await container.read(authControllerProvider.notifier).signOut();
    final afterSignOut = await container.read(authControllerProvider.future);

    expect(afterSignOut, isA<UnauthenticatedState>());
    verify(() => tokenStorage.clearToken()).called(1);
    expect(await database.watchProjects(includeArchived: true).first, isEmpty);
  });

  test(
    'unauthorizedHandlerProvider wipes Drift and signs out AuthController',
    () async {
      when(() => tokenStorage.readToken()).thenAnswer((_) async => 'tok_live');
      when(() => tokenStorage.clearToken()).thenAnswer((_) async {});
      final now = DateTime.utc(2026, 12, 25, 10, 0);
      await database.upsertProject(
        id: 'proj_401',
        name: 'Clear on 401',
        isInbox: false,
        createdBy: 'human',
        version: 1,
        createdAt: now,
        updatedAt: now,
      );

      final adapter = _FakeAuthAdapter((options) async {
        return ResponseBody.fromString(
          jsonEncode({
            'user': {
              'id': 'user_1',
              'email': 'pilot@example.com',
              'name': 'Pilot',
            },
          }),
          200,
          headers: {
            'content-type': ['application/json'],
          },
        );
      });

      final container = createContainer(adapter);
      addTearDown(container.dispose);

      final initial = await container.read(authControllerProvider.future);
      expect(initial, isA<AuthenticatedState>());

      await container.read(unauthorizedHandlerProvider)();

      final afterUnauthorized = await container.read(
        authControllerProvider.future,
      );
      expect(afterUnauthorized, isA<UnauthenticatedState>());
      expect(
        await database.watchProjects(includeArchived: true).first,
        isEmpty,
      );
    },
  );

  test(
    'signInWithGoogle does not persist token when user payload is malformed',
    () async {
      when(() => tokenStorage.readToken()).thenAnswer((_) async => null);
      when(() => googleProvider.getIdToken())
          .thenAnswer((_) async => 'gid_bad');

      final adapter = _FakeAuthAdapter((options) async {
        return ResponseBody.fromString(
          jsonEncode({'token': 'tok_should_not_save', 'user': 'invalid'}),
          200,
          headers: {
            'content-type': ['application/json'],
            'set-auth-token': ['tok_should_not_save'],
          },
        );
      });

      final container = createContainer(adapter);
      addTearDown(container.dispose);

      await container.read(authControllerProvider.future);
      await container.read(authControllerProvider.notifier).signInWithGoogle();

      verifyNever(() => tokenStorage.writeToken('tok_should_not_save'));
    },
  );

  test(
    'restoreSession wipes leftover local DB when token is missing',
    () async {
      when(() => tokenStorage.readToken()).thenAnswer((_) async => null);
      final now = DateTime.utc(2026, 12, 25, 10, 0);
      await database.upsertProject(
        id: 'proj_leftover',
        name: 'Leftover',
        isInbox: false,
        createdBy: 'human',
        version: 1,
        createdAt: now,
        updatedAt: now,
      );

      final adapter = _FakeAuthAdapter(
        (_) async => ResponseBody.fromString('{}', 200),
      );
      final container = createContainer(adapter);
      addTearDown(container.dispose);

      final state = await container.read(authControllerProvider.future);
      expect(state, isA<UnauthenticatedState>());
      expect(
        await database.watchProjects(includeArchived: true).first,
        isEmpty,
      );
    },
  );

  test('offline restoreSession returns cached AuthUser metadata', () async {
    when(() => tokenStorage.readToken()).thenAnswer((_) async => 'tok_cached');
    when(() => tokenStorage.readCachedUserJson()).thenAnswer(
      (_) async => jsonEncode({
        'id': 'user_42',
        'email': 'pilot@example.com',
        'name': 'Zaki Pilot',
        'image': null,
      }),
    );

    final adapter = _FakeAuthAdapter((options) async {
      throw DioException(
        requestOptions: options,
        type: DioExceptionType.connectionError,
      );
    });
    final container = createContainer(adapter);
    addTearDown(container.dispose);

    final state = await container.read(authControllerProvider.future);
    expect(state, isA<AuthenticatedState>());
    final auth = state as AuthenticatedState;
    expect(auth.isOfflineSession, isTrue);
    expect(auth.user.id, 'user_42');
    expect(auth.user.name, 'Zaki Pilot');
    expect(auth.user.email, 'pilot@example.com');
  });

  test(
    'online restoreSession wipes local DB when user id mismatches cached owner',
    () async {
      when(() => tokenStorage.readToken())
          .thenAnswer((_) async => 'tok_switch');
      when(() => tokenStorage.readCachedUserJson()).thenAnswer(
        (_) async => jsonEncode({
          'id': 'user_a',
          'email': 'a@example.com',
          'name': 'User A',
        }),
      );
      final now = DateTime.utc(2026, 12, 25, 10, 0);
      await database.upsertProject(
        id: 'proj_user_a',
        name: 'User A Data',
        isInbox: false,
        createdBy: 'human',
        version: 1,
        createdAt: now,
        updatedAt: now,
      );

      final adapter = _FakeAuthAdapter((options) async {
        return ResponseBody.fromString(
          jsonEncode({
            'user': {
              'id': 'user_b',
              'email': 'b@example.com',
              'name': 'User B',
            },
          }),
          200,
          headers: {
            'content-type': ['application/json'],
          },
        );
      });
      final container = createContainer(adapter);
      addTearDown(container.dispose);

      final state = await container.read(authControllerProvider.future);
      expect((state as AuthenticatedState).user.id, 'user_b');
      expect(
        await database.watchProjects(includeArchived: true).first,
        isEmpty,
      );
    },
  );
}
