import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';
import 'package:not_mobile/core/router/app_shell.dart';
import 'package:not_mobile/core/strings/app_strings.dart';
import 'package:not_mobile/core/sync/connectivity_provider.dart';
import 'package:not_mobile/core/sync/sync_engine.dart';
import 'package:not_mobile/core/sync/sync_providers.dart';
import 'package:not_mobile/core/sync/sync_status.dart';
import 'package:not_mobile/core/theme/theme.dart';
import 'package:not_mobile/features/auth/data/auth_models.dart';
import 'package:not_mobile/features/auth/providers/auth_controller.dart';
import 'package:not_mobile/features/auth/ui/welcome_sign_in_screen.dart';
import 'package:not_mobile/features/projects/data/project_model.dart';
import 'package:not_mobile/features/projects/data/project_task_counts.dart';
import 'package:not_mobile/features/projects/data/sample_project_seeder.dart';
import 'package:not_mobile/features/projects/providers/projects_providers.dart';
import 'package:not_mobile/main.dart';

class _MockSyncEngine extends Mock implements SyncEngine {}

class _MockSampleProjectSeeder extends Mock implements SampleProjectSeeder {}

class _StaticAuthController extends AuthController {
  _StaticAuthController(this._initialState);

  final AuthState _initialState;

  @override
  Future<AuthState> build() async => _initialState;

  void setAuthState(AuthState next) {
    state = AsyncValue.data(next);
  }
}

