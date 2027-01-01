import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';
import 'package:not_mobile/core/strings/app_strings.dart';
import 'package:not_mobile/core/sync/sync_engine.dart';
import 'package:not_mobile/core/sync/sync_providers.dart';
import 'package:not_mobile/core/theme/theme.dart';
import 'package:not_mobile/core/widgets/widgets.dart';
import 'package:not_mobile/features/notes/data/note_model.dart';
import 'package:not_mobile/features/notes/providers/notes_providers.dart';
import 'package:not_mobile/features/notes/ui/markdown_toolbar.dart';
import 'package:not_mobile/features/notes/ui/note_editor_screen.dart';
import 'package:not_mobile/features/notes/ui/note_mode_pill.dart';
import 'package:not_mobile/features/projects/data/project_model.dart';
import 'package:not_mobile/features/projects/providers/projects_providers.dart';
import 'package:not_mobile/features/tasks/data/task_model.dart';
import 'package:not_mobile/features/tasks/providers/tasks_providers.dart';

class _MockSyncEngine extends Mock implements SyncEngine {}

class _NoteCallLog {
  final List<
    ({String noteId, String? title, String? bodyMarkdown, bool? pinned})
  >
  updates = [];
  final List<({String taskId, String noteId})> links = [];
  final List<String> unlinkedIds = [];
  final List<({String noteId, String targetProjectId})> moves = [];
  final List<String> deletedIds = [];
}

class _FakeNotesController extends NotesController {
  _FakeNotesController(this._log);

  final _NoteCallLog _log;

  @override
  FutureOr<void> build() {}

  @override
  Future<NoteDetail?> fetchNoteDetail(String noteId) async => null;

  @override
  Future<void> updateNote({
    required String noteId,
    String? title,
    String? bodyMarkdown,
    NotCardColor? color,
    bool clearColor = false,
    bool? pinned,
    bool? isContext,
  }) async {
    _log.updates.add((
      noteId: noteId,
      title: title,
      bodyMarkdown: bodyMarkdown,
      pinned: pinned,
    ));
  }

  @override
  Future<void> linkTaskAndNote({
    required String taskId,
    required String noteId,
  }) async {
    _log.links.add((taskId: taskId, noteId: noteId));
  }

  @override
  Future<void> unlinkTaskAndNote(String linkId) async {
    _log.unlinkedIds.add(linkId);
  }

  @override
  Future<void> moveNote({
    required String noteId,
    required String targetProjectId,
  }) async {
    _log.moves.add((noteId: noteId, targetProjectId: targetProjectId));
  }

  @override
  Future<void> deleteNote(String noteId) async {
    _log.deletedIds.add(noteId);
  }
}

Widget _wrapEditor({
  required _NoteCallLog log,
  required NoteDetail note,
  List<Project>? projects,
  List<Task> tasks = const [],
  List<TaskNoteLink> links = const [],
  List<NoteSummary> projectNotes = const [],
  ThemeData? theme,
  double textScale = 1.0,
}) {
  final now = DateTime.utc(2026, 12, 26, 10, 0);
  final defaultProjects = [
    Project(
      id: 'p1',
      name: 'Thesis',
      isInbox: false,
      createdBy: 'human',
      version: 1,
      createdAt: now,
      updatedAt: now,
    ),
    Project(
      id: 'p2',
      name: 'Side Project',
      isInbox: false,
      createdBy: 'human',
      version: 1,
      createdAt: now,
      updatedAt: now,
    ),
  ];

  final mockSync = _MockSyncEngine();
  when(() => mockSync.entityRemaps).thenAnswer((_) => const Stream.empty());
  final container = ProviderContainer(
    overrides: [
      syncEngineProvider.overrideWithValue(mockSync),
      notesControllerProvider.overrideWith(() => _FakeNotesController(log)),
      noteDetailProvider(note.id).overrideWith((ref) => Stream.value(note)),
      noteLinksProvider(note.id).overrideWith((ref) => Stream.value(links)),
      projectsStreamProvider(includeArchived: true)
          .overrideWith((ref) => Stream.value(projects ?? defaultProjects)),
      projectTasksProvider(note.projectId)
          .overrideWith((ref) => Stream.value(tasks)),
      projectNotesProvider(note.projectId)
          .overrideWith((ref) => Stream.value(projectNotes)),
    ],
  );
  addTearDown(container.dispose);

  return UncontrolledProviderScope(
    container: container,
    child: MaterialApp(
      theme: theme ?? NotTheme.light(),
      builder: (context, child) {
        return MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: TextScaler.linear(textScale)),
          child: child!,
        );
      },
      home: NoteEditorScreen(noteId: note.id),
    ),
  );
}

