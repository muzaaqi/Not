import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';
import 'package:not_mobile/core/strings/app_strings.dart';
import 'package:not_mobile/core/sync/sync_engine.dart';
import 'package:not_mobile/core/sync/sync_providers.dart';
import 'package:not_mobile/core/sync/sync_status.dart';
import 'package:not_mobile/core/theme/theme.dart';
import 'package:not_mobile/core/widgets/not_offline_banner.dart';

class _MockSyncEngine extends Mock implements SyncEngine {}

void main() {
  Widget wrap(Widget child, {List<Override> overrides = const []}) {
    return ProviderScope(
      overrides: overrides,
      child: MaterialApp(
        theme: NotTheme.light(),
        home: Scaffold(body: Center(child: child)),
      ),
    );
  }

  testWidgets(
    'shows Retry button on both failedCount > 0 and lastError != null and hides when healthy',
    (tester) async {
      var retried = 0;

      await tester.pumpWidget(
        wrap(const NotOfflineBanner(status: SyncStatus())),
      );
      expect(find.text(AppStrings.retry), findsNothing);

      await tester.pumpWidget(
        wrap(
          NotOfflineBanner(
            status: const SyncStatus(failedCount: 2),
            onRetry: () => retried += 1,
          ),
        ),
      );
      expect(find.text(AppStrings.retry), findsOneWidget);
      await tester.tap(find.text(AppStrings.retry));
      await tester.pump();
      expect(retried, 1);

      await tester.pumpWidget(
        wrap(
          NotOfflineBanner(
            status: const SyncStatus(
              isOnline: true,
              failedCount: 0,
              lastError: 'Server error',
            ),
            onRetry: () => retried += 1,
          ),
        ),
      );
      expect(find.text('Server error'), findsOneWidget);
      expect(find.text(AppStrings.retry), findsOneWidget);
      await tester.tap(find.text(AppStrings.retry));
      await tester.pump();
      expect(retried, 2);
    },
  );

  testWidgets(
    'NotSyncStatusBanner calls retryFailed for failed ops and syncNow for lastError',
    (tester) async {
      final mockEngine = _MockSyncEngine();
      when(() => mockEngine.retryFailed()).thenAnswer((_) async {});
      when(() => mockEngine.syncNow()).thenAnswer((_) async {});

      await tester.pumpWidget(
        wrap(
          const NotSyncStatusBanner(),
          overrides: [
            syncEngineProvider.overrideWithValue(mockEngine),
            syncStatusProvider.overrideWith(
              (ref) => Stream.value(const SyncStatus(failedCount: 1)),
            ),
          ],
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text(AppStrings.retry));
      await tester.pump();
      verify(() => mockEngine.retryFailed()).called(1);
      verifyNever(() => mockEngine.syncNow());

      await tester.pumpWidget(
        ProviderScope(
          key: const ValueKey('last_error_scope'),
          overrides: [
            syncEngineProvider.overrideWithValue(mockEngine),
            syncStatusProvider.overrideWith(
              (ref) => Stream.value(
                const SyncStatus(
                  isOnline: true,
                  failedCount: 0,
                  lastError: 'Temporary failure',
                ),
              ),
            ),
          ],
          child: MaterialApp(
            theme: NotTheme.light(),
            home: const Scaffold(body: Center(child: NotSyncStatusBanner())),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text(AppStrings.retry));
      await tester.pump();
      verify(() => mockEngine.syncNow()).called(1);
    },
  );

  testWidgets('shows offline pending count when offline with pending changes', (
    tester,
  ) async {
    await tester.pumpWidget(
      wrap(
        const NotOfflineBanner(
          status: SyncStatus(isOnline: false, pendingCount: 4),
        ),
      ),
    );
    expect(find.textContaining(AppStrings.offlineBanner), findsOneWidget);
    expect(find.textContaining('4'), findsOneWidget);
  });
}