void main() {
  testWidgets(
    'configures NotTheme, app title, and shows WelcomeSignInScreen when unauthenticated',
    (tester) async {
      final connectivityController = StreamController<bool>.broadcast();
      addTearDown(connectivityController.close);
      final mockSyncEngine = _MockSyncEngine();
      when(() => mockSyncEngine.syncNow()).thenAnswer((_) async {});
      when(() => mockSyncEngine.watchStatus())
          .thenAnswer((_) => Stream.value(const SyncStatus()));

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            authControllerProvider.overrideWith(
              () => _StaticAuthController(const AuthState.unauthenticated()),
            ),
            connectivityStatusProvider.overrideWith(
              (ref) => connectivityController.stream,
            ),
            syncEngineProvider.overrideWithValue(mockSyncEngine),
            syncStatusProvider.overrideWith(
              (ref) => Stream.value(const SyncStatus()),
            ),
            projectsStreamProvider(includeArchived: true)
                .overrideWith((ref) => Stream.value(const <Project>[])),
            projectTaskCountsProvider.overrideWith(
              (ref) => Stream.value(const <String, ProjectTaskCounts>{}),
            ),
          ],
          child: const MainApp(),
        ),
      );
      await tester.pumpAndSettle();

      final app = tester.widget<MaterialApp>(find.byType(MaterialApp));
      expect(app.title, AppStrings.appName);
      expect(app.themeMode, ThemeMode.system);
      expect(
        app.theme?.colorScheme.primary,
        NotTheme.light().colorScheme.primary,
      );
      expect(
        app.darkTheme?.colorScheme.primary,
        NotTheme.dark().colorScheme.primary,
      );
      expect(find.byType(WelcomeSignInScreen), findsOneWidget);

      connectivityController.add(false);
      await tester.pump();
      connectivityController.add(true);
      await tester.pump();
      verifyNever(() => mockSyncEngine.syncNow());
    },
  );

  testWidgets(
    'shows AppShell when authenticated and triggers syncNow on reconnect',
    (tester) async {
      final connectivityController = StreamController<bool>.broadcast();
      addTearDown(connectivityController.close);
      final mockSyncEngine = _MockSyncEngine();
      final mockSeeder = _MockSampleProjectSeeder();
      when(() => mockSyncEngine.syncNow()).thenAnswer((_) async {});
      when(() => mockSyncEngine.currentStatus).thenReturn(
        SyncStatus(isOnline: true, lastSyncedAt: DateTime.utc(2026, 12, 26)),
      );
      when(() => mockSyncEngine.watchStatus())
          .thenAnswer((_) => Stream.value(const SyncStatus()));
      when(() => mockSeeder.seedIfFirstRun(userId: any(named: 'userId')))
          .thenAnswer((_) async => false);

      const user = AuthUser(
        id: 'user-1',
        email: 'pilot@example.com',
        name: 'Pilot',
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            authControllerProvider.overrideWith(
              () => _StaticAuthController(const AuthState.authenticated(user)),
            ),
            connectivityStatusProvider.overrideWith(
              (ref) => connectivityController.stream,
            ),
            syncEngineProvider.overrideWithValue(mockSyncEngine),
            sampleProjectSeederProvider.overrideWithValue(mockSeeder),
            syncStatusProvider.overrideWith(
              (ref) => Stream.value(const SyncStatus()),
            ),
            projectsStreamProvider(includeArchived: true)
                .overrideWith((ref) => Stream.value(const <Project>[])),
            projectTaskCountsProvider.overrideWith(
              (ref) => Stream.value(const <String, ProjectTaskCounts>{}),
            ),
          ],
          child: const MainApp(),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byType(AppShell), findsOneWidget);
      verify(() => mockSeeder.seedIfFirstRun(userId: 'user-1')).called(1);
      clearInteractions(mockSyncEngine);

      connectivityController.add(false);
      await tester.pump();
      verifyNever(() => mockSyncEngine.syncNow());

      connectivityController.addError(Exception('stream blip'));
      await tester.pump();
      verifyNever(() => mockSyncEngine.syncNow());

      connectivityController.add(true);
      await tester.pump();
      verify(() => mockSyncEngine.syncNow()).called(1);
    },
  );

  testWidgets(
    'skips SampleProjectSeeder when initial sync failed or never completed',
    (tester) async {
      final connectivityController = StreamController<bool>.broadcast();
      addTearDown(connectivityController.close);
      final mockSyncEngine = _MockSyncEngine();
      final mockSeeder = _MockSampleProjectSeeder();
      when(() => mockSyncEngine.syncNow()).thenAnswer((_) async {});
      when(() => mockSyncEngine.currentStatus).thenReturn(
        const SyncStatus(
          isOnline: true,
          lastError: 'Server error',
          lastSyncedAt: null,
        ),
      );
      when(() => mockSyncEngine.watchStatus())
          .thenAnswer((_) => Stream.value(const SyncStatus()));
      when(() => mockSeeder.seedIfFirstRun(userId: any(named: 'userId')))
          .thenAnswer((_) async => false);

      const user = AuthUser(
        id: 'user-returning',
        email: 'returning@example.com',
        name: 'Returning',
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            authControllerProvider.overrideWith(
              () => _StaticAuthController(const AuthState.authenticated(user)),
            ),
            connectivityStatusProvider.overrideWith(
              (ref) => connectivityController.stream,
            ),
            syncEngineProvider.overrideWithValue(mockSyncEngine),
            sampleProjectSeederProvider.overrideWithValue(mockSeeder),
            syncStatusProvider.overrideWith(
              (ref) => Stream.value(const SyncStatus()),
            ),
            projectsStreamProvider(includeArchived: true)
                .overrideWith((ref) => Stream.value(const <Project>[])),
            projectTaskCountsProvider.overrideWith(
              (ref) => Stream.value(const <String, ProjectTaskCounts>{}),
            ),
          ],
          child: const MainApp(),
        ),
      );
      await tester.pumpAndSettle();

      verify(() => mockSyncEngine.syncNow()).called(1);
      verifyNever(
        () => mockSeeder.seedIfFirstRun(userId: any(named: 'userId')),
      );
    },
  );

  testWidgets('aborts SampleProjectSeeder when user signs out mid-sync', (
    tester,
  ) async {
    final connectivityController = StreamController<bool>.broadcast();
    addTearDown(connectivityController.close);
    final syncCompleter = Completer<void>();
    final mockSyncEngine = _MockSyncEngine();
    final mockSeeder = _MockSampleProjectSeeder();
    final authController = _StaticAuthController(
      const AuthState.authenticated(
        AuthUser(id: 'user-a', email: 'a@example.com', name: 'User A'),
      ),
    );
    when(() => mockSyncEngine.syncNow())
        .thenAnswer((_) => syncCompleter.future);
    when(() => mockSyncEngine.currentStatus).thenReturn(
      SyncStatus(isOnline: true, lastSyncedAt: DateTime.utc(2026, 12, 26)),
    );
    when(() => mockSyncEngine.watchStatus())
        .thenAnswer((_) => Stream.value(const SyncStatus()));
    when(() => mockSeeder.seedIfFirstRun(userId: any(named: 'userId')))
        .thenAnswer((_) async => false);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authControllerProvider.overrideWith(() => authController),
          connectivityStatusProvider.overrideWith(
            (ref) => connectivityController.stream,
          ),
          syncEngineProvider.overrideWithValue(mockSyncEngine),
          sampleProjectSeederProvider.overrideWithValue(mockSeeder),
          syncStatusProvider.overrideWith(
            (ref) => Stream.value(const SyncStatus()),
          ),
          projectsStreamProvider(includeArchived: true)
              .overrideWith((ref) => Stream.value(const <Project>[])),
          projectTaskCountsProvider.overrideWith(
            (ref) => Stream.value(const <String, ProjectTaskCounts>{}),
          ),
        ],
        child: const MainApp(),
      ),
    );
    await tester.pump();
    await tester.pump();

    authController.setAuthState(const AuthState.unauthenticated());
    syncCompleter.complete();
    await tester.pumpAndSettle();

    verifyNever(() => mockSeeder.seedIfFirstRun(userId: any(named: 'userId')));
  });
}
