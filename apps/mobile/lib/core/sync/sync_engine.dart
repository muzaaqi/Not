import 'dart:async';
import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:not_api_client/not_api_client.dart';

import '../api/api_error.dart';
import '../database/app_database.dart';
import '../database/tables.dart';
import 'conflict_resolver.dart';
import 'sync_status.dart';

class SyncEngine {
  SyncEngine({
    required this.database,
    required this.apiClient,
    required this.conflictResolver,
    required this.isOnlineReader,
  });

  static const int _pageLimit = 100;

  final AppDatabase database;
  final ApiClient apiClient;
  final ConflictResolver conflictResolver;
  final Future<bool> Function() isOnlineReader;

  final StreamController<SyncStatus> _statusController =
      StreamController<SyncStatus>.broadcast();
  SyncStatus _currentStatus = const SyncStatus();
  Future<void>? _activeSync;

  Stream<SyncStatus> watchStatus() async* {
    yield await _computeStatus();
    yield* _statusController.stream;
  }

  Future<void> syncNow() {
    final existing = _activeSync;
    if (existing != null) {
      return existing;
    }
    final run = _performSync();
    _activeSync = run;
    return run.whenComplete(() {
      _activeSync = null;
    });
  }

  Future<void> retryFailed() async {
    await database.resetFailedOutboxToPending();
    await syncNow();
  }

  Future<void> _performSync() async {
    final online = await isOnlineReader();
    await _emitStatus(isSyncing: online, isOnline: online, lastError: null);
    if (!online) {
      return;
    }
    try {
      await pushOutbox();
      await pullAll();
      await _emitStatus(
        isSyncing: false,
        isOnline: true,
        lastSyncedAt: DateTime.now().toUtc(),
      );
    } on DioException catch (error) {
      final mapped = ApiError.fromDioException(error);
      await _emitStatus(
        isSyncing: false,
        isOnline: mapped is! NetworkError,
        lastError: mapped.message,
      );
    }
  }

  Future<void> pushOutbox() async {
    final online = await isOnlineReader();
    if (!online) {
      await _emitStatus(isOnline: false);
      return;
    }

    final operations = await database.listPendingOutbox();
    final blockedEntities = <String>{};

    for (final operation in operations) {
      final entityKey = '${operation.entityType}:${operation.entityId}';
      if (blockedEntities.contains(entityKey)) {
        continue;
      }

      try {
        await _dispatchOperation(operation);
        await database.deleteOutboxOperation(operation.id);
      } on DioException catch (error) {
        final mapped = ApiError.fromDioException(error);
        if (mapped is NetworkError) {
          await _emitStatus(isOnline: false, lastError: mapped.message);
          break;
        }
        if (mapped is UnauthorizedError) {
          await _emitStatus(lastError: mapped.message);
          break;
        }
        if (mapped is ConflictError) {
          await conflictResolver.resolveConflict(operation, mapped.message);
          blockedEntities.add(entityKey);
          continue;
        }
        await database.markOutboxStatus(
          id: operation.id,
          status: OutboxStatus.failed,
          retryCount: operation.retryCount + 1,
          lastError: mapped.message,
        );
        blockedEntities.add(entityKey);
      } on FormatException catch (error) {
        await database.markOutboxStatus(
          id: operation.id,
          status: OutboxStatus.failed,
          retryCount: operation.retryCount + 1,
          lastError: error.message,
        );
        blockedEntities.add(entityKey);
      }
    }

    await _emitStatus();
  }

