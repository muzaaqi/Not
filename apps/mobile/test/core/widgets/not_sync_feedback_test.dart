import 'package:flutter_test/flutter_test.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:not_mobile/core/strings/app_strings.dart';
import 'package:not_mobile/core/sync/sync_status.dart';
import 'package:not_mobile/core/theme/theme.dart';
import 'package:not_mobile/core/widgets/not_offline_banner.dart';
import 'package:not_mobile/core/widgets/not_undo_toast.dart';

Widget _wrap(Widget child) {
  return MaterialApp(
    theme: NotTheme.light(),
    home: Scaffold(body: Center(child: child)),
  );
}

void main() {
  group('NotOfflineBanner', () {
    testWidgets('renders nothing when online and healthy', (tester) async {
      await tester.pumpWidget(
        _wrap(const NotOfflineBanner(status: SyncStatus())),
      );

      expect(find.text(AppStrings.offlineBanner), findsNothing);
      expect(find.text(AppStrings.retry), findsNothing);
      expect(find.text(AppStrings.conflictUpdatedElsewhere), findsNothing);
    });

    testWidgets('shows offline label and pending count when offline', (
      tester,
    ) async {
      await tester.pumpWidget(
        _wrap(
          const NotOfflineBanner(
            status: SyncStatus(isOnline: false, pendingCount: 3),
          ),
        ),
      );

      expect(find.byIcon(LucideIcons.wifiOff), findsOneWidget);
      expect(find.textContaining(AppStrings.offlineBanner), findsOneWidget);
      expect(find.textContaining('3'), findsOneWidget);
    });

    testWidgets('shows retry action when failedCount > 0 or lastError is set', (
      tester,
    ) async {
      var retried = 0;
      await tester.pumpWidget(
        _wrap(
          NotOfflineBanner(
            status: const SyncStatus(failedCount: 2, lastError: 'Server error'),
            onRetry: () => retried++,
          ),
        ),
      );

      expect(find.textContaining(AppStrings.syncFailedBanner), findsOneWidget);
      await tester.tap(find.text(AppStrings.retry));
      await tester.pump();
      expect(retried, 1);
    });

    testWidgets('shows conflict message when conflictCount > 0', (
      tester,
    ) async {
      await tester.pumpWidget(
        _wrap(const NotOfflineBanner(status: SyncStatus(conflictCount: 1))),
      );

      expect(find.text(AppStrings.conflictUpdatedElsewhere), findsOneWidget);
    });

    testWidgets('prioritizes offline banner over lastError from NetworkError', (
      tester,
    ) async {
      await tester.pumpWidget(
        _wrap(
          const NotOfflineBanner(
            status: SyncStatus(
              isOnline: false,
              pendingCount: 2,
              lastError: 'No connection. Changes stay on device.',
            ),
          ),
        ),
      );

      expect(find.byIcon(LucideIcons.wifiOff), findsOneWidget);
      expect(find.textContaining(AppStrings.offlineBanner), findsOneWidget);
      expect(find.textContaining('2'), findsOneWidget);
      expect(find.textContaining(AppStrings.syncFailedBanner), findsNothing);
      expect(find.text(AppStrings.retry), findsNothing);
    });

    testWidgets(
      'shows lastError text and retry action when online with zero failed outbox ops',
      (tester) async {
        var retried = 0;
        await tester.pumpWidget(
          _wrap(
            NotOfflineBanner(
              status: const SyncStatus(
                isOnline: true,
                failedCount: 0,
                lastError: 'Please sign in again to continue.',
              ),
              onRetry: () => retried += 1,
            ),
          ),
        );

        expect(find.text('Please sign in again to continue.'), findsOneWidget);
        expect(find.text(AppStrings.retry), findsOneWidget);
        await tester.tap(find.text(AppStrings.retry));
        await tester.pump();
        expect(retried, 1);
      },
    );

    testWidgets('hides retry button when failedCount > 0 but onRetry is null', (
      tester,
    ) async {
      await tester.pumpWidget(
        _wrap(const NotOfflineBanner(status: SyncStatus(failedCount: 1))),
      );

      expect(find.textContaining(AppStrings.syncFailedBanner), findsOneWidget);
      expect(find.text(AppStrings.retry), findsNothing);
    });
  });

  group('showNotUndoToast', () {
    testWidgets('displays message and Undo action for 5 seconds by default', (
      tester,
    ) async {
      var undone = false;

      await tester.pumpWidget(
        MaterialApp(
          theme: NotTheme.light(),
          home: Scaffold(
            body: Builder(
              builder: (context) {
                return TextButton(
                  onPressed: () {
                    showNotUndoToast(
                      context,
                      message: 'Task archived',
                      onUndo: () => undone = true,
                    );
                  },
                  child: const Text('Archive item'),
                );
              },
            ),
          ),
        ),
      );

      await tester.tap(find.text('Archive item'));
      await tester.pumpAndSettle();

      expect(find.text('Task archived'), findsOneWidget);
      expect(find.text(AppStrings.undo), findsOneWidget);

      final snackBar = tester.widget<SnackBar>(find.byType(SnackBar));
      expect(snackBar.duration, const Duration(seconds: 5));

      await tester.tap(find.text(AppStrings.undo));
      await tester.pumpAndSettle();
      expect(undone, isTrue);
    });
  });
}
