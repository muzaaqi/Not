import 'package:drift/drift.dart' show DatabaseConnection;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:not_mobile/core/database/app_database.dart';
import 'package:not_mobile/core/database/tables.dart';
import 'package:not_mobile/features/projects/data/project_task_counts.dart';

void main() {
  late AppDatabase database;

  setUp(() {
    database = AppDatabase(
      DatabaseConnection(
        NativeDatabase.memory(),
        closeStreamsSynchronously: true,
      ),
    );
  });

  tearDown(() async {
    await database.close();
  });

  test(
    'orders projects with General first, then pinned, then updated',
    () async {
      final baseTime = DateTime.utc(2026, 12, 25, 10, 0);
      await database.upsertProject(
        id: 'proj_recent',
        name: 'Recent',
        isInbox: false,
        createdBy: 'human',
        version: 1,
        createdAt: baseTime,
        updatedAt: baseTime.add(const Duration(minutes: 30)),
      );
      await database.upsertProject(
        id: 'proj_pinned',
        name: 'Pinned',
        isInbox: false,
        pinnedAt: baseTime.add(const Duration(minutes: 10)),
        createdBy: 'human',
        version: 1,
        createdAt: baseTime,
        updatedAt: baseTime.add(const Duration(minutes: 5)),
      );
      await database.upsertProject(
        id: 'proj_inbox',
        name: 'General',
        isInbox: true,
        createdBy: 'human',
        version: 1,
        createdAt: baseTime,
        updatedAt: baseTime,
      );
      await database.upsertProject(
        id: 'proj_archived',
        name: 'Archived',
        isInbox: false,
        archivedAt: baseTime,
        createdBy: 'human',
        version: 1,
        createdAt: baseTime,
        updatedAt: baseTime.add(const Duration(hours: 1)),
      );
      await database.upsertProject(
        id: 'proj_deleted',
        name: 'Deleted',
        isInbox: false,
        deletedAt: baseTime,
        createdBy: 'human',
        version: 1,
        createdAt: baseTime,
        updatedAt: baseTime.add(const Duration(hours: 2)),
      );

      final projects = await database.watchProjects().first;
      expect(projects.map((project) => project.id).toList(), [
        'proj_inbox',
        'proj_pinned',
        'proj_recent',
      ]);
    },
  );

  test(
    'watchActiveTasks returns only doing tasks in active projects',
    () async {
      final now = DateTime.utc(2026, 12, 25, 10, 0);
      await database.upsertProject(
        id: 'proj_active',
        name: 'Active Project',
        isInbox: false,
        createdBy: 'human',
        version: 1,
        createdAt: now,
        updatedAt: now,
      );
      await database.upsertProject(
        id: 'proj_archived',
        name: 'Archived Project',
        isInbox: false,
        archivedAt: now,
        createdBy: 'human',
        version: 1,
        createdAt: now,
        updatedAt: now,
      );
      await database.upsertTask(
        id: 'task_doing',
        projectId: 'proj_active',
        title: 'Doing task',
        status: 'doing',
        description: '',
        position: 1024,
        createdBy: 'human',
        version: 1,
        createdAt: now,
        updatedAt: now,
      );
      await database.upsertTask(
        id: 'task_todo',
        projectId: 'proj_active',
        title: 'Todo task',
        status: 'todo',
        description: '',
        position: 2048,
        createdBy: 'human',
        version: 1,
        createdAt: now,
        updatedAt: now,
      );
      await database.upsertTask(
        id: 'task_archived_proj',
        projectId: 'proj_archived',
        title: 'Hidden task',
        status: 'doing',
        description: '',
        position: 1024,
        createdBy: 'human',
        version: 1,
        createdAt: now,
        updatedAt: now,
      );
      await database.upsertTask(
        id: 'task_doing_subtask',
        projectId: 'proj_active',
        parentId: 'task_doing',
        title: 'Doing subtask',
        status: 'doing',
        description: '',
        position: 1024,
        createdBy: 'human',
        version: 1,
        createdAt: now,
        updatedAt: now,
      );
      await database.upsertTask(
        id: 'task_doing_deleted',
        projectId: 'proj_active',
        title: 'Deleted doing task',
        status: 'doing',
        description: '',
        position: 3072,
        createdBy: 'human',
        version: 1,
        createdAt: now,
        updatedAt: now,
        deletedAt: now,
      );
      await database.upsertProject(
        id: 'proj_deleted',
        name: 'Deleted Project',
        isInbox: false,
        deletedAt: now,
        createdBy: 'human',
        version: 1,
        createdAt: now,
        updatedAt: now,
      );
      await database.upsertTask(
        id: 'task_deleted_proj',
        projectId: 'proj_deleted',
        title: 'Task in deleted project',
        status: 'doing',
        description: '',
        position: 1024,
        createdBy: 'human',
        version: 1,
        createdAt: now,
        updatedAt: now,
      );

      final active = await database.watchActiveTasks().first;
      expect(active.map((row) => row.task.id).toList(), ['task_doing']);
      expect(active.first.projectName, 'Active Project');
    },
  );

  test(
    'enqueueOutbox returns operations in FIFO order and clears cleanly',
    () async {
      final now = DateTime.utc(2026, 12, 25, 10, 0);
      await database.enqueueOutbox(
        entityType: 'tasks',
        entityId: 'task_1',
        operation: 'create',
        payloadJson: '{"title":"First"}',
        createdAt: now,
      );
      await database.enqueueOutbox(
        entityType: 'tasks',
        entityId: 'task_1',
        operation: 'update',
        payloadJson: '{"title":"Updated"}',
        expectedVersion: 1,
        createdAt: now.add(const Duration(seconds: 1)),
      );

      final queued = await database.listPendingOutbox();
      expect(queued.map((op) => op.operation).toList(), ['create', 'update']);
      expect(
        await database.hasPendingOutboxForEntity('tasks', 'task_1'),
        isTrue,
      );

      await database.upsertProject(
        id: 'proj_1',
        name: 'Sample',
        isInbox: false,
        createdBy: 'human',
        version: 1,
        createdAt: now,
        updatedAt: now,
        syncState: SyncState.synced,
      );
      await database.clearAllUserData();

      expect(await database.listPendingOutbox(), isEmpty);
      expect(
        await database.watchProjects(includeArchived: true).first,
        isEmpty,
      );
    },
  );

  test(
    'remapEntityId updates only known ID keys and preserves user text',
    () async {
      final now = DateTime.utc(2026, 12, 25, 10, 0);
      await database.upsertProject(
        id: 'local_p',
        name: 'Temp',
        isInbox: false,
        createdBy: 'human',
        version: 1,
        createdAt: now,
        updatedAt: now,
      );
      await database.enqueueOutbox(
        entityType: 'tasks',
        entityId: 'local_t',
        operation: 'create',
        payloadJson:
            '{"project_id":"local_p","title":"Mentions \\"local_p\\" in text"}',
        createdAt: now,
      );

      await database.remapEntityId(
        entityType: 'projects',
        oldId: 'local_p',
        newId: 'srv_p',
        afterOutboxId: 0,
      );

      final outbox = await database.listAllOutbox();
      expect(outbox.single.payloadJson, contains('"project_id":"srv_p"'));
      expect(
        outbox.single.payloadJson,
        contains(r'Mentions \"local_p\" in text'),
      );
    },
  );

  test('watchProjectTaskCounts counts top-level active tasks by status and excludes subtasks and deleted tasks', () async {
    final now = DateTime.utc(2026, 12, 26, 7, 0);
    await database.upsertProject(
      id: 'p1',
      name: 'Project 1',
      isInbox: false,
      createdBy: 'human',
      version: 1,
      createdAt: now,
      updatedAt: now,
    );
    await database.upsertProject(
      id: 'p2',
      name: 'Project 2',
      isInbox: false,
      createdBy: 'human',
      version: 1,
      createdAt: now,
      updatedAt: now,
    );

    await database.upsertTask(
      id: 't1',
      projectId: 'p1',
      title: 'Todo 1',
      status: 'todo',
      description: '',
      position: 1024,
      createdBy: 'human',
      version: 1,
      createdAt: now,
      updatedAt: now,
    );
    await database.upsertTask(
      id: 't2',
      projectId: 'p1',
      title: 'Todo 2',
      status: 'todo',
      description: '',
      position: 2048,
      createdBy: 'human',
      version: 1,
      createdAt: now,
      updatedAt: now,
    );
    await database.upsertTask(
      id: 't3',
      projectId: 'p1',
      title: 'Doing 1',
      status: 'doing',
      description: '',
      position: 1024,
      createdBy: 'human',
      version: 1,
      createdAt: now,
      updatedAt: now,
    );
    await database.upsertTask(
      id: 't4',
      projectId: 'p1',
      title: 'Done 1',
      status: 'done',
      description: '',
      position: 1024,
      createdBy: 'human',
      version: 1,
      createdAt: now,
      updatedAt: now,
    );
    await database.upsertTask(
      id: 'sub1',
      projectId: 'p1',
      parentId: 't1',
      title: 'Subtask',
      status: 'todo',
      description: '',
      position: 1024,
      createdBy: 'human',
      version: 1,
      createdAt: now,
      updatedAt: now,
    );
    await database.upsertTask(
      id: 'del1',
      projectId: 'p1',
      title: 'Deleted',
      status: 'todo',
      description: '',
      position: 3072,
      createdBy: 'human',
      version: 1,
      createdAt: now,
      updatedAt: now,
      deletedAt: now,
    );

    final counts = await database.watchProjectTaskCounts().first;
    expect(counts['p1'], const ProjectTaskCounts(todo: 2, doing: 1, done: 1));
    expect(counts['p1']!.total, 4);
    expect(counts['p1']!.progress, 0.25);
    expect(counts['p2'], isNull);
  });

  test('watchTaskLinkCounts counts active linked notes per task and excludes deleted links', () async {
    final now = DateTime.utc(2026, 12, 26, 8, 0);
    await database.upsertProject(
      id: 'p1',
      name: 'Project 1',
      isInbox: false,
      createdBy: 'human',
      version: 1,
      createdAt: now,
      updatedAt: now,
    );
    await database.upsertTask(
      id: 't1',
      projectId: 'p1',
      title: 'Task 1',
      status: 'todo',
      description: '',
      position: 1024,
      createdBy: 'human',
      version: 1,
      createdAt: now,
      updatedAt: now,
    );
    await database.upsertNote(
      id: 'n1',
      projectId: 'p1',
      title: 'Note 1',
      bodyPreview: 'Body',
      createdBy: 'human',
      version: 1,
      createdAt: now,
      updatedAt: now,
    );
    await database.upsertNote(
      id: 'n2',
      projectId: 'p1',
      title: 'Note 2',
      bodyPreview: 'Body',
      createdBy: 'human',
      version: 1,
      createdAt: now,
      updatedAt: now,
    );
    await database.upsertLink(
      id: 'l1',
      projectId: 'p1',
      taskId: 't1',
      noteId: 'n1',
      createdBy: 'human',
      version: 1,
      createdAt: now,
      updatedAt: now,
    );
    await database.upsertLink(
      id: 'l2',
      projectId: 'p1',
      taskId: 't1',
      noteId: 'n2',
      createdBy: 'human',
      version: 1,
      createdAt: now,
      updatedAt: now,
      deletedAt: now,
    );

    final counts = await database.watchTaskLinkCounts('p1').first;
    expect(counts, {'t1': 1});
  });

  test('watchAllSubtaskCounts and watchAllTaskLinkCounts aggregate active rows across projects', () async {
    final now = DateTime.utc(2026, 12, 26, 9, 0);
    for (final id in ['p1', 'p2']) {
      await database.upsertProject(
        id: id,
        name: 'Project $id',
        isInbox: false,
        createdBy: 'human',
        version: 1,
        createdAt: now,
        updatedAt: now,
      );
    }
    await database.upsertTask(
      id: 't1',
      projectId: 'p1',
      title: 'Parent 1',
      status: 'doing',
      description: '',
      position: 1024,
      createdBy: 'human',
      version: 1,
      createdAt: now,
      updatedAt: now,
    );
    await database.upsertTask(
      id: 't2',
      projectId: 'p2',
      title: 'Parent 2',
      status: 'doing',
      description: '',
      position: 1024,
      createdBy: 'human',
      version: 1,
      createdAt: now,
      updatedAt: now,
    );
    await database.upsertTask(
      id: 'sub1',
      projectId: 'p1',
      parentId: 't1',
      title: 'Done sub',
      status: 'done',
      description: '',
      position: 1024,
      createdBy: 'human',
      version: 1,
      createdAt: now,
      updatedAt: now,
    );
    await database.upsertTask(
      id: 'sub2',
      projectId: 'p1',
      parentId: 't1',
      title: 'Todo sub',
      status: 'todo',
      description: '',
      position: 2048,
      createdBy: 'human',
      version: 1,
      createdAt: now,
      updatedAt: now,
    );
    await database.upsertTask(
      id: 'sub_deleted',
      projectId: 'p1',
      parentId: 't1',
      title: 'Deleted sub',
      status: 'done',
      description: '',
      position: 3072,
      createdBy: 'human',
      version: 1,
      createdAt: now,
      updatedAt: now,
      deletedAt: now,
    );
    await database.upsertTask(
      id: 'sub3',
      projectId: 'p2',
      parentId: 't2',
      title: 'P2 sub',
      status: 'doing',
      description: '',
      position: 1024,
      createdBy: 'human',
      version: 1,
      createdAt: now,
      updatedAt: now,
    );
    await database.upsertNote(
      id: 'n1',
      projectId: 'p1',
      title: 'Note 1',
      bodyPreview: 'Body',
      createdBy: 'human',
      version: 1,
      createdAt: now,
      updatedAt: now,
    );
    await database.upsertNote(
      id: 'n2',
      projectId: 'p2',
      title: 'Note 2',
      bodyPreview: 'Body',
      createdBy: 'human',
      version: 1,
      createdAt: now,
      updatedAt: now,
    );
    await database.upsertLink(
      id: 'l1',
      projectId: 'p1',
      taskId: 't1',
      noteId: 'n1',
      createdBy: 'human',
      version: 1,
      createdAt: now,
      updatedAt: now,
    );
    await database.upsertLink(
      id: 'l2',
      projectId: 'p2',
      taskId: 't2',
      noteId: 'n2',
      createdBy: 'human',
      version: 1,
      createdAt: now,
      updatedAt: now,
    );
    await database.upsertLink(
      id: 'l_deleted',
      projectId: 'p2',
      taskId: 't2',
      noteId: 'n2',
      createdBy: 'human',
      version: 1,
      createdAt: now,
      updatedAt: now,
      deletedAt: now,
    );

    final subtaskCounts = await database.watchAllSubtaskCounts().first;
    expect(subtaskCounts, {
      't1': (total: 2, done: 1),
      't2': (total: 1, done: 0),
    });

    final linkCounts = await database.watchAllTaskLinkCounts().first;
    expect(linkCounts, {'t1': 1, 't2': 1});
  });

  test(
    'watchNoteById, watchLinksForNote, and watchAllNoteLinkCounts reflect active notes and links',
    () async {
      final now = DateTime.utc(2026, 12, 26, 10, 0);
      for (final id in ['p1', 'p2']) {
        await database.upsertProject(
          id: id,
          name: 'Project $id',
          isInbox: false,
          createdBy: 'human',
          version: 1,
          createdAt: now,
          updatedAt: now,
        );
      }
      await database.upsertTask(
        id: 't1',
        projectId: 'p1',
        title: 'Task 1',
        status: 'todo',
        description: '',
        position: 1024,
        createdBy: 'human',
        version: 1,
        createdAt: now,
        updatedAt: now,
      );
      await database.upsertTask(
        id: 't2',
        projectId: 'p2',
        title: 'Task 2',
        status: 'doing',
        description: '',
        position: 1024,
        createdBy: 'human',
        version: 1,
        createdAt: now,
        updatedAt: now,
      );
      await database.upsertNote(
        id: 'n1',
        projectId: 'p1',
        title: 'Note 1',
        bodyPreview: '# Hello',
        bodyMarkdown: '# Hello\n\nFull content',
        createdBy: 'human',
        version: 1,
        createdAt: now,
        updatedAt: now,
      );
      await database.upsertNote(
        id: 'n2',
        projectId: 'p2',
        title: 'Note 2',
        bodyPreview: 'Preview 2',
        createdBy: 'human',
        version: 1,
        createdAt: now,
        updatedAt: now,
      );
      await database.upsertLink(
        id: 'l1',
        projectId: 'p1',
        taskId: 't1',
        noteId: 'n1',
        createdBy: 'human',
        version: 1,
        createdAt: now,
        updatedAt: now,
      );
      await database.upsertLink(
        id: 'l2',
        projectId: 'p2',
        taskId: 't2',
        noteId: 'n2',
        createdBy: 'human',
        version: 1,
        createdAt: now,
        updatedAt: now,
      );
      await database.upsertLink(
        id: 'l3',
        projectId: 'p1',
        taskId: 't1',
        noteId: 'n1',
        createdBy: 'human',
        version: 1,
        createdAt: now,
        updatedAt: now,
        deletedAt: now,
      );

      final watched = await database.watchNoteById('n1').first;
      expect(watched?.id, 'n1');
      expect(watched?.bodyMarkdown, '# Hello\n\nFull content');

      final noteLinks = await database.watchLinksForNote('n1').first;
      expect(noteLinks.map((link) => link.id).toList(), ['l1']);

      final noteLinkCounts = await database.watchAllNoteLinkCounts().first;
      expect(noteLinkCounts, {'n1': 1, 'n2': 1});
    },
  );
}
