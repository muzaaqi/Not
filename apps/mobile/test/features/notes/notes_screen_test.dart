import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:not_mobile/core/strings/app_strings.dart';
import 'package:not_mobile/core/theme/theme.dart';
import 'package:not_mobile/features/notes/data/note_model.dart';
import 'package:not_mobile/features/notes/providers/notes_providers.dart';
import 'package:not_mobile/features/notes/ui/note_card.dart';
import 'package:not_mobile/features/notes/ui/notes_screen.dart';
import 'package:not_mobile/features/projects/data/project_model.dart';
import 'package:not_mobile/features/projects/providers/projects_providers.dart';

NoteSummary _note({
  required String id,
  required String projectId,
  required String title,
  String bodyPreview = '',
  DateTime? pinnedAt,
  String createdBy = 'human',
  String? createdByLabel,
}) {
  final now = DateTime.utc(2026, 12, 26, 10, 0);
  return NoteSummary(
    id: id,
    projectId: projectId,
    title: title,
    bodyPreview: bodyPreview,
    pinnedAt: pinnedAt,
    createdBy: createdBy,
    createdByLabel: createdByLabel,
    version: 1,
    createdAt: now,
    updatedAt: now,
  );
}

Widget _wrapNotesScreen({
  required Stream<List<NoteSummary>> Function() notesStream,
  Map<String, int> linkCounts = const {},
  List<Project> projects = const [],
  ThemeData? theme,
  double textScale = 1.0,
}) {
  final container = ProviderContainer(
    overrides: [
      recentNotesProvider(includeArchivedProjects: false)
          .overrideWith((ref) => notesStream()),
      allNoteLinkCountsProvider.overrideWith((ref) => Stream.value(linkCounts)),
      projectsStreamProvider(includeArchived: true)
          .overrideWith((ref) => Stream.value(projects)),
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
      home: const Scaffold(body: NotesScreen()),
    ),
  );
}

void main() {
  final now = DateTime.utc(2026, 12, 26, 10, 0);
  final sampleProjects = [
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
      name: 'Mobile App',
      isInbox: false,
      createdBy: 'human',
      version: 1,
      createdAt: now,
      updatedAt: now,
    ),
  ];

  testWidgets(
    'renders loading, error with retry, and empty state with Create note CTA',
    (tester) async {
      final loadingController = StreamController<List<NoteSummary>>();
      addTearDown(loadingController.close);

      await tester.pumpWidget(
        _wrapNotesScreen(notesStream: () => loadingController.stream),
      );
      await tester.pump();
      expect(find.byType(CircularProgressIndicator), findsOneWidget);

      await tester.pumpWidget(
        _wrapNotesScreen(
          notesStream: () => Stream<List<NoteSummary>>.error(StateError('err')),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text(AppStrings.errorLoadNotes), findsOneWidget);
      expect(find.text(AppStrings.retry), findsOneWidget);

      await tester.pumpWidget(
        _wrapNotesScreen(notesStream: () => Stream.value(const [])),
      );
      await tester.pumpAndSettle();
      expect(find.text(AppStrings.emptyNotesTitle), findsOneWidget);
      expect(find.text(AppStrings.createNote), findsOneWidget);
    },
  );

  testWidgets(
    'displays NoteCard with preview, project badge, diagram badge, linked task count, and agent badge',
    (tester) async {
      final notes = [
        _note(
          id: 'n1',
          projectId: 'p1',
          title: 'System Architecture',
          bodyPreview: '```mermaid\nflowchart TD\nA-->B\n```',
          pinnedAt: now,
          createdBy: 'agent',
          createdByLabel: 'Codex',
        ),
      ];

      await tester.pumpWidget(
        _wrapNotesScreen(
          notesStream: () => Stream.value(notes),
          linkCounts: const {'n1': 2},
          projects: sampleProjects,
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byType(NoteCard), findsOneWidget);
      expect(find.text('System Architecture'), findsOneWidget);
      expect(find.text('Thesis'), findsOneWidget);
      expect(find.text(AppStrings.diagramBadgeLabel), findsOneWidget);
      expect(find.text('2 tasks'), findsOneWidget);
      expect(find.text('Codex'), findsOneWidget);
    },
  );

  testWidgets('strips raw markdown symbols from NoteCard preview text', (
    tester,
  ) async {
    final notes = [
      _note(
        id: 'n1',
        projectId: 'p1',
        title: 'Bikin Aturan untuk AI Agents',
        bodyPreview: '## Membuat AGENTS.md\n- Aturan\n- **Wajib** dibaca',
      ),
    ];

    await tester.pumpWidget(
      _wrapNotesScreen(
        notesStream: () => Stream.value(notes),
        projects: sampleProjects,
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Membuat AGENTS.md Aturan Wajib dibaca'), findsOneWidget);
    expect(find.textContaining('##'), findsNothing);
    expect(find.textContaining('**'), findsNothing);
  });

  testWidgets(
    'filters notes by search query and All, Pinned, With diagrams, Agent chips and clears filters',
    (tester) async {
      final notes = [
        _note(
          id: 'n1',
          projectId: 'p1',
          title: 'Pinned Notes',
          bodyPreview: 'Plain text',
          pinnedAt: now,
        ),
        _note(
          id: 'n2',
          projectId: 'p2',
          title: 'ER Schema',
          bodyPreview: '```mermaid\nerDiagram\n```',
          createdBy: 'agent',
          createdByLabel: 'Claude',
        ),
      ];

      await tester.pumpWidget(
        _wrapNotesScreen(
          notesStream: () => Stream.value(notes),
          projects: sampleProjects,
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text(AppStrings.filterPinned).first);
      await tester.pumpAndSettle();
      expect(find.text('Pinned Notes'), findsOneWidget);
      expect(find.text('ER Schema'), findsNothing);

      await tester.tap(find.text(AppStrings.filterWithDiagrams));
      await tester.pumpAndSettle();
      expect(find.text('ER Schema'), findsOneWidget);
      expect(find.text('Pinned Notes'), findsNothing);

      await tester.enterText(find.byType(TextField), 'Nonexistent');
      await tester.pumpAndSettle();
      expect(find.text(AppStrings.noMatchingNotesTitle), findsOneWidget);

      await tester.tap(find.text(AppStrings.clearFilters));
      await tester.pumpAndSettle();
      expect(find.text('Pinned Notes'), findsOneWidget);
      expect(find.text('ER Schema'), findsOneWidget);
    },
  );

  testWidgets(
    'renders cleanly without overflow at 360x800 in Light and Dark at 1.3x scale',
    (tester) async {
      tester.view.physicalSize = const Size(360, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final notes = [
        _note(
          id: 'n1',
          projectId: 'p1',
          title: 'Very Long Note Title That Should Ellipsize Safely',
          bodyPreview: '```mermaid\nflowchart TD\nA --> B\n```',
          pinnedAt: now,
          createdBy: 'agent',
          createdByLabel: 'Assistant',
        ),
      ];

      for (final theme in [NotTheme.light(), NotTheme.dark()]) {
        await tester.pumpWidget(
          _wrapNotesScreen(
            notesStream: () => Stream.value(notes),
            linkCounts: const {'n1': 3},
            projects: sampleProjects,
            theme: theme,
            textScale: 1.3,
          ),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      }
    },
  );
}