  Future<void> pullAll() async {
    final online = await isOnlineReader();
    if (!online) {
      await _emitStatus(isOnline: false);
      return;
    }

    final projectIds = <String>[];
    String? projectCursor;
    do {
      final page = await apiClient.getProjects(
        includeArchived: GetProjectsIncludeArchived.true2,
        limit: _pageLimit,
        cursor: projectCursor,
      );
      for (final item in page.items) {
        projectIds.add(item.id);
        final locked = await database.hasPendingOutboxForEntity(
          'projects',
          item.id,
        );
        if (!locked) {
          await database.upsertProject(
            id: item.id,
            name: item.name,
            icon: item.icon,
            isInbox: item.isInbox,
            pinnedAt: item.pinnedAt,
            archivedAt: item.archivedAt,
            createdBy: item.createdBy.toJson(),
            createdByLabel: item.createdByLabel,
            version: item.version,
            createdAt: item.createdAt,
            updatedAt: item.updatedAt,
            syncState: SyncState.synced,
          );
        }
      }
      projectCursor = page.nextCursor;
    } while (projectCursor != null);

    for (final projectId in projectIds) {
      String? taskCursor;
      do {
        final page = await apiClient.getProjectsByProjectIdTasks(
          projectId: projectId,
          includeSubtasks: GetProjectsByProjectIdTasksIncludeSubtasks.true2,
          limit: _pageLimit,
          cursor: taskCursor,
        );
        for (final item in page.items) {
          final locked = await database.hasPendingOutboxForEntity(
            'tasks',
            item.id,
          );
          if (!locked) {
            await database.upsertTask(
              id: item.id,
              projectId: item.projectId,
              parentId: item.parentId,
              title: item.title,
              status: item.status.toJson(),
              description: item.description,
              position: item.position,
              createdBy: item.createdBy.toJson(),
              createdByLabel: item.createdByLabel,
              version: item.version,
              createdAt: item.createdAt,
              updatedAt: item.updatedAt,
              syncState: SyncState.synced,
            );
          }
        }
        taskCursor = page.nextCursor;
      } while (taskCursor != null);
    }

    String? noteCursor;
    do {
      final page = await apiClient.getNotes(
        includeArchivedProjects: GetNotesIncludeArchivedProjects.true2,
        limit: _pageLimit,
        cursor: noteCursor,
      );
      for (final item in page.items) {
        final locked = await database.hasPendingOutboxForEntity(
          'notes',
          item.id,
        );
        if (!locked) {
          final existing = await database.getNoteById(item.id);
          final cachedBody =
              existing != null && existing.version == item.version
              ? existing.bodyMarkdown
              : null;
          await database.upsertNote(
            id: item.id,
            projectId: item.projectId,
            title: item.title,
            bodyPreview: item.bodyPreview,
            bodyMarkdown: cachedBody,
            pinnedAt: item.pinnedAt,
            createdBy: item.createdBy.toJson(),
            createdByLabel: item.createdByLabel,
            version: item.version,
            createdAt: item.createdAt,
            updatedAt: item.updatedAt,
            syncState: SyncState.synced,
          );
        }
      }
      noteCursor = page.nextCursor;
    } while (noteCursor != null);
  }

