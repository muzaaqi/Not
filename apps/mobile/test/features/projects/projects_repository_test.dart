import 'dart:convert';

import 'package:drift/drift.dart' show DatabaseConnection;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:not_mobile/core/database/app_database.dart';
import 'package:not_mobile/core/database/tables.dart';
import 'package:not_mobile/core/strings/app_strings.dart';
import 'package:not_mobile/core/sync/sync_engine.dart';
import 'package:not_mobile/features/projects/data/projects_repository.dart';

class MockSyncEngine extends Mock implements SyncEngine {}

void main() {
  late AppDatabase database;
  late MockSyncEngine syncEngine;
  late ProjectsRepository repository;

  setUp(() {
    database = AppDatabase(
      DatabaseConnection(
        NativeDatabase.memory(),
        closeStreamsSynchronously: true,
      ),
    );
    syncEngine = MockSyncEngine();
    when(() => syncEngine.syncNow()).thenAnswer((_) async {});
    repository = ProjectsRepository(database: database, syncEngine: syncEngine);
  });

  tearDown(() async {
    await database.close();
  });

  test(
    'createProject writes locally as pending and enqueues outbox create',
    () async {
      final created = await repository.createProject(
        name: 'Mobile Roadmap',
        icon: 'folder',
      );

      expect(created.name, 'Mobile Roadmap');
      expect(created.icon, 'folder');
      expect(created.hasPendingSync, isTrue);

      final outbox = await database.listAllOutbox();
      expect(outbox.length, 1);
      expect(outbox.first.entityType, 'projects');
      expect(outbox.first.operation, 'create');
      expect(jsonDecode(outbox.first.payloadJson), {
        'name': 'Mobile Roadmap',
        'icon': 'folder',
      });
      verify(() => syncEngine.syncNow()).called(1);
    },
  );

  test('updateProject clears icon explicitly using null payload key', () async {
    final now = DateTime.utc(2026, 12, 25, 10, 0);
    await database.upsertProject(
      id: 'proj_1',
      name: 'Docs',
      icon: 'book',
      isInbox: false,
      createdBy: 'human',
      version: 2,
      createdAt: now,
      updatedAt: now,
      syncState: SyncState.synced,
    );

    await repository.updateProject(projectId: 'proj_1', icon: (value: null));

    final updated = await database.getProjectById('proj_1');
    expect(updated?.icon, isNull);
    expect(updated?.syncState, SyncState.pending.name);

    final outbox = await database.listAllOutbox();
    expect(outbox.length, 1);
    expect(outbox.first.expectedVersion, 2);
    final payload =
        jsonDecode(outbox.first.payloadJson) as Map<String, Object?>;
    expect(payload.containsKey('icon'), isTrue);
    expect(payload['icon'], isNull);
  });

  test('protects General inbox from archive and delete locally', () async {
    final now = DateTime.utc(2026, 12, 25, 10, 0);
    await database.upsertProject(
      id: 'proj_inbox',
      name: 'General',
      isInbox: true,
      createdBy: 'human',
      version: 1,
      createdAt: now,
      updatedAt: now,
      syncState: SyncState.synced,
    );

    await expectLater(
      repository.updateProject(projectId: 'proj_inbox', archived: true),
      throwsA(
        isA<StateError>().having(
          (error) => error.message,
          'message',
          AppStrings.generalProtectedError,
        ),
      ),
    );
    await expectLater(
      repository.deleteProject('proj_inbox'),
      throwsA(
        isA<StateError>().having(
          (error) => error.message,
          'message',
          AppStrings.generalProtectedError,
        ),
      ),
    );
    expect(await database.listAllOutbox(), isEmpty);
  });

  test(
    'deleteProject cascades soft-delete to local tasks, notes, and links',
    () async {
      final now = DateTime.utc(2026, 12, 25, 10, 0);
      await database.upsertProject(
        id: 'proj_del',
        name: 'Delete Me',
        isInbox: false,
        createdBy: 'human',
        version: 1,
        createdAt: now,
        updatedAt: now,
      );
      await database.upsertTask(
        id: 'task_del',
        projectId: 'proj_del',
        title: 'Child task',
        status: 'todo',
        description: '',
        position: 1024,
        createdBy: 'human',
        version: 1,
        createdAt: now,
        updatedAt: now,
      );
      await database.upsertNote(
        id: 'note_del',
        projectId: 'proj_del',
        title: 'Child note',
        bodyPreview: 'Preview',
        createdBy: 'human',
        version: 1,
        createdAt: now,
        updatedAt: now,
      );
      await database.upsertLink(
        id: 'link_del',
        projectId: 'proj_del',
        taskId: 'task_del',
        noteId: 'note_del',
        createdBy: 'human',
        version: 1,
        createdAt: now,
        updatedAt: now,
      );

      await repository.deleteProject('proj_del');

      expect(await database.getProjectById('proj_del'), isNull);
      expect(await database.getTaskById('task_del'), isNull);
      expect(await database.getNoteById('note_del'), isNull);
      expect(await database.watchLinksForTask('task_del').first, isEmpty);
    },
  );
}
