import 'dart:async';
import 'dart:ui' show SemanticsAction;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:not_mobile/core/api/api_error.dart';
import 'package:not_mobile/core/strings/app_strings.dart';
import 'package:not_mobile/core/theme/theme.dart';
import 'package:not_mobile/core/widgets/widgets.dart';
import 'package:not_mobile/features/auth/data/auth_models.dart';
import 'package:not_mobile/features/auth/providers/auth_controller.dart';
import 'package:not_mobile/features/auth/ui/welcome_sign_in_screen.dart';

class _FakeAuthController extends AuthController {
  _FakeAuthController({required this._initialState, this._onSignIn});

  final AuthState _initialState;
  final Future<AuthState> Function()? _onSignIn;

  @override
  Future<AuthState> build() async => _initialState;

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
}

Widget _app({
  ThemeData? theme,
  double width = 360,
  double textScale = 1.0,
  bool disableAnimations = false,
}) {
  return MaterialApp(
    theme: theme ?? NotTheme.light(),
    builder: (context, child) {
      return MediaQuery(
        data: MediaQueryData(
          size: Size(width, 800),
          textScaler: TextScaler.linear(textScale),
          disableAnimations: disableAnimations,
        ),
        child: child!,
      );
    },
    home: const WelcomeSignInScreen(),
  );
}

void main() {
  testWidgets(
    'renders brand mark, slide 1, 3 dots, and sticky Sign in across all slides',
    (tester) async {
      tester.view.physicalSize = const Size(360, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            authControllerProvider.overrideWith(
              () => _FakeAuthController(
                initialState: const AuthState.unauthenticated(),
              ),
            ),
          ],
          child: _app(),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byType(NotBrandMark), findsOneWidget);
      expect(find.text(AppStrings.welcomeSlide1Title), findsOneWidget);
      expect(find.text(AppStrings.signInWithGoogle), findsOneWidget);

      final handle = tester.ensureSemantics();
      try {
        expect(find.bySemanticsLabel(AppStrings.appName), findsOneWidget);
      } finally {
        handle.dispose();
      }

      await tester.drag(find.byType(PageView), const Offset(-320, 0));
      await tester.pumpAndSettle();
      expect(find.text(AppStrings.welcomeSlide2Title), findsOneWidget);
      expect(find.text(AppStrings.signInWithGoogle), findsOneWidget);

      await tester.drag(find.byType(PageView), const Offset(-320, 0));
      await tester.pumpAndSettle();
      expect(find.text(AppStrings.welcomeSlide3Title), findsOneWidget);
      expect(find.text(AppStrings.signInWithGoogle), findsOneWidget);
    },
  );

  testWidgets('ignores duplicate taps while sign in is loading', (
    tester,
  ) async {
    final completer = Completer<AuthState>();
    var signInCalls = 0;

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authControllerProvider.overrideWith(
            () => _FakeAuthController(
              initialState: const AuthState.unauthenticated(),
              onSignIn: () {
                signInCalls++;
                return completer.future;
              },
            ),
          ),
        ],
        child: _app(),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text(AppStrings.signInWithGoogle));
    await tester.pump();
    expect(signInCalls, 1);
    expect(find.byType(CircularProgressIndicator), findsOneWidget);

    await tester.tap(find.byType(NotButton));
    await tester.pump();
    expect(signInCalls, 1);

    completer.complete(const AuthState.unauthenticated());
    await tester.pumpAndSettle();
  });

  testWidgets(
    'maps ApiError and generic exceptions to friendly AppStrings and allows retry',
    (tester) async {
      var attempt = 0;

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            authControllerProvider.overrideWith(
              () => _FakeAuthController(
                initialState: const AuthState.unauthenticated(),
                onSignIn: () async {
                  attempt++;
                  if (attempt == 1) {
                    throw const NetworkError(AppStrings.errorNetwork);
                  }
                  if (attempt == 2) {
                    throw Exception('secret stack trace detail');
                  }
                  return const AuthState.unauthenticated();
                },
              ),
            ),
          ],
          child: _app(),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text(AppStrings.signInWithGoogle));
      await tester.pumpAndSettle();
      expect(find.text(AppStrings.errorNetwork), findsOneWidget);

      await tester.tap(find.text(AppStrings.signInWithGoogle));
      await tester.pumpAndSettle();
      expect(find.text(AppStrings.signInFailed), findsOneWidget);
      expect(find.textContaining('secret stack trace'), findsNothing);

      await tester.tap(find.text(AppStrings.signInWithGoogle));
      await tester.pumpAndSettle();
      expect(attempt, 3);
    },
  );

  testWidgets(
    'maps only StateError signInCancelled to signInCancelled, not generic cancel text',
    (tester) async {
      var attempt = 0;
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            authControllerProvider.overrideWith(
              () => _FakeAuthController(
                initialState: const AuthState.unauthenticated(),
                onSignIn: () async {
                  attempt++;
                  if (attempt == 1) {
                    throw StateError(AppStrings.signInCancelled);
                  }
                  throw Exception('request cancelled by server');
                },
              ),
            ),
          ],
          child: _app(),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text(AppStrings.signInWithGoogle));
      await tester.pumpAndSettle();
      expect(find.text(AppStrings.signInCancelled), findsOneWidget);

      await tester.tap(find.text(AppStrings.signInWithGoogle));
      await tester.pumpAndSettle();
      expect(find.text(AppStrings.signInFailed), findsOneWidget);
    },
  );

  for (final (label, theme, disableAnimations) in [
    ('Light 1.3x', NotTheme.light(), false),
    ('Dark 1.3x', NotTheme.dark(), false),
    ('Light reduce-motion', NotTheme.light(), true),
  ]) {
    testWidgets('all 3 slides render cleanly without overflow in $label', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(360, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            authControllerProvider.overrideWith(
              () => _FakeAuthController(
                initialState: const AuthState.unauthenticated(),
              ),
            ),
          ],
          child: _app(
            theme: theme,
            width: 360,
            textScale: 1.3,
            disableAnimations: disableAnimations,
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);

      await tester.drag(find.byType(PageView), const Offset(-320, 0));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);

      await tester.drag(find.byType(PageView), const Offset(-320, 0));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets(
    'slide dots expose TalkBack tap action and jump cleanly under reduce motion',
    (tester) async {
      final handle = tester.ensureSemantics();
      try {
        tester.view.physicalSize = const Size(360, 800);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              authControllerProvider.overrideWith(
                () => _FakeAuthController(
                  initialState: const AuthState.unauthenticated(),
                ),
              ),
            ],
            child: _app(disableAnimations: true),
          ),
        );
        await tester.pumpAndSettle();

        final slide3Dot = find.bySemanticsLabel(
          '${AppStrings.welcomeSlideIndicator} 3',
        );
        expect(
          tester
              .getSemantics(slide3Dot)
              .getSemanticsData()
              .hasAction(SemanticsAction.tap),
          isTrue,
        );

        await tester.tap(slide3Dot);
        await tester.pump();
        expect(find.text(AppStrings.welcomeSlide3Title), findsOneWidget);
      } finally {
        handle.dispose();
      }
    },
  );
}