  Future<void> _dispatchOperation(OutboxOperation op) async {
    final decoded = jsonDecode(op.payloadJson);
    final payload = decoded is Map<String, Object?>
        ? decoded
        : <String, Object?>{};

    switch ((op.entityType, op.operation)) {
      case ('projects', 'create'):
        final hasIcon = payload.containsKey('icon');
        final remote = await apiClient.postProjects(
          body: PostProjectsRequest(
            name: payload['name'] as String,
            icon: hasIcon ? (value: payload['icon'] as String?) : null,
          ),
        );
        await database.upsertProject(
          id: remote.id,
          name: remote.name,
          icon: remote.icon,
          isInbox: remote.isInbox,
          pinnedAt: remote.pinnedAt,
          archivedAt: remote.archivedAt,
          createdBy: remote.createdBy.toJson(),
          createdByLabel: remote.createdByLabel,
          version: remote.version,
          createdAt: remote.createdAt,
          updatedAt: remote.updatedAt,
          syncState: SyncState.synced,
        );
      case ('projects', 'update'):
        final version =
            op.expectedVersion ?? (payload['expected_version'] as int);
        final hasIcon = payload.containsKey('icon');
        final remote = await apiClient.patchProjectsByProjectId(
          projectId: op.entityId,
          body: PatchProjectsByProjectIdRequest(
            expectedVersion: version,
            name: payload['name'] as String?,
            icon: hasIcon ? (value: payload['icon'] as String?) : null,
            pinned: payload['pinned'] as bool?,
            archived: payload['archived'] as bool?,
          ),
        );
        await database.upsertProject(
          id: remote.id,
          name: remote.name,
          icon: remote.icon,
          isInbox: remote.isInbox,
          pinnedAt: remote.pinnedAt,
          archivedAt: remote.archivedAt,
          createdBy: remote.createdBy.toJson(),
          createdByLabel: remote.createdByLabel,
          version: remote.version,
          createdAt: remote.createdAt,
          updatedAt: remote.updatedAt,
          syncState: SyncState.synced,
        );
      case ('projects', 'delete'):
        final version =
            op.expectedVersion ?? (payload['expected_version'] as int);
        await apiClient.deleteProjectsByProjectId(
          projectId: op.entityId,
          expectedVersion: version,
        );
      case ('tasks', 'create'):
        final statusText = payload['status'] as String?;
        final remote = await apiClient.postProjectsByProjectIdTasks(
          projectId: payload['project_id'] as String,
          body: PostProjectsByProjectIdTasksRequest(
            title: payload['title'] as String,
            description: payload['description'] as String?,
            status: statusText != null
                ? PostProjectsByProjectIdTasksRequestStatus.fromJson(statusText)
                : null,
            parentId: payload.containsKey('parent_id')
                ? (value: payload['parent_id'] as String?)
                : null,
            position: payload['position'] as int?,
          ),
        );
        await database.upsertTask(
          id: remote.id,
          projectId: remote.projectId,
          parentId: remote.parentId,
          title: remote.title,
          status: remote.status.toJson(),
          description: remote.description,
          position: remote.position,
          createdBy: remote.createdBy.toJson(),
          createdByLabel: remote.createdByLabel,
          version: remote.version,
          createdAt: remote.createdAt,
          updatedAt: remote.updatedAt,
          syncState: SyncState.synced,
        );
      case ('tasks', 'update'):
        final version =
            op.expectedVersion ?? (payload['expected_version'] as int);
        final statusText = payload['status'] as String?;
        final remote = await apiClient.patchTasksByTaskId(
          taskId: op.entityId,
          body: PatchTasksByTaskIdRequest(
            expectedVersion: version,
            title: payload['title'] as String?,
            description: payload['description'] as String?,
            status: statusText != null
                ? PatchTasksByTaskIdRequestStatus.fromJson(statusText)
                : null,
            position: payload['position'] as int?,
          ),
        );
        await database.upsertTask(
          id: remote.id,
          projectId: remote.projectId,
          parentId: remote.parentId,
          title: remote.title,
          status: remote.status.toJson(),
          description: remote.description,
          position: remote.position,
          createdBy: remote.createdBy.toJson(),
          createdByLabel: remote.createdByLabel,
          version: remote.version,
          createdAt: remote.createdAt,
          updatedAt: remote.updatedAt,
          syncState: SyncState.synced,
        );
      case ('tasks', 'move'):
        final version =
            op.expectedVersion ?? (payload['expected_version'] as int);
        final statusText = payload['status'] as String?;
        final remote = await apiClient.postTasksByTaskIdMove(
          taskId: op.entityId,
          body: PostTasksByTaskIdMoveRequest(
            expectedVersion: version,
            targetProjectId: payload['target_project_id'] as String,
            status: statusText != null
                ? PostTasksByTaskIdMoveRequestStatus.fromJson(statusText)
                : null,
            position: payload['position'] as int?,
          ),
        );
        await database.upsertTask(
          id: remote.id,
          projectId: remote.projectId,
          parentId: remote.parentId,
          title: remote.title,
          status: remote.status.toJson(),
          description: remote.description,
          position: remote.position,
          createdBy: remote.createdBy.toJson(),
          createdByLabel: remote.createdByLabel,
          version: remote.version,
          createdAt: remote.createdAt,
          updatedAt: remote.updatedAt,
          syncState: SyncState.synced,
        );
      case ('tasks', 'duplicate'):
        final remote = await apiClient.postTasksByTaskIdDuplicate(
          taskId: op.entityId,
        );
        await database.upsertTask(
          id: remote.id,
          projectId: remote.projectId,
          parentId: remote.parentId,
          title: remote.title,
          status: remote.status.toJson(),
          description: remote.description,
          position: remote.position,
          createdBy: remote.createdBy.toJson(),
          createdByLabel: remote.createdByLabel,
          version: remote.version,
          createdAt: remote.createdAt,
          updatedAt: remote.updatedAt,
          syncState: SyncState.synced,
        );
      case ('tasks', 'reorder'):
        final items = (payload['items'] as List<Object?>)
            .map(
              (item) =>
                  PostProjectsByProjectIdTasksReorderRequestItemsItem.fromJson(
                    item as Map<String, Object?>,
                  ),
            )
            .toList();
        final reordered = await apiClient.postProjectsByProjectIdTasksReorder(
          projectId: payload['project_id'] as String,
          body: PostProjectsByProjectIdTasksReorderRequest(
            status: PostProjectsByProjectIdTasksReorderRequestStatus.fromJson(
              payload['status'],
            ),
            parentId: payload.containsKey('parent_id')
                ? (value: payload['parent_id'] as String?)
                : null,
            items: items,
          ),
        );
        for (final item in reordered) {
          await database.upsertTask(
            id: item.id,
            projectId: item.projectId,
            parentId: item.parentId,
            title: item.title,
            status: item.status.toJson(),
            description: item.description,
            position: item.position,
            createdBy: item.createdBy.toJson(),
            createdByLabel: item.createdByLabel,
            version: item.version,
            createdAt: item.createdAt,
            updatedAt: item.updatedAt,
            syncState: SyncState.synced,
          );
        }
      case ('tasks', 'delete'):
        final version =
            op.expectedVersion ?? (payload['expected_version'] as int);
        await apiClient.deleteTasksByTaskId(
          taskId: op.entityId,
          expectedVersion: version,
        );
      case ('tasks', 'create_note'):
        final response = await apiClient.postTasksByTaskIdNotes(
          taskId: payload['task_id'] as String,
          body: PostTasksByTaskIdNotesRequest(
            title: payload['title'] as String,
            bodyMarkdown: payload['body_markdown'] as String?,
            pinned: payload['pinned'] as bool?,
          ),
        );
        final note = response.note;
        final link = response.link;
        final preview = note.bodyMarkdown.length > 240
            ? note.bodyMarkdown.substring(0, 240)
            : note.bodyMarkdown;
        await database.upsertNote(
          id: note.id,
          projectId: note.projectId,
          title: note.title,
          bodyPreview: preview,
          bodyMarkdown: note.bodyMarkdown,
          pinnedAt: note.pinnedAt,
          createdBy: note.createdBy.toJson(),
          createdByLabel: note.createdByLabel,
          version: note.version,
          createdAt: note.createdAt,
          updatedAt: note.updatedAt,
          syncState: SyncState.synced,
        );
        await database.upsertLink(
          id: link.id,
          projectId: link.projectId,
          taskId: link.taskId,
          noteId: link.noteId,
          createdBy: link.createdBy.toJson(),
          createdByLabel: link.createdByLabel,
          version: link.version,
          createdAt: link.createdAt,
          updatedAt: link.updatedAt,
          syncState: SyncState.synced,
        );
      case ('notes', 'create'):
        final remote = await apiClient.postProjectsByProjectIdNotes(
          projectId: payload['project_id'] as String,
          body: PostProjectsByProjectIdNotesRequest(
            title: payload['title'] as String,
            bodyMarkdown: payload['body_markdown'] as String?,
            pinned: payload['pinned'] as bool?,
          ),
        );
        final preview = remote.bodyMarkdown.length > 240
            ? remote.bodyMarkdown.substring(0, 240)
            : remote.bodyMarkdown;
        await database.upsertNote(
          id: remote.id,
          projectId: remote.projectId,
          title: remote.title,
          bodyPreview: preview,
          bodyMarkdown: remote.bodyMarkdown,
          pinnedAt: remote.pinnedAt,
          createdBy: remote.createdBy.toJson(),
          createdByLabel: remote.createdByLabel,
          version: remote.version,
          createdAt: remote.createdAt,
          updatedAt: remote.updatedAt,
          syncState: SyncState.synced,
        );
      case ('notes', 'update'):
        final version =
            op.expectedVersion ?? (payload['expected_version'] as int);
        final remote = await apiClient.patchNotesByNoteId(
          noteId: op.entityId,
          body: PatchNotesByNoteIdRequest(
            expectedVersion: version,
            title: payload['title'] as String?,
            bodyMarkdown: payload['body_markdown'] as String?,
            pinned: payload['pinned'] as bool?,
          ),
        );
        final preview = remote.bodyMarkdown.length > 240
            ? remote.bodyMarkdown.substring(0, 240)
            : remote.bodyMarkdown;
        await database.upsertNote(
          id: remote.id,
          projectId: remote.projectId,
          title: remote.title,
          bodyPreview: preview,
          bodyMarkdown: remote.bodyMarkdown,
          pinnedAt: remote.pinnedAt,
          createdBy: remote.createdBy.toJson(),
          createdByLabel: remote.createdByLabel,
          version: remote.version,
          createdAt: remote.createdAt,
          updatedAt: remote.updatedAt,
          syncState: SyncState.synced,
        );
      case ('notes', 'move'):
        final version =
            op.expectedVersion ?? (payload['expected_version'] as int);
        final remote = await apiClient.postNotesByNoteIdMove(
          noteId: op.entityId,
          body: PostNotesByNoteIdMoveRequest(
            expectedVersion: version,
            targetProjectId: payload['target_project_id'] as String,
          ),
        );
        final preview = remote.bodyMarkdown.length > 240
            ? remote.bodyMarkdown.substring(0, 240)
            : remote.bodyMarkdown;
        await database.upsertNote(
          id: remote.id,
          projectId: remote.projectId,
          title: remote.title,
          bodyPreview: preview,
          bodyMarkdown: remote.bodyMarkdown,
          pinnedAt: remote.pinnedAt,
          createdBy: remote.createdBy.toJson(),
          createdByLabel: remote.createdByLabel,
          version: remote.version,
          createdAt: remote.createdAt,
          updatedAt: remote.updatedAt,
          syncState: SyncState.synced,
        );
      case ('notes', 'delete'):
        final version =
            op.expectedVersion ?? (payload['expected_version'] as int);
        await apiClient.deleteNotesByNoteId(
          noteId: op.entityId,
          expectedVersion: version,
        );
      case ('links', 'create'):
        final remote = await apiClient.postLinks(
          body: PostLinksRequest(
            taskId: payload['task_id'] as String,
            noteId: payload['note_id'] as String,
          ),
        );
        await database.upsertLink(
          id: remote.id,
          projectId: remote.projectId,
          taskId: remote.taskId,
          noteId: remote.noteId,
          createdBy: remote.createdBy.toJson(),
          createdByLabel: remote.createdByLabel,
          version: remote.version,
          createdAt: remote.createdAt,
          updatedAt: remote.updatedAt,
          syncState: SyncState.synced,
        );
      case ('links', 'delete'):
        final version =
            op.expectedVersion ?? (payload['expected_version'] as int);
        await apiClient.deleteLinksByLinkId(
          linkId: op.entityId,
          expectedVersion: version,
        );
      default:
        throw FormatException(
          'Unsupported outbox operation: ${op.entityType}/${op.operation}',
        );
    }
  }

