import 'dart:convert';

import 'package:drift/drift.dart' show DatabaseConnection;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:not_mobile/core/database/app_database.dart';
import 'package:not_mobile/core/database/tables.dart';
import 'package:not_mobile/core/sync/sync_engine.dart';
import 'package:not_mobile/features/tasks/data/task_model.dart';
import 'package:not_mobile/features/tasks/data/tasks_repository.dart';

class MockSyncEngine extends Mock implements SyncEngine {}

void main() {
  late AppDatabase database;
  late MockSyncEngine syncEngine;
  late TasksRepository repository;
  final now = DateTime.utc(2026, 12, 25, 10, 0);

  setUp(() async {
    database = AppDatabase(
      DatabaseConnection(
        NativeDatabase.memory(),
        closeStreamsSynchronously: true,
      ),
    );
    syncEngine = MockSyncEngine();
    when(() => syncEngine.syncNow()).thenAnswer((_) async {});
    repository = TasksRepository(database: database, syncEngine: syncEngine);
    await database.upsertProject(
      id: 'proj_a',
      name: 'Project A',
      isInbox: false,
      createdBy: 'human',
      version: 1,
      createdAt: now,
      updatedAt: now,
    );
    await database.upsertProject(
      id: 'proj_b',
      name: 'Project B',
      isInbox: false,
      createdBy: 'human',
      version: 1,
      createdAt: now,
      updatedAt: now,
    );
  });

  tearDown(() async {
    await database.close();
  });

  test(
    'createTask assigns gap-based position step 1024 and queues outbox',
    () async {
      final first = await repository.createTask(
        projectId: 'proj_a',
        title: 'First task',
      );
      final second = await repository.createTask(
        projectId: 'proj_a',
        title: 'Second task',
      );

      expect(first.position, 1024);
      expect(second.position, 2048);
      expect(first.status, TaskStatus.todo);
      expect(first.hasPendingSync, isTrue);

      final outbox = await database.listAllOutbox();
      expect(outbox.length, 2);
      expect(outbox.first.entityType, 'tasks');
      expect(outbox.first.operation, 'create');
      expect(
        (jsonDecode(outbox.first.payloadJson) as Map)['project_id'],
        'proj_a',
      );
    },
  );

  test('advanceStatus progresses todo -> doing -> done', () async {
    final task = await repository.createTask(
      projectId: 'proj_a',
      title: 'Ship mobile core',
    );

    await repository.advanceStatus(task.id);
    expect((await database.getTaskById(task.id))?.status, 'doing');

    await repository.advanceStatus(task.id);
    expect((await database.getTaskById(task.id))?.status, 'done');
  });

  test('moveTask updates subtasks and soft-deletes links atomically', () async {
    await database.upsertTask(
      id: 'parent_1',
      projectId: 'proj_a',
      title: 'Parent',
      status: 'doing',
      description: '',
      position: 1024,
      createdBy: 'human',
      version: 2,
      createdAt: now,
      updatedAt: now,
    );
    await database.upsertTask(
      id: 'sub_1',
      projectId: 'proj_a',
      parentId: 'parent_1',
      title: 'Child',
      status: 'todo',
      description: '',
      position: 1024,
      createdBy: 'human',
      version: 1,
      createdAt: now,
      updatedAt: now,
    );
    await database.upsertNote(
      id: 'note_1',
      projectId: 'proj_a',
      title: 'Linked note',
      bodyPreview: 'Preview',
      createdBy: 'human',
      version: 1,
      createdAt: now,
      updatedAt: now,
    );
    await database.upsertLink(
      id: 'link_1',
      projectId: 'proj_a',
      taskId: 'parent_1',
      noteId: 'note_1',
      createdBy: 'human',
      version: 1,
      createdAt: now,
      updatedAt: now,
    );

    await repository.moveTask(taskId: 'parent_1', targetProjectId: 'proj_b');

    expect((await database.getTaskById('parent_1'))?.projectId, 'proj_b');
    expect((await database.getTaskById('sub_1'))?.projectId, 'proj_b');
    expect(await database.watchLinksForTask('parent_1').first, isEmpty);

    final outbox = await database.listAllOutbox();
    expect(outbox.single.operation, 'move');
    expect(outbox.single.expectedVersion, 2);
    expect(
      (jsonDecode(outbox.single.payloadJson) as Map)['target_project_id'],
      'proj_b',
    );
    expect(
      (await database.getTaskById('parent_1'))?.syncState,
      SyncState.pending.name,
    );
  });

  test('moveTask rejects subtasks and same-project moves', () async {
    await database.upsertTask(
      id: 'p_root',
      projectId: 'proj_a',
      title: 'Root',
      status: 'todo',
      description: '',
      position: 1024,
      createdBy: 'human',
      version: 1,
      createdAt: now,
      updatedAt: now,
    );
    await database.upsertTask(
      id: 'p_sub',
      projectId: 'proj_a',
      parentId: 'p_root',
      title: 'Sub',
      status: 'todo',
      description: '',
      position: 1024,
      createdBy: 'human',
      version: 1,
      createdAt: now,
      updatedAt: now,
    );

    await expectLater(
      repository.moveTask(taskId: 'p_sub', targetProjectId: 'proj_b'),
      throwsA(isA<StateError>()),
    );
    await expectLater(
      repository.moveTask(taskId: 'p_root', targetProjectId: 'proj_a'),
      throwsA(isA<StateError>()),
    );
  });
}