void main() {
  final now = DateTime.utc(2026, 12, 26, 10, 0);

  testWidgets(
    'switching between Read, Edit, and Source preserves exact body_markdown without mutation',
    (tester) async {
      final log = _NoteCallLog();
      const rawMarkdown = '# Heading\n\n  Indented line  \n\n- [x] Done\n';
      final note = NoteDetail(
        id: 'n1',
        projectId: 'p1',
        title: 'Spec',
        bodyMarkdown: rawMarkdown,
        createdBy: 'human',
        version: 1,
        createdAt: now,
        updatedAt: now,
      );

      await tester.pumpWidget(_wrapEditor(log: log, note: note));
      await tester.pumpAndSettle();

      expect(
        find.descendant(
          of: find.byType(AppBar),
          matching: find.byType(NoteModePill),
        ),
        findsOneWidget,
      );
      expect(find.byType(NotSegmentedControl<NoteEditorMode>), findsNothing);

      await tester.tap(find.bySemanticsLabel(AppStrings.noteModeEdit));
      await tester.pumpAndSettle();
      expect(find.byType(MarkdownToolbar), findsOneWidget);

      await tester.tap(find.bySemanticsLabel(AppStrings.noteModeSource));
      await tester.pumpAndSettle();
      final sourceField = tester.widget<TextField>(find.byType(TextField).last);
      expect(sourceField.controller?.text, rawMarkdown);

      await tester.tap(find.bySemanticsLabel(AppStrings.noteModeRead));
      await tester.pumpAndSettle();
      expect(log.updates, isEmpty);
    },
  );

  testWidgets(
    'debounced autosave persists title and body edits and flushes pending changes on dispose',
    (tester) async {
      final log = _NoteCallLog();
      final note = NoteDetail(
        id: 'n1',
        projectId: 'p1',
        title: 'Draft',
        bodyMarkdown: 'Initial body',
        createdBy: 'human',
        version: 1,
        createdAt: now,
        updatedAt: now,
      );

      await tester.pumpWidget(_wrapEditor(log: log, note: note));
      await tester.pumpAndSettle();

      await tester.tap(find.bySemanticsLabel(AppStrings.noteModeEdit));
      await tester.pumpAndSettle();

      await tester.enterText(find.byType(TextField).last, 'Updated body');
      await tester.pump(const Duration(milliseconds: 500));
      expect(log.updates.last.bodyMarkdown, 'Updated body');

      await tester.enterText(find.byType(TextField).last, 'Flushed body');
      await tester.pumpWidget(const SizedBox.shrink());
      expect(log.updates.last.bodyMarkdown, 'Flushed body');
    },
  );

  testWidgets('Edit mode toolbar inserts Mermaid diagram template', (
    tester,
  ) async {
    final log = _NoteCallLog();
    final note = NoteDetail(
      id: 'n1',
      projectId: 'p1',
      title: 'Diagrams',
      bodyMarkdown: '',
      createdBy: 'human',
      version: 1,
      createdAt: now,
      updatedAt: now,
    );

    await tester.pumpWidget(_wrapEditor(log: log, note: note));
    await tester.pumpAndSettle();

    await tester.tap(find.bySemanticsLabel(AppStrings.noteModeEdit));
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.bySemanticsLabel(AppStrings.insertDiagram));
    await tester.tap(find.bySemanticsLabel(AppStrings.insertDiagram));
    await tester.pumpAndSettle();

    await tester.tap(find.text(AppStrings.diagramTemplateFlowchart));
    await tester.pumpAndSettle();

    final editorField = tester.widget<TextField>(find.byType(TextField).last);
    expect(editorField.controller?.text, contains('```mermaid'));
    expect(editorField.controller?.text, contains('flowchart TD'));
  });

  testWidgets(
    'displays linked tasks backlinks, links a task in same project, and unlinks a task',
    (tester) async {
      final log = _NoteCallLog();
      final note = NoteDetail(
        id: 'n1',
        projectId: 'p1',
        title: 'API Notes',
        bodyMarkdown: 'Notes body',
        createdBy: 'human',
        version: 1,
        createdAt: now,
        updatedAt: now,
      );
      final task1 = Task(
        id: 't1',
        projectId: 'p1',
        title: 'Linked Task',
        status: TaskStatus.doing,
        description: '',
        position: 1024,
        createdBy: 'human',
        version: 1,
        createdAt: now,
        updatedAt: now,
      );
      final task2 = Task(
        id: 't2',
        projectId: 'p1',
        title: 'Available Task',
        status: TaskStatus.todo,
        description: '',
        position: 2048,
        createdBy: 'human',
        version: 1,
        createdAt: now,
        updatedAt: now,
      );
      final link = TaskNoteLink(
        id: 'l1',
        projectId: 'p1',
        taskId: 't1',
        noteId: 'n1',
        createdBy: 'human',
        version: 1,
        createdAt: now,
        updatedAt: now,
      );

      await tester.pumpWidget(
        _wrapEditor(log: log, note: note, tasks: [task1, task2], links: [link]),
      );
      await tester.pumpAndSettle();

      expect(find.text('Linked Task'), findsOneWidget);

      await tester.ensureVisible(find.text(AppStrings.linkTask));
      await tester.tap(find.text(AppStrings.linkTask));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Available Task'));
      await tester.pumpAndSettle();
      expect(log.links, [(taskId: 't2', noteId: 'n1')]);

      await tester.tap(find.bySemanticsLabel(AppStrings.unlink));
      await tester.pumpAndSettle();
      expect(log.unlinkedIds, ['l1']);
    },
  );

  testWidgets(
    'disables editing, toolbar, and link mutations when project is archived',
    (tester) async {
      final log = _NoteCallLog();
      final note = NoteDetail(
        id: 'n1',
        projectId: 'p1',
        title: 'Archived Note',
        bodyMarkdown: 'Read only content',
        createdBy: 'human',
        version: 1,
        createdAt: now,
        updatedAt: now,
      );
      final archivedProject = Project(
        id: 'p1',
        name: 'Old Course',
        isInbox: false,
        archivedAt: now,
        createdBy: 'human',
        version: 1,
        createdAt: now,
        updatedAt: now,
      );

      await tester.pumpWidget(
        _wrapEditor(log: log, note: note, projects: [archivedProject]),
      );
      await tester.pumpAndSettle();

      expect(
        find.text(AppStrings.projectArchivedReadOnlyError),
        findsOneWidget,
      );
      expect(find.text(AppStrings.linkTask), findsNothing);
      expect(find.byType(MarkdownToolbar), findsNothing);

      await tester.tap(find.bySemanticsLabel(AppStrings.noteModeEdit));
      await tester.pumpAndSettle();
      expect(find.byType(MarkdownToolbar), findsNothing);
    },
  );

  testWidgets(
    'renders cleanly without overflow at 360x800 in Light and Dark at 1.3x scale',
    (tester) async {
      tester.view.physicalSize = const Size(360, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final log = _NoteCallLog();
      final note = NoteDetail(
        id: 'n1',
        projectId: 'p1',
        title: 'Very Long Note Title That Should Wrap Properly',
        bodyMarkdown: '# Title\n\nBody text with [[Other Note]].',
        createdBy: 'agent',
        createdByLabel: 'Codex',
        version: 1,
        createdAt: now,
        updatedAt: now,
      );

      for (final theme in [NotTheme.light(), NotTheme.dark()]) {
        await tester.pumpWidget(
          _wrapEditor(log: log, note: note, theme: theme, textScale: 1.3),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);

        await tester.tap(find.bySemanticsLabel(AppStrings.noteModeEdit));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);

        await tester.tap(find.bySemanticsLabel(AppStrings.noteModeSource));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      }
    },
  );

  testWidgets(
    'disables editing when offline preview-only note has isBodyLoaded=false',
    (tester) async {
      final log = _NoteCallLog();
      final previewNote = NoteDetail(
        id: 'n1',
        projectId: 'p1',
        title: 'Offline Note',
        bodyMarkdown: 'Truncated preview...',
        createdBy: 'human',
        version: 1,
        createdAt: now,
        updatedAt: now,
        isBodyLoaded: false,
      );

      await tester.pumpWidget(_wrapEditor(log: log, note: previewNote));
      await tester.pumpAndSettle();

      await tester.tap(find.bySemanticsLabel(AppStrings.noteModeEdit));
      await tester.pumpAndSettle();
      expect(find.byType(MarkdownToolbar), findsNothing);
      expect(log.updates, isEmpty);
    },
  );

  testWidgets(
    'never overwrites typed text on pending sync or preview-only stream emissions',
    (tester) async {
      final streamController = StreamController<NoteDetail?>.broadcast();
      addTearDown(streamController.close);
      final log = _NoteCallLog();
      final initial = NoteDetail(
        id: 'n1',
        projectId: 'p1',
        title: 'Live Note',
        bodyMarkdown: 'Start',
        createdBy: 'human',
        version: 1,
        createdAt: now,
        updatedAt: now,
      );

      final mockSync = _MockSyncEngine();
      when(() => mockSync.entityRemaps).thenAnswer((_) => const Stream.empty());
      final container = ProviderContainer(
        overrides: [
          syncEngineProvider.overrideWithValue(mockSync),
          notesControllerProvider.overrideWith(() => _FakeNotesController(log)),
          noteDetailProvider('n1')
              .overrideWith((ref) => streamController.stream),
          noteLinksProvider('n1')
              .overrideWith((ref) => Stream.value(const <TaskNoteLink>[])),
          projectsStreamProvider(includeArchived: true).overrideWith(
            (ref) => Stream.value([
              Project(
                id: 'p1',
                name: 'Thesis',
                isInbox: false,
                createdBy: 'human',
                version: 1,
                createdAt: now,
                updatedAt: now,
              ),
            ]),
          ),
          projectTasksProvider('p1')
              .overrideWith((ref) => Stream.value(const <Task>[])),
          projectNotesProvider('p1')
              .overrideWith((ref) => Stream.value(const <NoteSummary>[])),
        ],
      );
      addTearDown(container.dispose);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            theme: NotTheme.light(),
            home: const NoteEditorScreen(noteId: 'n1'),
          ),
        ),
      );
      streamController.add(initial);
      await tester.pumpAndSettle();

      await tester.tap(find.bySemanticsLabel(AppStrings.noteModeEdit));
      await tester.pumpAndSettle();

      await tester.enterText(
        find.byType(TextField).last,
        'Start with new text',
      );
      await tester.pump(const Duration(milliseconds: 500));
      expect(log.updates.last.bodyMarkdown, 'Start with new text');

      streamController.add(
        initial.copyWith(
          bodyMarkdown: 'Stale server text',
          version: 2,
          updatedAt: now.add(const Duration(seconds: 5)),
          hasPendingSync: true,
        ),
      );
      await tester.pump();
      expect(
        tester.widget<TextField>(find.byType(TextField).last).controller?.text,
        'Start with new text',
      );

      streamController.add(
        initial.copyWith(
          bodyMarkdown: 'Truncated',
          version: 3,
          updatedAt: now.add(const Duration(seconds: 10)),
          isBodyLoaded: false,
        ),
      );
      await tester.pump();
      expect(
        tester.widget<TextField>(find.byType(TextField).last).controller?.text,
        'Start with new text',
      );
    },
  );
}
