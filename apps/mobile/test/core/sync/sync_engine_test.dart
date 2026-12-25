import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:drift/drift.dart' show DatabaseConnection;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:not_api_client/not_api_client.dart';
import 'package:not_mobile/core/database/app_database.dart';
import 'package:not_mobile/core/database/tables.dart';
import 'package:not_mobile/core/sync/conflict_resolver.dart';
import 'package:not_mobile/core/sync/sync_engine.dart';

class MockApiClient extends Mock implements ApiClient {}

class _FakePostProjectsRequest extends Fake implements PostProjectsRequest {}

class _FakePatchProjectsByProjectIdRequest extends Fake
    implements PatchProjectsByProjectIdRequest {}

class _FakePostProjectsByProjectIdTasksRequest extends Fake
    implements PostProjectsByProjectIdTasksRequest {}

class _FakePatchTasksByTaskIdRequest extends Fake
    implements PatchTasksByTaskIdRequest {}

DioException _httpError(int statusCode, String message) {
  final options = RequestOptions(path: '/test');
  return DioException(
    requestOptions: options,
    type: DioExceptionType.badResponse,
    response: Response<Object?>(
      requestOptions: options,
      statusCode: statusCode,
      data: {'message': message},
    ),
  );
}

DioException _networkError() {
  return DioException(
    requestOptions: RequestOptions(path: '/test'),
    type: DioExceptionType.connectionError,
  );
}

