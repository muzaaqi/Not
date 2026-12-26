import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mermaid_flutter/mermaid_flutter.dart';
import 'package:not_mobile/core/strings/app_strings.dart';
import 'package:not_mobile/core/theme/theme.dart';
import 'package:not_mobile/features/notes/ui/diagram_view.dart';

const List<({String name, String source})> _acceptanceDiagrams = [
  (
    name: 'Flowchart - course registration',
    source: '''
flowchart TD
  A[Choose course] --> B{Seats open?}
  B -->|Yes| C[Enroll student]
  B -->|No| D[Join waitlist]
  C --> E[Confirm schedule]
''',
  ),
  (
    name: 'Flowchart - API request pipeline',
    source: '''
flowchart LR
  Client --> Auth[Auth middleware]
  Auth --> Service[Domain service]
  Service --> DB[(Postgres)]
  Service --> Response[JSON response]
''',
  ),
  (
    name: 'ER - projects tasks notes',
    source: '''
erDiagram
  PROJECT ||--o{ TASK : contains
  PROJECT ||--o{ NOTE : owns
  TASK }o--o{ NOTE : links
  PROJECT {
    string id
    string name
  }
  TASK {
    string id
    string status
  }
''',
  ),
  (
    name: 'ER - university enrollment',
    source: '''
erDiagram
  STUDENT ||--o{ ENROLLMENT : registers
  COURSE ||--o{ ENROLLMENT : includes
  ENROLLMENT {
    string id
    string semester
  }
''',
  ),
  (
    name: 'Class - repository layers',
    source: '''
classDiagram
  class NotesRepository {
    +watchRecentNotes()
    +getNoteDetail(noteId)
    +createNote(projectId, title)
  }
  class AppDatabase {
    +watchNoteById(id)
    +upsertNote()
  }
  NotesRepository --> AppDatabase
''',
  ),
  (
    name: 'Class - note editor modes',
    source: '''
classDiagram
  class NoteDetail {
    +String id
    +String title
    +String bodyMarkdown
  }
  class TaskNoteLink {
    +String id
    +String taskId
    +String noteId
  }
  NoteDetail "1" --> "*" TaskNoteLink
''',
  ),
  (
    name: 'Sequence - OAuth login',
    source: '''
sequenceDiagram
  participant User
  participant App
  participant API
  User->>App: Tap Sign in
  App->>API: Send Google ID token
  API-->>App: Return session token
''',
  ),
  (
    name: 'Sequence - offline sync',
    source: '''
sequenceDiagram
  participant Device
  participant Outbox
  participant Server
  Device->>Outbox: Queue note update
  Outbox->>Server: Push pending changes
  Server-->>Device: Return updated version
''',
  ),
];

void main() {
  testWidgets(
    'renders 8 real diagrams across flowchart, ER, class, and sequence types in Light and Dark modes',
    (tester) async {
      for (final theme in [NotTheme.light(), NotTheme.dark()]) {
        for (final diagram in _acceptanceDiagrams) {
          await tester.pumpWidget(
            MaterialApp(
              theme: theme,
              home: Scaffold(
                body: SingleChildScrollView(
                  child: DiagramView(source: diagram.source),
                ),
              ),
            ),
          );
          await tester.pumpAndSettle();

          expect(
            find.byType(MermaidView),
            findsOneWidget,
            reason: 'Expected MermaidView for ${diagram.name}',
          );
          expect(
            find.text(AppStrings.diagramRenderError),
            findsNothing,
            reason: 'Unexpected render error for ${diagram.name}',
          );
          expect(
            tester.takeException(),
            isNull,
            reason: 'Unexpected exception for ${diagram.name}',
          );
        }
      }
    },
  );

  testWidgets(
    'falls back to monospace code block with error badge when Mermaid syntax is invalid',
    (tester) async {
      const invalidSource = 'notadiagram\n  broken -->';
      await tester.pumpWidget(
        MaterialApp(
          theme: NotTheme.light(),
          home: const Scaffold(
            body: DiagramView(source: invalidSource),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text(AppStrings.diagramRenderError), findsOneWidget);
      expect(find.byType(SelectableText), findsWidgets);
      expect(find.text(invalidSource), findsOneWidget);
    },
  );
}
