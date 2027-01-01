import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:not_mobile/core/strings/app_strings.dart';
import 'package:not_mobile/core/theme/theme.dart';
import 'package:not_mobile/features/settings/data/api_key_model.dart';
import 'package:not_mobile/features/settings/data/oauth_connections_repository.dart';
import 'package:not_mobile/features/settings/providers/oauth_connections_provider.dart';
import 'package:not_mobile/features/settings/providers/settings_providers.dart';
import 'package:not_mobile/features/settings/ui/settings_screen.dart';

Widget _buildTestSettings(List<dynamic> overrides) {
  return ProviderScope(
    overrides: overrides.cast(),
    child: MaterialApp(
      theme: NotTheme.light(),
      home: const SettingsScreen(),
    ),
  );
}

void main() {
  test('OAuthConnection displayName falls back to clientId when name is blank', () {
    const named = OAuthConnection(
      clientId: 'client-1',
      clientName: 'Claude',
      redirectHost: 'claude.ai',
      scopes: ['not:read', 'not:write'],
      createdAt: null,
    );
    const unnamed = OAuthConnection(
      clientId: 'client-2',
      clientName: '   ',
      redirectHost: 'gemini.google.com',
      scopes: ['not:read'],
      createdAt: null,
    );

    expect(named.displayName, 'Claude');
    expect(named.canWrite, isTrue);
    expect(unnamed.displayName, 'client-2');
    expect(unnamed.canWrite, isFalse);
  });

  testWidgets('SettingsScreen shows empty connected apps state', (tester) async {
    await tester.pumpWidget(
      _buildTestSettings([
        apiKeysProvider.overrideWith((ref) async => <ApiKeySummary>[]),
        oauthConnectionsProvider.overrideWith((ref) async => <OAuthConnection>[]),
      ]),
    );
    await tester.pumpAndSettle();

    await tester.scrollUntilVisible(
      find.text(AppStrings.emptyConnectedAppsTitle),
      200,
    );
    expect(find.text(AppStrings.emptyConnectedAppsTitle), findsOneWidget);
  });

  testWidgets('SettingsScreen shows connected app and opens revoke confirm dialog', (tester) async {
    await tester.pumpWidget(
      _buildTestSettings([
        apiKeysProvider.overrideWith((ref) async => <ApiKeySummary>[]),
        oauthConnectionsProvider.overrideWith(
          (ref) async => const [
            OAuthConnection(
              clientId: 'claude-1',
              clientName: 'Claude',
              redirectHost: 'claude.ai',
              scopes: ['not:read', 'not:write'],
              createdAt: null,
            ),
          ],
        ),
      ]),
    );
    await tester.pumpAndSettle();

    await tester.scrollUntilVisible(find.text('Claude'), 200);
    expect(find.text('claude.ai'), findsOneWidget);
    expect(find.text(AppStrings.oauthScopeReadWrite), findsOneWidget);

    await tester.tap(find.text(AppStrings.revokeConnection));
    await tester.pumpAndSettle();

    expect(find.text(AppStrings.revokeConnectionConfirmTitle), findsOneWidget);
    expect(find.text(AppStrings.cancel), findsOneWidget);
  });

  testWidgets('SettingsScreen shows retry on connected apps error', (tester) async {
    await tester.pumpWidget(
      _buildTestSettings([
        apiKeysProvider.overrideWith((ref) async => <ApiKeySummary>[]),
        oauthConnectionsProvider.overrideWith((ref) async => throw Exception('boom')),
      ]),
    );
    await tester.pumpAndSettle();

    await tester.scrollUntilVisible(
      find.text(AppStrings.errorLoadConnectedApps),
      200,
    );
    expect(find.text(AppStrings.retry), findsOneWidget);
  });
}