void main() {
  late AppDatabase database;
  late MockApiClient apiClient;
  late SyncEngine syncEngine;
  final now = DateTime.utc(2026, 12, 25, 10, 0);

  setUpAll(() {
    registerFallbackValue(_FakePostProjectsRequest());
    registerFallbackValue(_FakePatchProjectsByProjectIdRequest());
    registerFallbackValue(_FakePostProjectsByProjectIdTasksRequest());
    registerFallbackValue(_FakePatchTasksByTaskIdRequest());
  });

  setUp(() {
    database = AppDatabase(
      DatabaseConnection(
        NativeDatabase.memory(),
        closeStreamsSynchronously: true,
      ),
    );
    apiClient = MockApiClient();
    syncEngine = SyncEngine(
      database: database,
      apiClient: apiClient,
      conflictResolver: ConflictResolver(
        database: database,
        apiClient: apiClient,
      ),
      isOnlineReader: () async => true,
    );
  });

  tearDown(() async {
    await database.close();
  });

  test(
    'pushes queued operations in FIFO order and updates local version',
    () async {
      await database.upsertProject(
        id: 'proj_1',
        name: 'Local Name',
        isInbox: false,
        createdBy: 'human',
        version: 1,
        createdAt: now,
        updatedAt: now,
        syncState: SyncState.pending,
      );
      await database.enqueueOutbox(
        entityType: 'projects',
        entityId: 'proj_1',
        operation: 'create',
        payloadJson: jsonEncode({'name': 'Local Name'}),
        createdAt: now,
      );
      await database.enqueueOutbox(
        entityType: 'projects',
        entityId: 'proj_1',
        operation: 'update',
        expectedVersion: 1,
        payloadJson: jsonEncode({'name': 'Renamed'}),
        createdAt: now.add(const Duration(seconds: 1)),
      );

      final order = <String>[];
      when(() => apiClient.postProjects(body: any(named: 'body')))
          .thenAnswer((_) async {
            order.add('create');
            return PostProjectsResponse201(
              id: 'proj_1',
              name: 'Local Name',
              icon: null,
              isInbox: false,
              pinnedAt: null,
              archivedAt: null,
              createdBy: PostProjectsResponse201CreatedBy.human,
              createdByLabel: null,
              createdAt: now,
              updatedAt: now,
              version: 1,
            );
          });
      when(
        () => apiClient.patchProjectsByProjectId(
          projectId: 'proj_1',
          body: any(named: 'body'),
        ),
      ).thenAnswer((_) async {
        order.add('update');
        return PatchProjectsByProjectIdResponse200(
          id: 'proj_1',
          name: 'Renamed',
          icon: null,
          isInbox: false,
          pinnedAt: null,
          archivedAt: null,
          createdBy: PatchProjectsByProjectIdResponse200CreatedBy.human,
          createdByLabel: null,
          createdAt: now,
          updatedAt: now.add(const Duration(seconds: 5)),
          version: 2,
        );
      });

      await syncEngine.pushOutbox();

      expect(order, ['create', 'update']);
      expect(await database.listAllOutbox(), isEmpty);
      final saved = await database.getProjectById('proj_1');
      expect(saved?.name, 'Renamed');
      expect(saved?.version, 2);
      expect(saved?.syncState, SyncState.synced.name);
    },
  );

  test(
    'blocks later ops for same entity on 409 while syncing unrelated entity',
    () async {
      await database.upsertTask(
        id: 'task_1',
        projectId: 'proj_1',
        title: 'Local edit',
        status: 'doing',
        description: '',
        position: 1024,
        createdBy: 'human',
        version: 1,
        createdAt: now,
        updatedAt: now,
        syncState: SyncState.pending,
      );
      await database.upsertProject(
        id: 'proj_1',
        name: 'Old',
        isInbox: false,
        createdBy: 'human',
        version: 1,
        createdAt: now,
        updatedAt: now,
        syncState: SyncState.pending,
      );

      await database.enqueueOutbox(
        entityType: 'tasks',
        entityId: 'task_1',
        operation: 'update',
        expectedVersion: 1,
        payloadJson: jsonEncode({'title': 'First edit'}),
        createdAt: now,
      );
      await database.enqueueOutbox(
        entityType: 'tasks',
        entityId: 'task_1',
        operation: 'update',
        expectedVersion: 2,
        payloadJson: jsonEncode({'title': 'Second edit'}),
        createdAt: now.add(const Duration(seconds: 1)),
      );
      await database.enqueueOutbox(
        entityType: 'projects',
        entityId: 'proj_1',
        operation: 'update',
        expectedVersion: 1,
        payloadJson: jsonEncode({'name': 'Fresh'}),
        createdAt: now.add(const Duration(seconds: 2)),
      );

      when(
        () => apiClient.patchTasksByTaskId(
          taskId: 'task_1',
          body: any(named: 'body'),
        ),
      ).thenThrow(_httpError(409, 'Version mismatch'));
      when(() => apiClient.getTasksByTaskId(taskId: 'task_1')).thenAnswer(
        (_) async => GetTasksByTaskIdResponse200(
          id: 'task_1',
          projectId: 'proj_1',
          parentId: null,
          title: 'Server edit',
          status: GetTasksByTaskIdResponse200Status.doing,
          description: '',
          position: 1024,
          createdBy: GetTasksByTaskIdResponse200CreatedBy.human,
          createdByLabel: null,
          createdAt: now,
          updatedAt: now.add(const Duration(minutes: 1)),
          version: 3,
        ),
      );
      when(
        () => apiClient.patchProjectsByProjectId(
          projectId: 'proj_1',
          body: any(named: 'body'),
        ),
      ).thenAnswer(
        (_) async => PatchProjectsByProjectIdResponse200(
          id: 'proj_1',
          name: 'Fresh',
          icon: null,
          isInbox: false,
          pinnedAt: null,
          archivedAt: null,
          createdBy: PatchProjectsByProjectIdResponse200CreatedBy.human,
          createdByLabel: null,
          createdAt: now,
          updatedAt: now.add(const Duration(seconds: 3)),
          version: 2,
        ),
      );

      await syncEngine.pushOutbox();

      verify(
        () => apiClient.patchTasksByTaskId(
          taskId: 'task_1',
          body: any(named: 'body'),
        ),
      ).called(1);
      verify(
        () => apiClient.patchProjectsByProjectId(
          projectId: 'proj_1',
          body: any(named: 'body'),
        ),
      ).called(1);

      final outbox = await database.listAllOutbox();
      expect(outbox.length, 2);
      expect(outbox[0].status, OutboxStatus.conflict.name);
      expect(outbox[0].payloadJson, jsonEncode({'title': 'First edit'}));
      expect(outbox[1].status, OutboxStatus.pending.name);

      final refreshedTask = await database.getTaskById('task_1');
      expect(refreshedTask?.title, 'Server edit');
      expect(refreshedTask?.version, 3);
      expect(refreshedTask?.syncState, SyncState.conflict.name);
    },
  );

  test(
    'pullAll paginates cursors and skips overwriting pending local rows',
    () async {
      await database.upsertProject(
        id: 'proj_pending',
        name: 'Local Unsynced',
        isInbox: false,
        createdBy: 'human',
        version: 1,
        createdAt: now,
        updatedAt: now,
        syncState: SyncState.pending,
      );
      await database.enqueueOutbox(
        entityType: 'projects',
        entityId: 'proj_pending',
        operation: 'update',
        expectedVersion: 1,
        payloadJson: jsonEncode({'name': 'Local Unsynced'}),
        createdAt: now,
      );

      when(
        () => apiClient.getProjects(
          includeArchived: GetProjectsIncludeArchived.true2,
          limit: 100,
          cursor: null,
        ),
      ).thenAnswer(
        (_) async => GetProjectsResponse200(
          items: [
            GetProjectsResponse200ItemsItem(
              id: 'proj_pending',
              name: 'Stale Server Name',
              icon: null,
              isInbox: false,
              pinnedAt: null,
              archivedAt: null,
              createdBy: GetProjectsResponse200ItemsItemCreatedBy.human,
              createdByLabel: null,
              createdAt: now,
              updatedAt: now,
              version: 1,
            ),
          ],
          nextCursor: 'cursor_2',
        ),
      );
      when(
        () => apiClient.getProjects(
          includeArchived: GetProjectsIncludeArchived.true2,
          limit: 100,
          cursor: 'cursor_2',
        ),
      ).thenAnswer(
        (_) async => GetProjectsResponse200(
          items: [
            GetProjectsResponse200ItemsItem(
              id: 'proj_clean',
              name: 'From Server',
              icon: null,
              isInbox: false,
              pinnedAt: null,
              archivedAt: null,
              createdBy: GetProjectsResponse200ItemsItemCreatedBy.human,
              createdByLabel: null,
              createdAt: now,
              updatedAt: now,
              version: 1,
            ),
          ],
          nextCursor: null,
        ),
      );
      when(
        () => apiClient.getProjectsByProjectIdTasks(
          projectId: any(named: 'projectId'),
          includeSubtasks: any(named: 'includeSubtasks'),
          limit: any(named: 'limit'),
          cursor: any(named: 'cursor'),
        ),
      ).thenAnswer(
        (_) async => const GetProjectsByProjectIdTasksResponse200(
          items: [],
          nextCursor: null,
        ),
      );
      when(
        () => apiClient.getNotes(
          includeArchivedProjects: GetNotesIncludeArchivedProjects.true2,
          limit: any(named: 'limit'),
          cursor: any(named: 'cursor'),
        ),
      ).thenAnswer(
        (_) async => const GetNotesResponse200(items: [], nextCursor: null),
      );

      await syncEngine.pullAll();

      expect(
        (await database.getProjectById('proj_pending'))?.name,
        'Local Unsynced',
      );
      expect(
        (await database.getProjectById('proj_clean'))?.name,
        'From Server',
      );
    },
  );

  test(
    'halts pushOutbox cleanly on network error without dropping op',
    () async {
      await database.enqueueOutbox(
        entityType: 'projects',
        entityId: 'proj_net',
        operation: 'create',
        payloadJson: jsonEncode({'name': 'Offline Project'}),
        createdAt: now,
      );
      when(() => apiClient.postProjects(body: any(named: 'body')))
          .thenThrow(_networkError());

      await syncEngine.pushOutbox();

      final outbox = await database.listAllOutbox();
      expect(outbox.length, 1);
      expect(outbox.first.status, OutboxStatus.pending.name);
    },
  );
}
