import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:not_mobile/core/router/app_router.dart';
import 'package:not_mobile/core/router/app_routes.dart';
import 'package:not_mobile/core/router/app_shell.dart';
import 'package:not_mobile/core/strings/app_strings.dart';
import 'package:not_mobile/core/sync/sync_providers.dart';
import 'package:not_mobile/core/sync/sync_status.dart';
import 'package:not_mobile/core/theme/theme.dart';
import 'package:not_mobile/core/widgets/widgets.dart';
import 'package:not_mobile/features/auth/data/auth_models.dart';
import 'package:not_mobile/features/auth/providers/auth_controller.dart';
import 'package:not_mobile/features/auth/ui/splash_screen.dart';
import 'package:not_mobile/features/auth/ui/welcome_sign_in_screen.dart';
import 'package:not_mobile/features/notes/data/note_model.dart';
import 'package:not_mobile/features/notes/providers/notes_providers.dart';
import 'package:not_mobile/features/notes/ui/note_editor_screen.dart';
import 'package:not_mobile/features/projects/data/project_model.dart';
import 'package:not_mobile/features/projects/data/project_task_counts.dart';
import 'package:not_mobile/features/projects/providers/projects_providers.dart';
import 'package:not_mobile/features/settings/data/api_key_model.dart';
import 'package:not_mobile/features/settings/providers/settings_providers.dart';
import 'package:not_mobile/features/settings/ui/settings_screen.dart';
import 'package:not_mobile/features/tasks/data/task_model.dart';
import 'package:not_mobile/features/tasks/providers/tasks_providers.dart';
import 'package:not_mobile/features/tasks/ui/project_board_screen.dart';

class _ControlledAuthController extends AuthController {
  _ControlledAuthController(this._loader, {this._onSignIn});

  final Future<AuthState> Function() _loader;
  final Future<AuthState> Function()? _onSignIn;

  @override
  Future<AuthState> build() => _loader();

  @override
  Future<void> signInWithGoogle() async {
    state = const AsyncValue.loading();
    final handler = _onSignIn;
    if (handler == null) {
      state = const AsyncValue.data(AuthState.unauthenticated());
      return;
    }
    state = await AsyncValue.guard(handler);
  }

  @override
  Future<void> signOut() async {
    state = const AsyncValue.data(AuthState.unauthenticated());
  }
}

