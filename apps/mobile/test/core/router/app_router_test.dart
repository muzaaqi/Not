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

class _ControlledAuthController extends AuthController {
  _ControlledAuthController(this._loader);

  final Future<AuthState> Function() _loader;

  @override
  Future<AuthState> build() => _loader();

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
    await tester.pumpAndSettle();

    expect(find.byType(WelcomeSignInScreen), findsOneWidget);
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
}
