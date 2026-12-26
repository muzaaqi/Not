import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:not_mobile/core/sync/sync_engine.dart';
import 'package:not_mobile/features/notes/data/note_model.dart';
import 'package:not_mobile/features/notes/data/notes_repository.dart';
import 'package:not_mobile/features/projects/data/project_model.dart';
import 'package:not_mobile/features/projects/data/projects_repository.dart';
import 'package:not_mobile/features/projects/data/sample_project_seeder.dart';
import 'package:not_mobile/features/tasks/data/task_model.dart';
import 'package:not_mobile/features/tasks/data/tasks_repository.dart';

class _MockProjectsRepository extends Mock implements ProjectsRepository {}

class _MockTasksRepository extends Mock implements TasksRepository {}

class _MockNotesRepository extends Mock implements NotesRepository {}

class _MockSecureStorage extends Mock implements FlutterSecureStorage {}

class _MockSyncEngine extends Mock implements SyncEngine {}

void main() {
  setUpAll(() {
    registerFallbackValue(TaskStatus.todo);
  });

  final now = DateTime.utc(2026, 12, 26, 5, 0);

  Project makeProject({
    required String id,
    required String name,
    required bool isInbox,
  }) {
    return Project(
      id: id,
      name: name,
      isInbox: isInbox,
      createdBy: 'human',
      version: 1,
      createdAt: now,
      updatedAt: now,
    );
  }

  Task makeTask({
    required String id,
    required String projectId,
    required String title,
    TaskStatus status = TaskStatus.todo,
    String? parentId,
  }) {
    return Task(
      id: id,
      projectId: projectId,
      parentId: parentId,
      title: title,
      status: status,
      description: '',
      position: 1024,
      createdBy: 'human',
      version: 1,
      createdAt: now,
      updatedAt: now,
    );
  }

  NoteDetail makeNote({required String id, required String projectId}) {
    return NoteDetail(
      id: id,
      projectId: projectId,
      title: 'Project workflow overview',
      bodyMarkdown: '```mermaid\nflowchart TD\n  A-->B\n```',
      createdBy: 'human',
      version: 1,
      createdAt: now,
      updatedAt: now,
    );
  }

  test('seeds sample project with tasks, subtasks, and linked Mermaid note on first run when only General exists', () async {
    final projectsRepo = _MockProjectsRepository();
    final tasksRepo = _MockTasksRepository();
    final notesRepo = _MockNotesRepository();
    final storage = _MockSecureStorage();
    final syncEngine = _MockSyncEngine();

    when(() => projectsRepo.syncEngine).thenReturn(syncEngine);
    when(() => syncEngine.syncNow()).thenAnswer((_) async {});
    when(() => storage.read(key: 'not_sample_seeded_user-1'))
        .thenAnswer((_) async => null);
    when(() => storage.write(key: 'not_sample_seeded_user-1', value: 'true'))
        .thenAnswer((_) async {});
    when(() => projectsRepo.watchProjects(includeArchived: true)).thenAnswer(
      (_) => Stream.value([
        makeProject(id: 'inbox-1', name: 'General', isInbox: true),
      ]),
    );
    when(
      () => projectsRepo.createProject(
        name: any(named: 'name'),
        triggerSync: any(named: 'triggerSync'),
      ),
    ).thenAnswer(
      (_) async =>
          makeProject(id: 'sample-1', name: 'Getting Started', isInbox: false),
    );
    var taskCounter = 0;
    when(
      () => tasksRepo.createTask(
        projectId: any(named: 'projectId'),
        title: any(named: 'title'),
        description: any(named: 'description'),
        status: any(named: 'status'),
        parentId: any(named: 'parentId'),
        triggerSync: any(named: 'triggerSync'),
      ),
    ).thenAnswer((invocation) async {
      taskCounter += 1;
      return makeTask(
        id: 'task-$taskCounter',
        projectId: invocation.namedArguments[#projectId] as String,
        title: invocation.namedArguments[#title] as String,
        status: invocation.namedArguments[#status] as TaskStatus,
        parentId: invocation.namedArguments[#parentId] as String?,
      );
    });
    when(
      () => notesRepo.createNoteFromTask(
        taskId: any(named: 'taskId'),
        title: any(named: 'title'),
        bodyMarkdown: any(named: 'bodyMarkdown'),
        triggerSync: any(named: 'triggerSync'),
      ),
    ).thenAnswer(
      (_) async => (
        note: makeNote(id: 'note-1', projectId: 'sample-1'),
        link: TaskNoteLink(
          id: 'link-1',
          projectId: 'sample-1',
          taskId: 'task-1',
          noteId: 'note-1',
          createdBy: 'human',
          version: 1,
          createdAt: now,
          updatedAt: now,
        ),
      ),
    );

    final seeder = SampleProjectSeeder(
      projectsRepository: projectsRepo,
      tasksRepository: tasksRepo,
      notesRepository: notesRepo,
      secureStorage: storage,
    );

    final seeded = await seeder.seedIfFirstRun(userId: 'user-1');

    expect(seeded, isTrue);
    verify(
      () => projectsRepo.createProject(
        name: 'Getting Started',
        triggerSync: false,
      ),
    ).called(1);
    verify(
      () => tasksRepo.createTask(
        projectId: 'sample-1',
        title: any(named: 'title'),
        description: any(named: 'description'),
        status: any(named: 'status'),
        parentId: null,
        triggerSync: false,
      ),
    ).called(3);
    verify(
      () => tasksRepo.createTask(
        projectId: 'sample-1',
        title: any(named: 'title'),
        description: any(named: 'description'),
        status: any(named: 'status'),
        parentId: 'task-1',
        triggerSync: false,
      ),
    ).called(2);
    final noteCall = verify(
      () => notesRepo.createNoteFromTask(
        taskId: 'task-1',
        title: any(named: 'title'),
        bodyMarkdown: captureAny(named: 'bodyMarkdown'),
        triggerSync: false,
      ),
    );
    noteCall.called(1);
    verify(() => syncEngine.syncNow()).called(1);
    final markdown = noteCall.captured.single as String;
    expect(markdown, contains('```mermaid'));
    expect(markdown, contains('[['));
    verify(() => storage.write(key: 'not_sample_seeded_user-1', value: 'true'))
        .called(1);
  });

  test(
    'does not re-seed when already marked seeded or when custom projects exist',
    () async {
      final projectsRepo = _MockProjectsRepository();
      final tasksRepo = _MockTasksRepository();
      final notesRepo = _MockNotesRepository();
      final storage = _MockSecureStorage();

      when(() => storage.read(key: 'not_sample_seeded_user-done'))
          .thenAnswer((_) async => 'true');
      final seeder = SampleProjectSeeder(
        projectsRepository: projectsRepo,
        tasksRepository: tasksRepo,
        notesRepository: notesRepo,
        secureStorage: storage,
      );

      expect(await seeder.seedIfFirstRun(userId: 'user-done'), isFalse);
      verifyNever(() => projectsRepo.createProject(name: any(named: 'name')));

      when(() => storage.read(key: 'not_sample_seeded_user-existing'))
          .thenAnswer((_) async => null);
      when(
        () => storage.write(
          key: 'not_sample_seeded_user-existing',
          value: 'true',
        ),
      ).thenAnswer((_) async {});
      when(() => projectsRepo.watchProjects(includeArchived: true)).thenAnswer(
        (_) => Stream.value([
          makeProject(id: 'inbox-1', name: 'General', isInbox: true),
          makeProject(id: 'custom-1', name: 'My Thesis', isInbox: false),
        ]),
      );

      expect(await seeder.seedIfFirstRun(userId: 'user-existing'), isFalse);
      verifyNever(() => projectsRepo.createProject(name: any(named: 'name')));
      verify(
        () => storage.write(
          key: 'not_sample_seeded_user-existing',
          value: 'true',
        ),
      ).called(1);
    },
  );
}
