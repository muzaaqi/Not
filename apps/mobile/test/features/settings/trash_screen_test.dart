import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';
import 'package:not_mobile/core/strings/app_strings.dart';
import 'package:not_mobile/core/theme/theme.dart';
import 'package:not_mobile/features/settings/data/trash_repository.dart';
import 'package:not_mobile/features/settings/providers/settings_providers.dart';
import 'package:not_mobile/features/settings/ui/trash_screen.dart';

class _MockTrashRepository extends Mock implements TrashRepository {}

void main() {
  testWidgets('lists deleted items and restores on tap', (tester) async {
    final repository = _MockTrashRepository();
    var restored = false;
    when(() => repository.list()).thenAnswer(
      (_) async => restored
          ? const []
          : [
              TrashItem(
                entityType: TrashEntityType.note,
                id: 'note-1',
                projectId: 'proj-1',
                projectName: 'General',
                title: 'Archived draft',
                deletedAt: DateTime.utc(2026, 12, 29, 8),
                version: 2,
              ),
            ],
    );
    when(() => repository.restore(TrashEntityType.note, 'note-1'))
        .thenAnswer((_) async {
          restored = true;
        });

    final container = ProviderContainer(
      overrides: [trashRepositoryProvider.overrideWithValue(repository)],
    );
    addTearDown(container.dispose);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(theme: NotTheme.light(), home: const TrashScreen()),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Archived draft'), findsOneWidget);
    await tester.tap(find.text(AppStrings.trashRestore));
    await tester.pumpAndSettle();
    final dialogRestore = find.descendant(
      of: find.byType(AlertDialog),
      matching: find.text(AppStrings.trashRestore),
    );
    await tester.tap(dialogRestore);
    await tester.pumpAndSettle();

    verify(() => repository.restore(TrashEntityType.note, 'note-1')).called(1);
    expect(find.text(AppStrings.emptyTrashTitle), findsOneWidget);
  });
}
