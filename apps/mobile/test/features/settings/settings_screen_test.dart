import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';
import 'package:not_mobile/core/api/api_error.dart';
import 'package:not_mobile/core/settings/swipe_actions_provider.dart';
import 'package:not_mobile/core/settings/theme_mode_provider.dart';
import 'package:not_mobile/core/strings/app_strings.dart';
import 'package:not_mobile/core/theme/theme.dart';
import 'package:not_mobile/core/widgets/not_bottom_sheet.dart';
import 'package:not_mobile/core/widgets/not_button.dart';
import 'package:not_mobile/features/auth/data/auth_models.dart';
import 'package:not_mobile/features/auth/providers/auth_controller.dart';
import 'package:not_mobile/features/projects/data/project_model.dart';
import 'package:not_mobile/features/projects/providers/projects_providers.dart';
import 'package:not_mobile/features/settings/data/api_key_model.dart';
import 'package:not_mobile/features/settings/data/api_keys_repository.dart';
import 'package:not_mobile/features/settings/providers/settings_providers.dart';
import 'package:not_mobile/features/settings/ui/settings_screen.dart';

class _MockApiKeysRepository extends Mock implements ApiKeysRepository {}

class _FakeAuthController extends AuthController {
  _FakeAuthController(this._initialState, {this._onSignOut});

  final AuthState _initialState;
  final VoidCallback? _onSignOut;

  @override
  Future<AuthState> build() async => _initialState;

  @override
  Future<void> signOut() async {
    _onSignOut?.call();
    state = const AsyncValue.data(AuthState.unauthenticated());
  }
}