void main() {
  testWidgets(
    'stays on /splash while loading then redirects to /welcome when unauthenticated',
    (tester) async {
      final completer = Completer<AuthState>();

      final container = ProviderContainer(
        overrides: [
          authControllerProvider.overrideWith(
            () => _ControlledAuthController(() => completer.future),
          ),
          syncStatusProvider.overrideWith(
            (ref) => Stream.value(const SyncStatus()),
          ),
          projectsStreamProvider(includeArchived: true)
              .overrideWith((ref) => Stream.value(const <Project>[])),
          projectsStreamProvider(includeArchived: false)
              .overrideWith((ref) => Stream.value(const <Project>[])),
          projectTaskCountsProvider.overrideWith(
            (ref) => Stream.value(const <String, ProjectTaskCounts>{}),
          ),
        ],
      );
      addTearDown(container.dispose);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp.router(
            theme: NotTheme.light(),
            routerConfig: container.read(appRouterProvider),
          ),
        ),
      );
      await tester.pump();

      expect(find.byType(SplashScreen), findsOneWidget);

      completer.complete(const AuthState.unauthenticated());
      await tester.pumpAndSettle();

      expect(find.byType(WelcomeSignInScreen), findsOneWidget);
    },
  );

  testWidgets('redirects to /welcome when auth restoration errors', (
    tester,
  ) async {
    final container = ProviderContainer(
      overrides: [
        authControllerProvider.overrideWith(
          () => _ControlledAuthController(
            () async => throw Exception('storage error'),
          ),
        ),
        syncStatusProvider.overrideWith(
          (ref) => Stream.value(const SyncStatus()),
        ),
      ],
    );
    addTearDown(container.dispose);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp.router(
          theme: NotTheme.light(),
          routerConfig: container.read(appRouterProvider),
        ),
      ),
    );
    await tester.pump();
    await tester.pump();

    expect(find.byType(WelcomeSignInScreen), findsOneWidget);
    expect(find.text(AppStrings.signInFailed), findsOneWidget);
    expect(find.byType(CircularProgressIndicator), findsNothing);
  });

  testWidgets(
    'routes cached offline session to /projects and keeps same GoRouter on sign-out',
    (tester) async {
      const user = AuthUser(
        id: 'user-1',
        email: 'pilot@example.com',
        name: 'Pilot',
      );
      final container = ProviderContainer(
        overrides: [
          authControllerProvider.overrideWith(
            () => _ControlledAuthController(
              () async =>
                  const AuthState.authenticated(user, isOfflineSession: true),
            ),
          ),
          syncStatusProvider.overrideWith(
            (ref) => Stream.value(const SyncStatus(isOnline: false)),
          ),
          projectsStreamProvider(includeArchived: true)
              .overrideWith((ref) => Stream.value(const <Project>[])),
          projectTaskCountsProvider.overrideWith(
            (ref) => Stream.value(const <String, ProjectTaskCounts>{}),
          ),
          activeTasksProvider.overrideWith(
            (ref) => Stream.value(const <ActiveTask>[]),
          ),
          allSubtaskCountsProvider.overrideWith(
            (ref) => Stream.value(const <String, ({int total, int done})>{}),
          ),
          allTaskLinkCountsProvider.overrideWith(
            (ref) => Stream.value(const <String, int>{}),
          ),
          recentNotesProvider(includeArchivedProjects: false)
              .overrideWith((ref) => Stream.value(const <NoteSummary>[])),
          allNoteLinkCountsProvider.overrideWith(
            (ref) => Stream.value(const <String, int>{}),
          ),
        ],
      );
      addTearDown(container.dispose);

      final initialRouter = container.read(appRouterProvider);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp.router(
            theme: NotTheme.light(),
            routerConfig: initialRouter,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byType(AppShell), findsOneWidget);
      expect(find.byType(NotFloatingNav), findsOneWidget);

      await tester.tap(find.text(AppStrings.navActive));
      await tester.pumpAndSettle();
      expect(find.text(AppStrings.emptyActiveTitle), findsOneWidget);

      await tester.tap(find.text(AppStrings.navNotes));
      await tester.pumpAndSettle();
      expect(find.text(AppStrings.emptyNotesTitle), findsOneWidget);

      await container.read(authControllerProvider.notifier).signOut();
      await tester.pumpAndSettle();

      expect(find.byType(WelcomeSignInScreen), findsOneWidget);
      expect(
        identical(container.read(appRouterProvider), initialRouter),
        isTrue,
      );

      initialRouter.go(AppRoutes.projects);
      await tester.pumpAndSettle();
      expect(find.byType(WelcomeSignInScreen), findsOneWidget);
    },
  );

  testWidgets(
    'stays on /welcome during signInWithGoogle loading then enters AppShell',
    (tester) async {
      final signInCompleter = Completer<AuthState>();
      const user = AuthUser(
        id: 'user-1',
        email: 'pilot@example.com',
        name: 'Pilot',
      );
      final container = ProviderContainer(
        overrides: [
          authControllerProvider.overrideWith(
            () => _ControlledAuthController(
              () async => const AuthState.unauthenticated(),
              onSignIn: () => signInCompleter.future,
            ),
          ),
          syncStatusProvider.overrideWith(
            (ref) => Stream.value(const SyncStatus()),
          ),
          projectsStreamProvider(includeArchived: true)
              .overrideWith((ref) => Stream.value(const <Project>[])),
          projectsStreamProvider(includeArchived: false)
              .overrideWith((ref) => Stream.value(const <Project>[])),
          projectTaskCountsProvider.overrideWith(
            (ref) => Stream.value(const <String, ProjectTaskCounts>{}),
          ),
        ],
      );
      addTearDown(container.dispose);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp.router(
            theme: NotTheme.light(),
            routerConfig: container.read(appRouterProvider),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text(AppStrings.signInWithGoogle));
      await tester.pump();

      expect(find.byType(WelcomeSignInScreen), findsOneWidget);
      expect(find.byType(SplashScreen), findsNothing);
      expect(find.byType(CircularProgressIndicator), findsOneWidget);

      signInCompleter.complete(const AuthState.authenticated(user));
      await tester.pumpAndSettle();

      expect(find.byType(AppShell), findsOneWidget);
    },
  );

  for (final (label, theme) in [
    ('Light', NotTheme.light()),
    ('Dark', NotTheme.dark()),
  ]) {
    testWidgets(
      'AppShell with offline banner fits 360x800 at 1.3x scale in $label',
      (tester) async {
        tester.view.physicalSize = const Size(360, 800);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        const user = AuthUser(
          id: 'user-1',
          email: 'pilot@example.com',
          name: 'Pilot',
        );
        final container = ProviderContainer(
          overrides: [
            authControllerProvider.overrideWith(
              () => _ControlledAuthController(
                () async => const AuthState.authenticated(user),
              ),
            ),
            syncStatusProvider.overrideWith(
              (ref) => Stream.value(
                const SyncStatus(isOnline: false, pendingCount: 3),
              ),
            ),
            projectsStreamProvider(includeArchived: true)
                .overrideWith((ref) => Stream.value(const <Project>[])),
            projectTaskCountsProvider.overrideWith(
              (ref) => Stream.value(const <String, ProjectTaskCounts>{}),
            ),
          ],
        );
        addTearDown(container.dispose);

        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: MaterialApp.router(
              theme: theme,
              builder: (context, child) {
                return MediaQuery(
                  data: const MediaQueryData(
                    size: Size(360, 800),
                    textScaler: TextScaler.linear(1.3),
                  ),
                  child: child!,
                );
              },
              routerConfig: container.read(appRouterProvider),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.byType(AppShell), findsOneWidget);
        expect(find.byType(NotOfflineBanner), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );
  }

  testWidgets(
    'AppShell floating add button opens Create project on Projects and Quick capture on Active',
    (tester) async {
      const user = AuthUser(
        id: 'user-1',
        email: 'pilot@example.com',
        name: 'Pilot',
      );
      final container = ProviderContainer(
        overrides: [
          authControllerProvider.overrideWith(
            () => _ControlledAuthController(
              () async => const AuthState.authenticated(user),
            ),
          ),
          syncStatusProvider.overrideWith(
            (ref) => Stream.value(const SyncStatus()),
          ),
          projectsStreamProvider(includeArchived: true)
              .overrideWith((ref) => Stream.value(const <Project>[])),
          projectsStreamProvider(includeArchived: false)
              .overrideWith((ref) => Stream.value(const <Project>[])),
          projectTaskCountsProvider.overrideWith(
            (ref) => Stream.value(const <String, ProjectTaskCounts>{}),
          ),
          activeTasksProvider.overrideWith(
            (ref) => Stream.value(const <ActiveTask>[]),
          ),
          allSubtaskCountsProvider.overrideWith(
            (ref) => Stream.value(const <String, ({int total, int done})>{}),
          ),
          allTaskLinkCountsProvider.overrideWith(
            (ref) => Stream.value(const <String, int>{}),
          ),
        ],
      );
      addTearDown(container.dispose);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp.router(
            theme: NotTheme.light(),
            routerConfig: container.read(appRouterProvider),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(
        find.descendant(
          of: find.byType(NotFloatingNav),
          matching: find.bySemanticsLabel(AppStrings.createProject),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text(AppStrings.projectNameLabel), findsOneWidget);

      await tester.tap(find.text(AppStrings.cancel));
      await tester.pumpAndSettle();

      await tester.tap(find.text(AppStrings.navActive));
      await tester.pumpAndSettle();

      await tester.tap(
        find.descendant(
          of: find.byType(NotFloatingNav),
          matching: find.bySemanticsLabel(AppStrings.addTask),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text(AppStrings.taskTitleLabel), findsOneWidget);
      expect(find.text(AppStrings.quickCapture), findsOneWidget);
    },
  );

  testWidgets(
    'floating add button opens QuickCaptureSheet after tapping a project card',
    (tester) async {
      const user = AuthUser(
        id: 'user-1',
        email: 'pilot@example.com',
        name: 'Pilot',
      );
      final now = DateTime.utc(2026, 12, 26, 8, 0);
      final project = Project(
        id: 'proj_app',
        name: 'Not App',
        isInbox: false,
        createdBy: 'human',
        version: 1,
        createdAt: now,
        updatedAt: now,
      );
      final container = ProviderContainer(
        overrides: [
          authControllerProvider.overrideWith(
            () => _ControlledAuthController(
              () async => const AuthState.authenticated(user),
            ),
          ),
          syncStatusProvider.overrideWith(
            (ref) => Stream.value(const SyncStatus()),
          ),
          projectsStreamProvider(includeArchived: true)
              .overrideWith((ref) => Stream.value([project])),
          projectsStreamProvider(includeArchived: false)
              .overrideWith((ref) => Stream.value([project])),
          projectTaskCountsProvider.overrideWith(
            (ref) => Stream.value(const <String, ProjectTaskCounts>{}),
          ),
          projectTasksProvider('proj_app')
              .overrideWith((ref) => Stream.value(const <Task>[])),
          projectTaskLinkCountsProvider('proj_app')
              .overrideWith((ref) => Stream.value(const <String, int>{})),
        ],
      );
      addTearDown(container.dispose);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp.router(
            theme: NotTheme.light(),
            routerConfig: container.read(appRouterProvider),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Not App'));
      await tester.pumpAndSettle();

      await tester.tap(
        find.descendant(
          of: find.byType(NotFloatingNav),
          matching: find.bySemanticsLabel(AppStrings.addTask),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text(AppStrings.taskTitleLabel), findsOneWidget);
      expect(find.text(AppStrings.descriptionLabel), findsOneWidget);
      expect(find.text(AppStrings.subtasksLabel), findsOneWidget);
      expect(find.text(AppStrings.linkedNotesLabel), findsOneWidget);
      expect(find.text(AppStrings.projectLabel), findsNothing);
      expect(find.text(AppStrings.projectNameLabel), findsNothing);
    },
  );

  testWidgets(
    'tapping project header on Active tab navigates to ProjectBoardScreen',
    (tester) async {
      const user = AuthUser(
        id: 'user-1',
        email: 'pilot@example.com',
        name: 'Pilot',
      );
      final now = DateTime.utc(2026, 12, 26, 9, 0);
      final project = Project(
        id: 'proj_app',
        name: 'Not App',
        isInbox: false,
        createdBy: 'human',
        version: 1,
        createdAt: now,
        updatedAt: now,
      );
      final activeTask = ActiveTask(
        task: Task(
          id: 'task_doing_1',
          projectId: 'proj_app',
          title: 'Build Active view',
          status: TaskStatus.doing,
          description: 'Group tasks by project',
          position: 1024,
          createdBy: 'human',
          version: 1,
          createdAt: now,
          updatedAt: now,
        ),
        projectName: 'Not App',
      );
      final container = ProviderContainer(
        overrides: [
          authControllerProvider.overrideWith(
            () => _ControlledAuthController(
              () async => const AuthState.authenticated(user),
            ),
          ),
          syncStatusProvider.overrideWith(
            (ref) => Stream.value(const SyncStatus()),
          ),
          projectsStreamProvider(includeArchived: true)
              .overrideWith((ref) => Stream.value([project])),
          projectsStreamProvider(includeArchived: false)
              .overrideWith((ref) => Stream.value([project])),
          projectTaskCountsProvider.overrideWith(
            (ref) => Stream.value(const <String, ProjectTaskCounts>{}),
          ),
          activeTasksProvider.overrideWith((ref) => Stream.value([activeTask])),
          allSubtaskCountsProvider.overrideWith(
            (ref) => Stream.value(const <String, ({int total, int done})>{}),
          ),
          allTaskLinkCountsProvider.overrideWith(
            (ref) => Stream.value(const <String, int>{}),
          ),
          projectTasksProvider('proj_app')
              .overrideWith((ref) => Stream.value([activeTask.task])),
          projectTaskLinkCountsProvider('proj_app')
              .overrideWith((ref) => Stream.value(const <String, int>{})),
        ],
      );
      addTearDown(container.dispose);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp.router(
            theme: NotTheme.light(),
            routerConfig: container.read(appRouterProvider),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text(AppStrings.navActive));
      await tester.pumpAndSettle();
      expect(find.text('Build Active view'), findsOneWidget);

      await tester.tap(find.text('Not App'));
      await tester.pumpAndSettle();

      expect(find.byType(ProjectBoardScreen), findsOneWidget);
      await tester.tap(
        find.descendant(
          of: find.byType(NotFloatingNav),
          matching: find.bySemanticsLabel(AppStrings.addTask),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text(AppStrings.taskTitleLabel), findsOneWidget);
      expect(find.text(AppStrings.descriptionLabel), findsOneWidget);
      expect(find.text(AppStrings.subtasksLabel), findsOneWidget);
      expect(find.text(AppStrings.quickCapture), findsNothing);
      expect(find.text(AppStrings.projectLabel), findsNothing);
    },
  );

  testWidgets(
    'navigates from Notes tab to NoteEditorScreen without floating nav',
    (tester) async {
      const user = AuthUser(
        id: 'user-1',
        email: 'pilot@example.com',
        name: 'Pilot',
      );
      final now = DateTime.utc(2026, 12, 26, 10, 0);
      final project = Project(
        id: 'proj_app',
        name: 'Not App',
        isInbox: false,
        createdBy: 'human',
        version: 1,
        createdAt: now,
        updatedAt: now,
      );
      final summary = NoteSummary(
        id: 'note_1',
        projectId: 'proj_app',
        title: 'Architecture Notes',
        bodyPreview: '# Overview',
        createdBy: 'human',
        version: 1,
        createdAt: now,
        updatedAt: now,
      );
      final detail = NoteDetail(
        id: 'note_1',
        projectId: 'proj_app',
        title: 'Architecture Notes',
        bodyMarkdown: '# Overview',
        createdBy: 'human',
        version: 1,
        createdAt: now,
        updatedAt: now,
      );
      final container = ProviderContainer(
        overrides: [
          authControllerProvider.overrideWith(
            () => _ControlledAuthController(
              () async => const AuthState.authenticated(user),
            ),
          ),
          syncStatusProvider.overrideWith(
            (ref) => Stream.value(const SyncStatus()),
          ),
          projectsStreamProvider(includeArchived: true)
              .overrideWith((ref) => Stream.value([project])),
          projectsStreamProvider(includeArchived: false)
              .overrideWith((ref) => Stream.value([project])),
          projectTaskCountsProvider.overrideWith(
            (ref) => Stream.value(const <String, ProjectTaskCounts>{}),
          ),
          recentNotesProvider(includeArchivedProjects: false)
              .overrideWith((ref) => Stream.value([summary])),
          allNoteLinkCountsProvider.overrideWith(
            (ref) => Stream.value(const <String, int>{}),
          ),
          noteDetailProvider('note_1')
              .overrideWith((ref) => Stream.value(detail)),
          noteLinksProvider('note_1')
              .overrideWith((ref) => Stream.value(const <TaskNoteLink>[])),
          projectTasksProvider('proj_app')
              .overrideWith((ref) => Stream.value(const <Task>[])),
          projectNotesProvider('proj_app')
              .overrideWith((ref) => Stream.value([summary])),
        ],
      );
      addTearDown(container.dispose);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp.router(
            theme: NotTheme.light(),
            routerConfig: container.read(appRouterProvider),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text(AppStrings.navNotes));
      await tester.pumpAndSettle();
      expect(find.text('Architecture Notes'), findsOneWidget);

      await tester.tap(find.text('Architecture Notes'));
      await tester.pumpAndSettle();
      expect(find.byType(NoteEditorScreen), findsOneWidget);
      expect(find.byType(NotFloatingNav), findsNothing);
    },
  );

  testWidgets(
    'navigates from Projects header settings button to SettingsScreen',
    (tester) async {
      const user = AuthUser(
        id: 'user-1',
        email: 'pilot@example.com',
        name: 'Pilot',
      );
      final container = ProviderContainer(
        overrides: [
          authControllerProvider.overrideWith(
            () => _ControlledAuthController(
              () async => const AuthState.authenticated(user),
            ),
          ),
          syncStatusProvider.overrideWith(
            (ref) => Stream.value(const SyncStatus()),
          ),
          projectsStreamProvider(includeArchived: true)
              .overrideWith((ref) => Stream.value(const <Project>[])),
          projectTaskCountsProvider.overrideWith(
            (ref) => Stream.value(const <String, ProjectTaskCounts>{}),
          ),
          apiKeysProvider.overrideWith((ref) async => const <ApiKeySummary>[]),
        ],
      );
      addTearDown(container.dispose);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp.router(
            theme: NotTheme.light(),
            routerConfig: container.read(appRouterProvider),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.bySemanticsLabel(AppStrings.settingsTitle));
      await tester.pumpAndSettle();

      expect(find.byType(SettingsScreen), findsOneWidget);
      expect(find.byType(NotFloatingNav), findsNothing);
    },
  );
}
