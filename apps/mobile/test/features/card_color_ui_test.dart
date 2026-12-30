import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:not_mobile/core/theme/theme.dart';
import 'package:not_mobile/core/widgets/widgets.dart';
import 'package:not_mobile/features/notes/data/note_model.dart';
import 'package:not_mobile/features/notes/ui/note_actions_sheet.dart';
import 'package:not_mobile/features/notes/ui/note_card.dart';
import 'package:not_mobile/features/projects/data/project_model.dart';
import 'package:not_mobile/features/projects/providers/projects_providers.dart';
import 'package:not_mobile/features/tasks/data/task_model.dart';
import 'package:not_mobile/features/tasks/ui/task_card.dart';

void main() {
  final now = DateTime.utc(2026, 12, 30, 10, 0);

  Task sampleTask({NotCardColor? color}) {
    return Task(
      id: 'task_1',
      projectId: 'proj_1',
      title: 'Tinted Task',
      status: TaskStatus.todo,
      description: 'Description',
      color: color,
      position: 1024,
      createdBy: 'human',
      version: 1,
      createdAt: now,
      updatedAt: now,
    );
  }

  NoteSummary sampleNote({NotCardColor? color}) {
    return NoteSummary(
      id: 'note_1',
      projectId: 'proj_1',
      title: 'Tinted Note',
      bodyPreview: 'Preview body',
      color: color,
      createdBy: 'human',
      version: 1,
      createdAt: now,
      updatedAt: now,
    );
  }

  testWidgets(
    'TaskCard and NoteCard render flat tinted surfaces and keep selection border',
    (tester) async {
      tester.view.physicalSize = const Size(360, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        MaterialApp(
          theme: NotTheme.light(),
          home: MediaQuery(
            data: const MediaQueryData(
              size: Size(360, 800),
              textScaler: TextScaler.linear(1.3),
            ),
            child: Scaffold(
              body: Column(
                children: [
                  TaskCard(
                    task: sampleTask(color: NotCardColor.lavender),
                    isSelectionMode: true,
                    isSelected: true,
                    onTap: () {},
                    onLongPress: () {},
                  ),
                  NoteCard(
                    note: sampleNote(color: NotCardColor.rose),
                    onTap: () {},
                    onLongPress: () {},
                  ),
                ],
              ),
            ),
          ),
        ),
      );

      expect(tester.takeException(), isNull);
      final cards = tester.widgetList<NotCard>(find.byType(NotCard)).toList();
      expect(cards[0].color, NotColors.light.tile2);
      expect(cards[0].showShadow, isFalse);
      expect(cards[0].borderColor, NotColors.lightColorScheme.primary);
      expect(cards[1].color, NotColors.light.roseSoft);
      expect(cards[1].showShadow, isFalse);
      expect(cards[1].borderColor, Colors.transparent);
    },
  );

  testWidgets('NoteActionsSheet hides NotColorSwatchPicker when read-only', (
    tester,
  ) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          projectsStreamProvider(includeArchived: true)
              .overrideWith((ref) => Stream.value(const <Project>[])),
        ],
        child: MaterialApp(
          theme: NotTheme.light(),
          home: Scaffold(
            body: Builder(
              builder: (context) => ElevatedButton(
                onPressed: () => showNoteActionsSheet(
                  context,
                  note: sampleNote(color: NotCardColor.sky),
                  isReadOnly: true,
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

    expect(find.byType(NotColorSwatchPicker), findsNothing);
  });
}