void main() {
  const testUser = AuthUser(
    id: 'user-1',
    email: 'pilot@example.com',
    name: 'Pilot User',
  );

  final existingKey = ApiKeySummary(
    id: 'key_1',
    name: 'Claude Desktop',
    start: 'not_abcd12',
    createdAt: DateTime.utc(2026, 12, 20, 10, 0),
    expiresAt: DateTime.utc(2027, 3, 20, 10, 0),
    enabled: true,
  );

  Widget wrapSettings({
    required _FakeAuthController authController,
    required _MockApiKeysRepository apiKeysRepo,
    ThemeData? theme,
    Size viewport = const Size(360, 800),
    double textScale = 1.0,
    ProviderContainer? existingContainer,
  }) {
    final container =
        existingContainer ??
        ProviderContainer(
          overrides: [
            authControllerProvider.overrideWith(() => authController),
            apiKeysRepositoryProvider.overrideWithValue(apiKeysRepo),
            projectsStreamProvider(includeArchived: false)
                .overrideWith((ref) => Stream.value(const <Project>[])),
          ],
        );
    if (existingContainer == null) {
      addTearDown(container.dispose);
    }

    return UncontrolledProviderScope(
      container: container,
      child: MaterialApp(
        theme: theme ?? NotTheme.light(),
        home: MediaQuery(
          data: MediaQueryData(
            size: viewport,
            textScaler: TextScaler.linear(textScale),
            disableAnimations: true,
          ),
          child: const SettingsScreen(),
        ),
      ),
    );
  }

  testWidgets('displays signed-in user profile and confirms sign out', (
    tester,
  ) async {
    var signOutCalls = 0;
    final auth = _FakeAuthController(
      const AuthState.authenticated(testUser),
      onSignOut: () => signOutCalls += 1,
    );
    final repo = _MockApiKeysRepository();
    when(() => repo.listKeys()).thenAnswer((_) async => const []);

    await tester.pumpWidget(
      wrapSettings(authController: auth, apiKeysRepo: repo),
    );
    await tester.pumpAndSettle();

    expect(find.text('Pilot User'), findsOneWidget);
    expect(find.text('pilot@example.com'), findsOneWidget);

    await tester.tap(find.text(AppStrings.signOut));
    await tester.pumpAndSettle();

    expect(find.text(AppStrings.signOutConfirmTitle), findsOneWidget);
    await tester.tap(find.text(AppStrings.cancel));
    await tester.pumpAndSettle();
    expect(signOutCalls, 0);

    await tester.tap(find.text(AppStrings.signOut));
    await tester.pumpAndSettle();
    final dialogSignOut = find.descendant(
      of: find.byType(AlertDialog),
      matching: find.text(AppStrings.signOut),
    );
    await tester.tap(dialogSignOut);
    await tester.pumpAndSettle();
    expect(signOutCalls, 1);
  });

  testWidgets('switches ThemeMode between System, Light, and Dark', (
    tester,
  ) async {
    final auth = _FakeAuthController(const AuthState.authenticated(testUser));
    final repo = _MockApiKeysRepository();
    when(() => repo.listKeys()).thenAnswer((_) async => const []);

    final container = ProviderContainer(
      overrides: [
        authControllerProvider.overrideWith(() => auth),
        apiKeysRepositoryProvider.overrideWithValue(repo),
      ],
    );
    addTearDown(container.dispose);

    await tester.pumpWidget(
      wrapSettings(
        authController: auth,
        apiKeysRepo: repo,
        existingContainer: container,
      ),
    );
    await tester.pumpAndSettle();

    expect(container.read(themeModeSettingProvider), ThemeMode.system);

    await tester.tap(find.text(AppStrings.settingsThemeDark));
    await tester.pumpAndSettle();
    expect(container.read(themeModeSettingProvider), ThemeMode.dark);

    await tester.tap(find.text(AppStrings.settingsThemeLight));
    await tester.pumpAndSettle();
    expect(container.read(themeModeSettingProvider), ThemeMode.light);

    await tester.tap(find.text(AppStrings.settingsThemeSystem));
    await tester.pumpAndSettle();
    expect(container.read(themeModeSettingProvider), ThemeMode.system);
  });

  testWidgets('updates Project and Note swipe action settings', (tester) async {
    final auth = _FakeAuthController(const AuthState.authenticated(testUser));
    final repo = _MockApiKeysRepository();
    when(() => repo.listKeys()).thenAnswer((_) async => const []);

    final container = ProviderContainer(
      overrides: [
        authControllerProvider.overrideWith(() => auth),
        apiKeysRepositoryProvider.overrideWithValue(repo),
      ],
    );
    addTearDown(container.dispose);

    await tester.pumpWidget(
      wrapSettings(
        authController: auth,
        apiKeysRepo: repo,
        existingContainer: container,
      ),
    );
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.text(AppStrings.settingsProjectSwipeRight));
    await tester.pumpAndSettle();
    await tester.tap(find.text(AppStrings.settingsProjectSwipeRight));
    await tester.pumpAndSettle();

    await tester.tap(
      find.descendant(
        of: find.byType(NotBottomSheetFrame),
        matching: find.text(AppStrings.delete),
      ),
    );
    await tester.pumpAndSettle();
    expect(
      container.read(projectSwipeActionsProvider).swipeRight,
      ProjectSwipeAction.delete,
    );

    await tester.ensureVisible(find.text(AppStrings.settingsNoteSwipeLeft));
    await tester.pumpAndSettle();
    await tester.tap(find.text(AppStrings.settingsNoteSwipeLeft));
    await tester.pumpAndSettle();

    await tester.tap(
      find.descendant(
        of: find.byType(NotBottomSheetFrame),
        matching: find.text(AppStrings.moveToProject),
      ),
    );
    await tester.pumpAndSettle();
    expect(
      container.read(noteSwipeActionsProvider).swipeLeft,
      NoteSwipeAction.move,
    );
  });

  testWidgets(
    'creates an Agent API key, displays raw key once with copy, and revokes an existing key',
    (tester) async {
      final auth = _FakeAuthController(const AuthState.authenticated(testUser));
      final repo = _MockApiKeysRepository();
      final keys = [existingKey];
      when(() => repo.listKeys()).thenAnswer((_) async => List.of(keys));
      when(
        () => repo.createKey(
          name: 'Cursor MCP',
          scope: ApiKeyScope.readOnly,
          projectIds: null,
        ),
      ).thenAnswer((_) async {
        final createdSummary = ApiKeySummary(
          id: 'key_2',
          name: 'Cursor MCP',
          start: 'not_xyz999',
          createdAt: DateTime.utc(2026, 12, 26, 5, 0),
          expiresAt: DateTime.utc(2027, 3, 26, 5, 0),
          enabled: true,
        );
        keys.add(createdSummary);
        return CreatedApiKey(
          summary: createdSummary,
          rawKey: 'not_xyz999_one_time_secret',
        );
      });
      when(() => repo.revokeKey('key_1')).thenAnswer((_) async {
        keys.removeWhere((item) => item.id == 'key_1');
      });

      const sensitiveChannel = MethodChannel(
        'id.my.muzone.not_mobile/sensitive_clipboard',
      );
      String? copiedText;
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        sensitiveChannel,
        (call) async {
          if (call.method == 'copySensitive') {
            final args = call.arguments as Map<Object?, Object?>;
            copiedText = args['text'] as String?;
            return true;
          }
          return false;
        },
      );
      addTearDown(
        () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          sensitiveChannel,
          null,
        ),
      );

      await tester.pumpWidget(
        wrapSettings(authController: auth, apiKeysRepo: repo),
      );
      await tester.pumpAndSettle();

      await tester.scrollUntilVisible(find.text('Claude Desktop'), 200);
      expect(find.text('not_abcd12...'), findsOneWidget);

      await tester.scrollUntilVisible(find.text(AppStrings.createApiKey), 200);
      await tester.ensureVisible(find.text(AppStrings.createApiKey));
      await tester.pumpAndSettle();
      await tester.tap(find.text(AppStrings.createApiKey));
      await tester.pumpAndSettle();

      await tester.enterText(find.byType(TextField), 'Cursor MCP');
      final submitButton = find.descendant(
        of: find.byType(NotBottomSheetFrame),
        matching: find.widgetWithText(NotButton, AppStrings.createApiKey),
      );
      await tester.tap(submitButton);
      await tester.pumpAndSettle();

      expect(find.text(AppStrings.apiKeyCreatedTitle), findsOneWidget);
      expect(find.text('not_xyz999_one_time_secret'), findsOneWidget);
      expect(find.text(AppStrings.apiKeyCreatedWarning), findsOneWidget);

      await tester.tap(find.text(AppStrings.copyApiKey));
      await tester.pumpAndSettle();
      expect(copiedText, 'not_xyz999_one_time_secret');
      expect(find.text(AppStrings.apiKeyCopied), findsOneWidget);
      final popScope = tester.widget<PopScope<dynamic>>(
        find.ancestor(
          of: find.byType(AlertDialog),
          matching: find.byType(PopScope<dynamic>),
        ),
      );
      expect(popScope.canPop, isFalse);

      await tester.tap(find.text(AppStrings.doneLabel));
      await tester.pumpAndSettle();
      expect(find.text('not_xyz999_one_time_secret'), findsNothing);
      expect(find.text('Cursor MCP'), findsOneWidget);

      await tester.tap(
        find.bySemanticsLabel('${AppStrings.revokeApiKey} Claude Desktop'),
      );
      await tester.pumpAndSettle();
      expect(find.text(AppStrings.revokeApiKeyConfirmTitle), findsOneWidget);

      await tester.tap(find.text(AppStrings.revokeApiKey));
      await tester.pumpAndSettle();
      verify(() => repo.revokeKey('key_1')).called(1);
      expect(find.text('Claude Desktop'), findsNothing);
    },
  );

  testWidgets(
    'shows offline error state with Retry when loading API keys fails',
    (tester) async {
      final auth = _FakeAuthController(const AuthState.authenticated(testUser));
      final repo = _MockApiKeysRepository();
      var attempts = 0;
      when(() => repo.listKeys()).thenAnswer((_) async {
        attempts += 1;
        if (attempts == 1) {
          throw const NetworkError(AppStrings.errorNetwork);
        }
        return [existingKey];
      });

      await tester.pumpWidget(
        wrapSettings(authController: auth, apiKeysRepo: repo),
      );
      await tester.pumpAndSettle();

      expect(find.text(AppStrings.settingsThemeDark), findsOneWidget);
      await tester.scrollUntilVisible(find.text(AppStrings.retry), 200);
      await tester.ensureVisible(find.text(AppStrings.retry));
      await tester.pumpAndSettle();
      expect(find.text(AppStrings.errorLoadApiKeys), findsOneWidget);
      expect(find.byIcon(LucideIcons.wifiOff), findsOneWidget);

      await tester.tap(find.text(AppStrings.retry));
      await tester.pumpAndSettle();
      expect(find.text('Claude Desktop'), findsOneWidget);
    },
  );

  testWidgets('uses circleAlert icon for non-network API key errors', (
    tester,
  ) async {
    final auth = _FakeAuthController(const AuthState.authenticated(testUser));
    final repo = _MockApiKeysRepository();
    when(() => repo.listKeys())
        .thenAnswer((_) async => throw const ServerError('Server unavailable'));

    await tester.pumpWidget(
      wrapSettings(authController: auth, apiKeysRepo: repo),
    );
    await tester.pumpAndSettle();

    await tester.scrollUntilVisible(find.text(AppStrings.retry), 200);
    expect(find.byIcon(LucideIcons.circleAlert), findsOneWidget);
    expect(find.byIcon(LucideIcons.wifiOff), findsNothing);
    expect(find.text('Server unavailable'), findsOneWidget);
  });

  for (final (label, theme) in [
    ('Light', NotTheme.light()),
    ('Dark', NotTheme.dark()),
  ]) {
    testWidgets(
      'renders empty and error API keys cleanly at 360x800 in $label at 1.3x scale',
      (tester) async {
        tester.view.physicalSize = const Size(360, 800);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final auth = _FakeAuthController(
          const AuthState.authenticated(testUser),
        );
        final emptyRepo = _MockApiKeysRepository();
        when(() => emptyRepo.listKeys()).thenAnswer((_) async => const []);

        await tester.pumpWidget(
          wrapSettings(
            authController: auth,
            apiKeysRepo: emptyRepo,
            theme: theme,
            viewport: const Size(360, 800),
            textScale: 1.3,
          ),
        );
        await tester.pumpAndSettle();
        await tester.scrollUntilVisible(
          find.text(AppStrings.emptyApiKeysTitle),
          200,
        );
        expect(tester.takeException(), isNull);

        final errorRepo = _MockApiKeysRepository();
        when(() => errorRepo.listKeys()).thenAnswer(
          (_) async => throw const NetworkError(AppStrings.errorNetwork),
        );
        await tester.pumpWidget(
          wrapSettings(
            authController: auth,
            apiKeysRepo: errorRepo,
            theme: theme,
            viewport: const Size(360, 800),
            textScale: 1.3,
          ),
        );
        await tester.pumpAndSettle();
        await tester.scrollUntilVisible(find.text(AppStrings.retry), 200);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'renders cleanly without overflow at 360x800 in $label at 1.3x scale',
      (tester) async {
        tester.view.physicalSize = const Size(360, 800);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final auth = _FakeAuthController(
          const AuthState.authenticated(
            AuthUser(
              id: 'user-1',
              email: 'very.long.pilot.email.address@example.com',
              name: 'Very Long Pilot Display Name 2026',
            ),
          ),
        );
        final repo = _MockApiKeysRepository();
        when(() => repo.listKeys()).thenAnswer((_) async => [existingKey]);

        await tester.pumpWidget(
          wrapSettings(
            authController: auth,
            apiKeysRepo: repo,
            theme: theme,
            viewport: const Size(360, 800),
            textScale: 1.3,
          ),
        );
        await tester.pumpAndSettle();

        expect(tester.takeException(), isNull);
        await tester.scrollUntilVisible(find.text('Claude Desktop'), 200);
        expect(tester.takeException(), isNull);
      },
    );
  }
}
