import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';
import 'package:not_mobile/core/strings/app_strings.dart';
import 'package:not_mobile/core/theme/theme.dart';
import 'package:not_mobile/features/notes/data/note_revisions_repository.dart';
import 'package:not_mobile/features/notes/ui/note_revisions_sheet.dart';

class _MockNoteRevisionsRepository extends Mock
    implements NoteRevisionsRepository {}

void main() {
  testWidgets('lists note revisions and restores selected version', (
    tester,
  ) async {
    final repository = _MockNoteRevisionsRepository();
    when(() => repository.list('note-1')).thenAnswer(
      (_) async => [
        NoteRevisionSummary(
          id: 'rev-1',
          noteId: 'note-1',
          revisionNumber: 3,
          title: 'Older title',
          bodyPreview: 'Previous body content',
          createdBy: 'agent',
          createdByLabel: 'claude',
          createdAt: DateTime.utc(2026, 12, 29, 7),
        ),
      ],
    );
    when(
      () => repository.restore(
        noteId: 'note-1',
        revisionId: 'rev-1',
        expectedVersion: 5,
      ),
    ).thenAnswer((_) async {});

    final container = ProviderContainer(
      overrides: [
        noteRevisionsRepositoryProvider.overrideWithValue(repository),
      ],
    );
    addTearDown(container.dispose);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          theme: NotTheme.light(),
          home: Scaffold(
            body: Builder(
              builder: (context) => ElevatedButton(
                onPressed: () => showNoteRevisionsSheet(
                  context,
                  noteId: 'note-1',
                  currentVersion: 5,
                ),
                child: const Text('Open'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();

    expect(find.text('Older title'), findsOneWidget);
    expect(find.text('v3'), findsOneWidget);
    await tester.tap(find.text(AppStrings.noteRevisionRestore));
    await tester.pumpAndSettle();

    verify(
      () => repository.restore(
        noteId: 'note-1',
        revisionId: 'rev-1',
        expectedVersion: 5,
      ),
    ).called(1);
  });
}