  Future<SyncStatus> _computeStatus({
    bool? isSyncing,
    bool? isOnline,
    DateTime? lastSyncedAt,
    String? lastError,
  }) async {
    final rows = await database.listAllOutbox();
    final pendingCount = rows
        .where((row) => row.status == OutboxStatus.pending.name)
        .length;
    final conflictCount = rows
        .where((row) => row.status == OutboxStatus.conflict.name)
        .length;
    final failedCount = rows
        .where((row) => row.status == OutboxStatus.failed.name)
        .length;
    _currentStatus = _currentStatus.copyWith(
      isSyncing: isSyncing ?? _currentStatus.isSyncing,
      isOnline: isOnline ?? _currentStatus.isOnline,
      pendingCount: pendingCount,
      conflictCount: conflictCount,
      failedCount: failedCount,
      lastSyncedAt: lastSyncedAt ?? _currentStatus.lastSyncedAt,
      lastError: lastError,
    );
    return _currentStatus;
  }

  Future<void> _emitStatus({
    bool? isSyncing,
    bool? isOnline,
    DateTime? lastSyncedAt,
    String? lastError,
  }) async {
    final status = await _computeStatus(
      isSyncing: isSyncing,
      isOnline: isOnline,
      lastSyncedAt: lastSyncedAt,
      lastError: lastError,
    );
    if (!_statusController.isClosed) {
      _statusController.add(status);
    }
  }

  void dispose() {
    _statusController.close();
  }
}
