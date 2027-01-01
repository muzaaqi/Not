import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:not_mobile/core/database/app_database.dart';
import 'package:not_mobile/core/strings/app_strings.dart';
import 'package:not_mobile/core/theme/theme.dart';
import 'package:not_mobile/features/notes/data/note_model.dart';
import 'package:not_mobile/features/notes/ui/note_card.dart';

void main() {
  testWidgets('NoteCard renders Context badge separately from Pinned badge', (
    tester,
  ) async {
    final now = DateTime.utc(2027, 1, 2);
    final note = NoteSummary(
      id: 'note-1',
      projectId: 'project-1',
      title: 'Project architecture',
      bodyPreview: 'Overview',
      pinnedAt: now,
      isContext: true,
      createdBy: 'human',
      version: 1,
      createdAt: now,
      updatedAt: now,
    );

    await tester.pumpWidget(
      MaterialApp(
        theme: NotTheme.light(),
        home: Scaffold(
          body: NoteCard(
            note: note,
            onTap: () {},
            onLongPress: () {},
          ),
        ),
      ),
    );

    expect(find.text(AppStrings.contextLabel), findsOneWidget);
    expect(find.text(AppStrings.pinnedLabel), findsOneWidget);
  });

  test('AppDatabase orders context notes ahead of pinned and regular notes', () async {
    final db = AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);

    final base = DateTime.utc(2027, 1, 1);
    await db.upsertNote(
      id: 'note-regular',
      projectId: 'project-1',
      title: 'Regular',
      bodyPreview: '',
      createdBy: 'human',
      version: 1,
      createdAt: base,
      updatedAt: base.add(const Duration(minutes: 3)),
    );
    await db.upsertNote(
      id: 'note-pinned',
      projectId: 'project-1',
      title: 'Pinned',
      bodyPreview: '',
      pinnedAt: base.add(const Duration(minutes: 2)),
      createdBy: 'human',
      version: 1,
      createdAt: base,
      updatedAt: base.add(const Duration(minutes: 2)),
    );
    await db.upsertNote(
      id: 'note-context',
      projectId: 'project-1',
      title: 'Context',
      bodyPreview: '',
      isContext: true,
      createdBy: 'human',
      version: 1,
      createdAt: base,
      updatedAt: base,
    );

    final firstOrder = await db.watchProjectNotes('project-1').first;
    expect(
      firstOrder.map((row) => row.id).toList(),
      ['note-context', 'note-pinned', 'note-regular'],
    );

    await db.clearProjectContextNote(
      'project-1',
      exceptNoteId: 'note-regular',
    );
    final afterClear = await db.watchProjectNotes('project-1').first;
    expect(
      afterClear.where((row) => row.isContext).toList(),
      isEmpty,
    );
  });
}
