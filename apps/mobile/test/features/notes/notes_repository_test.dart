import 'dart:convert';

import 'package:drift/drift.dart' show DatabaseConnection;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:not_api_client/not_api_client.dart';
import 'package:not_mobile/core/database/app_database.dart';
import 'package:not_mobile/core/sync/sync_engine.dart';
import 'package:not_mobile/features/notes/data/notes_repository.dart';

class MockSyncEngine extends Mock implements SyncEngine {}

class MockApiClient extends Mock implements ApiClient {}

void main() {
  late AppDatabase database;
  late MockSyncEngine syncEngine;
  late MockApiClient apiClient;
  late NotesRepository repository;
  final now = DateTime.utc(2026, 12, 25, 10, 0);

  setUp(() async {
    database = AppDatabase(
      DatabaseConnection(
        NativeDatabase.memory(),
        closeStreamsSynchronously: true,
      ),
    );
    syncEngine = MockSyncEngine();
    apiClient = MockApiClient();
    when(() => syncEngine.syncNow()).thenAnswer((_) async {});
    repository = NotesRepository(
      database: database,
      syncEngine: syncEngine,
      apiClient: apiClient,
    );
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
    await database.upsertTask(
      id: 'task_1',
      projectId: 'proj_a',
      title: 'Task 1',
      status: 'doing',
      description: '',
      position: 1024,
      createdBy: 'human',
      version: 1,
      createdAt: now,
      updatedAt: now,
    );
  });

  tearDown(() async {
    await database.close();
  });

  test('createNoteFromTask creates note, link, and single outbox op', () async {
    final result = await repository.createNoteFromTask(
      taskId: 'task_1',
      title: 'Design notes',
      bodyMarkdown: '# Heading\n\nDetails',
    );

    expect(result.note.projectId, 'proj_a');
    expect(result.link.taskId, 'task_1');
    expect(result.link.noteId, result.note.id);
    expect(await database.watchLinksForTask('task_1').first, hasLength(1));

    final outbox = await database.listAllOutbox();
    expect(outbox.length, 1);
    expect(outbox.first.entityType, 'tasks');
    expect(outbox.first.operation, 'create_note');
    expect((jsonDecode(outbox.first.payloadJson) as Map)['task_id'], 'task_1');
  });

  test(
    'getNoteDetail fetches and caches bodyMarkdown when only preview cached',
    () async {
      await database.upsertNote(
        id: 'note_summary',
        projectId: 'proj_a',
        title: 'Summary only',
        bodyPreview: 'Short preview...',
        bodyMarkdown: null,
        createdBy: 'human',
        version: 3,
        createdAt: now,
        updatedAt: now,
      );
      when(() => apiClient.getNotesByNoteId(noteId: 'note_summary')).thenAnswer(
        (_) async => GetNotesByNoteIdResponse200(
          id: 'note_summary',
          projectId: 'proj_a',
          title: 'Summary only',
          bodyMarkdown: 'Full markdown body from API',
          color: null,
          pinnedAt: null,
          isContext: false,
          createdBy: GetNotesByNoteIdResponse200CreatedBy.human,
          createdByLabel: null,
          createdAt: now,
          updatedAt: now,
          version: 3,
        ),
      );

      final detail = await repository.getNoteDetail('note_summary');
      expect(detail?.bodyMarkdown, 'Full markdown body from API');

      final cached = await database.getNoteById('note_summary');
      expect(cached?.bodyMarkdown, 'Full markdown body from API');
    },
  );

  test('moveNote soft-deletes local links in the same transaction', () async {
    await database.upsertNote(
      id: 'note_move',
      projectId: 'proj_a',
      title: 'Move me',
      bodyPreview: 'Preview',
      bodyMarkdown: 'Body',
      createdBy: 'human',
      version: 4,
      createdAt: now,
      updatedAt: now,
    );
    await database.upsertLink(
      id: 'link_move',
      projectId: 'proj_a',
      taskId: 'task_1',
      noteId: 'note_move',
      createdBy: 'human',
      version: 1,
      createdAt: now,
      updatedAt: now,
    );

    await repository.moveNote(noteId: 'note_move', targetProjectId: 'proj_b');

    expect((await database.getNoteById('note_move'))?.projectId, 'proj_b');
    expect(await database.watchLinksForTask('task_1').first, isEmpty);
    final outbox = await database.listAllOutbox();
    expect(outbox.single.entityType, 'notes');
    expect(outbox.single.operation, 'move');
    expect(outbox.single.expectedVersion, 4);
  });

  test(
    'getNoteDetail preserves pending local title edit when caching body',
    () async {
      await database.upsertNote(
        id: 'note_pending',
        projectId: 'proj_a',
        title: 'Local renamed title',
        bodyPreview: 'Preview',
        bodyMarkdown: null,
        createdBy: 'human',
        version: 1,
        createdAt: now,
        updatedAt: now,
      );
      await repository.updateNote(
        noteId: 'note_pending',
        title: 'Local renamed title',
      );
      when(() => apiClient.getNotesByNoteId(noteId: 'note_pending')).thenAnswer(
        (_) async => GetNotesByNoteIdResponse200(
          id: 'note_pending',
          projectId: 'proj_a',
          title: 'Old server title',
          bodyMarkdown: 'Server body',
          color: null,
          pinnedAt: null,
          isContext: false,
          createdBy: GetNotesByNoteIdResponse200CreatedBy.human,
          createdByLabel: null,
          createdAt: now,
          updatedAt: now,
          version: 1,
        ),
      );

      final detail = await repository.getNoteDetail('note_pending');
      expect(detail?.title, 'Local renamed title');
      expect(detail?.bodyMarkdown, 'Server body');
      expect(detail?.hasPendingSync, isTrue);
    },
  );
}
