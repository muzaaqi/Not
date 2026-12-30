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
              color: null,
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
          color: null,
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
          color: null,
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
          color: null,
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
              color: null,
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
              color: null,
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
      final status = await syncEngine.watchStatus().first;
      expect(status.lastError, isNotNull);
    },
  );

  test(
    'remaps client UUID to server UUID across local rows and queued ops',
    () async {
      await database.upsertProject(
        id: 'local_proj',
        name: 'Offline Proj',
        isInbox: false,
        createdBy: 'human',
        version: 1,
        createdAt: now,
        updatedAt: now,
        syncState: SyncState.pending,
      );
      await database.upsertTask(
        id: 'local_task',
        projectId: 'local_proj',
        title: 'Child task',
        status: 'todo',
        description: '',
        position: 1024,
        createdBy: 'human',
        version: 1,
        createdAt: now,
        updatedAt: now,
        syncState: SyncState.pending,
      );
      await database.enqueueOutbox(
        entityType: 'projects',
        entityId: 'local_proj',
        operation: 'create',
        payloadJson: jsonEncode({'name': 'Offline Proj'}),
        createdAt: now,
      );
      await database.enqueueOutbox(
        entityType: 'projects',
        entityId: 'local_proj',
        operation: 'update',
        expectedVersion: 1,
        payloadJson: jsonEncode({'name': 'Renamed Proj'}),
        createdAt: now.add(const Duration(seconds: 1)),
      );
      await database.enqueueOutbox(
        entityType: 'tasks',
        entityId: 'local_task',
        operation: 'create',
        payloadJson: jsonEncode({
          'project_id': 'local_proj',
          'title': 'Child task',
          'description': '',
          'status': 'todo',
          'position': 1024,
        }),
        createdAt: now.add(const Duration(seconds: 2)),
      );

      when(() => apiClient.postProjects(body: any(named: 'body'))).thenAnswer(
        (_) async => PostProjectsResponse201(
          id: 'srv_proj',
          name: 'Offline Proj',
          icon: null,
          color: null,
          isInbox: false,
          pinnedAt: null,
          archivedAt: null,
          createdBy: PostProjectsResponse201CreatedBy.human,
          createdByLabel: null,
          createdAt: now,
          updatedAt: now,
          version: 1,
        ),
      );
      when(
        () => apiClient.patchProjectsByProjectId(
          projectId: 'srv_proj',
          body: any(named: 'body'),
        ),
      ).thenAnswer(
        (_) async => PatchProjectsByProjectIdResponse200(
          id: 'srv_proj',
          name: 'Renamed Proj',
          icon: null,
          color: null,
          isInbox: false,
          pinnedAt: null,
          archivedAt: null,
          createdBy: PatchProjectsByProjectIdResponse200CreatedBy.human,
          createdByLabel: null,
          createdAt: now,
          updatedAt: now,
          version: 2,
        ),
      );
      when(
        () => apiClient.postProjectsByProjectIdTasks(
          projectId: 'srv_proj',
          body: any(named: 'body'),
        ),
      ).thenAnswer(
        (_) async => PostProjectsByProjectIdTasksResponse201(
          id: 'srv_task',
          projectId: 'srv_proj',
          parentId: null,
          title: 'Child task',
          status: PostProjectsByProjectIdTasksResponse201Status.todo,
          description: '',
          color: null,
          position: 1024,
          createdBy: PostProjectsByProjectIdTasksResponse201CreatedBy.human,
          createdByLabel: null,
          createdAt: now,
          updatedAt: now,
          version: 1,
        ),
      );

      await syncEngine.pushOutbox();

      expect(await database.getProjectById('local_proj'), isNull);
      expect((await database.getProjectById('srv_proj'))?.name, 'Renamed Proj');
      expect(await database.getTaskById('local_task'), isNull);
      expect((await database.getTaskById('srv_task'))?.projectId, 'srv_proj');
      expect(await database.listAllOutbox(), isEmpty);
    },
  );

  test(
    'chains returned server version to subsequent offline updates',
    () async {
      await database.upsertTask(
        id: 'task_chain',
        projectId: 'proj_1',
        title: 'Initial',
        status: 'todo',
        description: '',
        position: 1024,
        createdBy: 'human',
        version: 1,
        createdAt: now,
        updatedAt: now,
        syncState: SyncState.pending,
      );
      await database.enqueueOutbox(
        entityType: 'tasks',
        entityId: 'task_chain',
        operation: 'update',
        expectedVersion: 1,
        payloadJson: jsonEncode({'status': 'doing'}),
        createdAt: now,
      );
      await database.enqueueOutbox(
        entityType: 'tasks',
        entityId: 'task_chain',
        operation: 'update',
        expectedVersion: 1,
        payloadJson: jsonEncode({'status': 'done'}),
        createdAt: now.add(const Duration(seconds: 1)),
      );

      final seenVersions = <int>[];
      when(
        () => apiClient.patchTasksByTaskId(
          taskId: 'task_chain',
          body: any(named: 'body'),
        ),
      ).thenAnswer((invocation) async {
        final body =
            invocation.namedArguments[#body] as PatchTasksByTaskIdRequest;
        seenVersions.add(body.expectedVersion);
        final nextVersion = body.expectedVersion + 1;
        return PatchTasksByTaskIdResponse200(
          id: 'task_chain',
          projectId: 'proj_1',
          parentId: null,
          title: 'Initial',
          status: nextVersion == 2
              ? PatchTasksByTaskIdResponse200Status.doing
              : PatchTasksByTaskIdResponse200Status.done,
          description: '',
          color: null,
          position: 1024,
          createdBy: PatchTasksByTaskIdResponse200CreatedBy.human,
          createdByLabel: null,
          createdAt: now,
          updatedAt: now,
          version: nextVersion,
        );
      });

      await syncEngine.pushOutbox();

      expect(seenVersions, [1, 2]);
      expect(await database.listAllOutbox(), isEmpty);
      expect((await database.getTaskById('task_chain'))?.version, 3);
    },
  );

  test('blocks dependent child ops when parent create fails', () async {
    await database.enqueueOutbox(
      entityType: 'projects',
      entityId: 'local_p',
      operation: 'create',
      payloadJson: jsonEncode({'name': 'Broken'}),
      createdAt: now,
    );
    await database.enqueueOutbox(
      entityType: 'tasks',
      entityId: 'local_t',
      operation: 'create',
      payloadJson: jsonEncode({
        'project_id': 'local_p',
        'title': 'Blocked child',
      }),
      createdAt: now.add(const Duration(seconds: 1)),
    );

    when(() => apiClient.postProjects(body: any(named: 'body')))
        .thenThrow(_httpError(422, 'Invalid project'));

    await syncEngine.pushOutbox();

    verifyNever(
      () => apiClient.postProjectsByProjectIdTasks(
        projectId: any(named: 'projectId'),
        body: any(named: 'body'),
      ),
    );
  });

  test('pullAll soft-deletes synced local rows removed on server', () async {
    await database.upsertProject(
      id: 'proj_gone',
      name: 'Removed on Web',
      isInbox: false,
      createdBy: 'human',
      version: 1,
      createdAt: now,
      updatedAt: now,
      syncState: SyncState.synced,
    );
    await database.upsertTask(
      id: 'task_gone',
      projectId: 'proj_gone',
      title: 'Orphaned task',
      status: 'todo',
      description: '',
      position: 1024,
      createdBy: 'human',
      version: 1,
      createdAt: now,
      updatedAt: now,
      syncState: SyncState.synced,
    );
    when(
      () => apiClient.getProjects(
        includeArchived: GetProjectsIncludeArchived.true2,
        limit: 100,
        cursor: null,
      ),
    ).thenAnswer(
      (_) async => const GetProjectsResponse200(items: [], nextCursor: null),
    );
    when(
      () => apiClient.getNotes(
        includeArchivedProjects: GetNotesIncludeArchivedProjects.true2,
        limit: 100,
        cursor: null,
      ),
    ).thenAnswer(
      (_) async => const GetNotesResponse200(items: [], nextCursor: null),
    );

    await syncEngine.pullAll();

    expect(await database.getProjectById('proj_gone'), isNull);
    expect(await database.getTaskById('task_gone'), isNull);
  });

  test('resetForSignOut drops stale in-flight pullAll writes', () async {
    when(
      () => apiClient.getProjects(
        includeArchived: GetProjectsIncludeArchived.true2,
        limit: 100,
        cursor: null,
      ),
    ).thenAnswer((_) async {
      syncEngine.resetForSignOut();
      return GetProjectsResponse200(
        items: [
          GetProjectsResponse200ItemsItem(
            id: 'proj_user_a',
            name: 'User A Private',
            icon: null,
            color: null,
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
      );
    });

    await syncEngine.pullAll();

    expect(await database.getProjectById('proj_user_a'), isNull);
  });

  test('pushOutbox distinguishes explicit null color clear from omitted color on PATCH', () async {
    final capturedBodies = <PatchProjectsByProjectIdRequest>[];
    when(
      () => apiClient.patchProjectsByProjectId(
        projectId: 'proj_color',
        body: any(named: 'body'),
      ),
    ).thenAnswer((invocation) async {
      final body =
          invocation.namedArguments[#body] as PatchProjectsByProjectIdRequest;
      capturedBodies.add(body);
      return PatchProjectsByProjectIdResponse200(
        id: 'proj_color',
        name: 'Color Proj',
        icon: null,
        color: body.color?.value == null
            ? null
            : PatchProjectsByProjectIdResponse200Color.fromJson(
                body.color!.value!.toJson(),
              ),
        isInbox: false,
        pinnedAt: null,
        archivedAt: null,
        createdBy: PatchProjectsByProjectIdResponse200CreatedBy.human,
        createdByLabel: null,
        createdAt: now,
        updatedAt: now,
        version: body.expectedVersion + 1,
      );
    });

    await database.enqueueOutbox(
      entityType: 'projects',
      entityId: 'proj_color',
      operation: 'update',
      expectedVersion: 1,
      payloadJson: jsonEncode({'color': 'sky'}),
      createdAt: now,
    );
    await database.enqueueOutbox(
      entityType: 'projects',
      entityId: 'proj_color',
      operation: 'update',
      expectedVersion: 2,
      payloadJson: jsonEncode({'name': 'Renamed'}),
      createdAt: now.add(const Duration(seconds: 1)),
    );
    await database.enqueueOutbox(
      entityType: 'projects',
      entityId: 'proj_color',
      operation: 'update',
      expectedVersion: 3,
      payloadJson: jsonEncode({'color': null}),
      createdAt: now.add(const Duration(seconds: 2)),
    );

    await syncEngine.pushOutbox();

    expect(capturedBodies, hasLength(3));
    expect(capturedBodies[0].toJson(), {'expected_version': 1, 'color': 'sky'});
    expect(capturedBodies[1].toJson().containsKey('color'), isFalse);
    expect(capturedBodies[2].toJson(), {'expected_version': 3, 'color': null});
  });
}
