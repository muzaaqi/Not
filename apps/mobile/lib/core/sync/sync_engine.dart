import 'dart:async';
import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:not_api_client/not_api_client.dart';

import '../api/api_error.dart';
import '../database/app_database.dart';
import '../database/tables.dart';
import '../strings/app_strings.dart';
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
  final StreamController<({String entityType, String oldId, String newId})>
  _entityRemapsController =
      StreamController<
        ({String entityType, String oldId, String newId})
      >.broadcast();
  SyncStatus _currentStatus = const SyncStatus();
  Future<void>? _activeSync;
  int _sessionGeneration = 0;

  SyncStatus get currentStatus => _currentStatus;

  Stream<({String entityType, String oldId, String newId})> get entityRemaps =>
      _entityRemapsController.stream;

  void resetForSignOut() {
    _sessionGeneration += 1;
    _activeSync = null;
    _currentStatus = const SyncStatus();
    if (!_statusController.isClosed) {
      _statusController.add(_currentStatus);
    }
  }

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
    final generation = _sessionGeneration;
    final online = await isOnlineReader();
    if (generation != _sessionGeneration) {
      return;
    }
    await _emitStatus(isSyncing: online, isOnline: online, clearError: true);
    if (!online) {
      return;
    }
    try {
      final halted = await _pushOutboxInternal(generation);
      if (halted || generation != _sessionGeneration) {
        return;
      }
      await _pullAllInternal(generation);
      if (generation != _sessionGeneration) {
        return;
      }
      await _emitStatus(
        isOnline: true,
        lastSyncedAt: DateTime.now().toUtc(),
        clearError: true,
      );
    } on DioException catch (error) {
      if (generation != _sessionGeneration) {
        return;
      }
      final mapped = ApiError.fromDioException(error);
      await _emitStatus(
        isOnline: mapped is! NetworkError,
        lastError: mapped.message,
      );
    } on Object {
      if (generation != _sessionGeneration) {
        return;
      }
      await _emitStatus(lastError: AppStrings.errorUnknown);
    } finally {
      if (generation == _sessionGeneration) {
        await _emitStatus(isSyncing: false);
      }
    }
  }

  Future<void> pushOutbox() async {
    await _pushOutboxInternal(_sessionGeneration);
  }

  Future<bool> _pushOutboxInternal(int generation) async {
    final online = await isOnlineReader();
    if (generation != _sessionGeneration) {
      return true;
    }
    if (!online) {
      await _emitStatus(isOnline: false);
      return true;
    }

    final initialIds = (await database.listPendingOutbox())
        .map((row) => row.id)
        .toList();
    final blockedEntities = <String>{};
    final blockedIds = <String>{};
    var halted = false;

    for (final opId in initialIds) {
      if (generation != _sessionGeneration) {
        return true;
      }
      final pending = await database.listPendingOutbox();
      final matches = pending.where((row) => row.id == opId);
      if (matches.isEmpty) {
        continue;
      }
      final operation = matches.first;
      final entityKey = '${operation.entityType}:${operation.entityId}';
      final payload = _decodePayload(operation.payloadJson);
      final referencedIds = _extractReferencedIds(payload);

      if (blockedEntities.contains(entityKey) ||
          blockedIds.contains(operation.entityId) ||
          referencedIds.any(blockedIds.contains)) {
        blockedEntities.add(entityKey);
        blockedIds.add(operation.entityId);
        continue;
      }

      try {
        await _dispatchOperation(operation, payload, generation);
        if (generation != _sessionGeneration) {
          return true;
        }
        await database.deleteOutboxOperation(operation.id);
      } on DioException catch (error) {
        if (generation != _sessionGeneration) {
          return true;
        }
        final mapped = ApiError.fromDioException(error);
        if (mapped is NetworkError) {
          await _emitStatus(isOnline: false, lastError: mapped.message);
          halted = true;
          break;
        }
        if (mapped is UnauthorizedError) {
          await _emitStatus(lastError: mapped.message);
          halted = true;
          break;
        }
        if (mapped is ConflictError) {
          await conflictResolver.resolveConflict(operation, mapped.message);
          blockedEntities.add(entityKey);
          blockedIds.add(operation.entityId);
          continue;
        }
        await database.markOutboxStatus(
          id: operation.id,
          status: OutboxStatus.failed,
          retryCount: operation.retryCount + 1,
          lastError: mapped.message,
        );
        blockedEntities.add(entityKey);
        blockedIds.add(operation.entityId);
      } on FormatException catch (error) {
        if (generation != _sessionGeneration) {
          return true;
        }
        await database.markOutboxStatus(
          id: operation.id,
          status: OutboxStatus.failed,
          retryCount: operation.retryCount + 1,
          lastError: error.message,
        );
        blockedEntities.add(entityKey);
        blockedIds.add(operation.entityId);
      }
    }

    if (generation == _sessionGeneration) {
      await _emitStatus();
    }
    return halted;
  }

  Future<void> pullAll() async {
    await _pullAllInternal(_sessionGeneration);
  }

  Future<void> _pullAllInternal(int generation) async {
    final online = await isOnlineReader();
    if (generation != _sessionGeneration) {
      return;
    }
    if (!online) {
      await _emitStatus(isOnline: false);
      return;
    }

    final activeProjectIds = <String>{};
    final activeTaskIdsByProject = <String, Set<String>>{};
    final activeNoteIds = <String>{};

    String? projectCursor;
    do {
      final page = await apiClient.getProjects(
        includeArchived: GetProjectsIncludeArchived.true2,
        limit: _pageLimit,
        cursor: projectCursor,
      );
      if (generation != _sessionGeneration) {
        return;
      }
      for (final item in page.items) {
        activeProjectIds.add(item.id);
        final locked = await database.hasPendingOutboxForEntity(
          'projects',
          item.id,
        );
        if (!locked && generation == _sessionGeneration) {
          await database.upsertProject(
            id: item.id,
            name: item.name,
            icon: item.icon,
            color: item.color?.toJson(),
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

    for (final projectId in activeProjectIds) {
      final projectTaskIds = <String>{};
      String? taskCursor;
      do {
        final page = await apiClient.getProjectsByProjectIdTasks(
          projectId: projectId,
          includeSubtasks: GetProjectsByProjectIdTasksIncludeSubtasks.true2,
          limit: _pageLimit,
          cursor: taskCursor,
        );
        if (generation != _sessionGeneration) {
          return;
        }
        for (final item in page.items) {
          projectTaskIds.add(item.id);
          final locked =
              await database.hasPendingOutboxForEntity('tasks', item.id) ||
              await database.hasPendingTaskReorderContaining(item.id);
          if (!locked && generation == _sessionGeneration) {
            await database.upsertTask(
              id: item.id,
              projectId: item.projectId,
              parentId: item.parentId,
              title: item.title,
              status: item.status.toJson(),
              description: item.description,
              color: item.color?.toJson(),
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
      activeTaskIdsByProject[projectId] = projectTaskIds;
    }

    String? noteCursor;
    do {
      final page = await apiClient.getNotes(
        includeArchivedProjects: GetNotesIncludeArchivedProjects.true2,
        limit: _pageLimit,
        cursor: noteCursor,
      );
      if (generation != _sessionGeneration) {
        return;
      }
      for (final item in page.items) {
        activeNoteIds.add(item.id);
        final locked = await database.hasPendingOutboxForEntity(
          'notes',
          item.id,
        );
        if (!locked && generation == _sessionGeneration) {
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
            color: item.color?.toJson(),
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

    if (generation != _sessionGeneration) {
      return;
    }
    await database.reconcileRemoteDeletions(
      activeProjectIds: activeProjectIds,
      activeTaskIdsByProject: activeTaskIdsByProject,
      activeNoteIds: activeNoteIds,
      deletedAt: DateTime.now().toUtc(),
    );
  }

  Future<void> _dispatchOperation(
    OutboxOperation op,
    Map<String, Object?> payload,
    int generation,
  ) async {
    switch ((op.entityType, op.operation)) {
      case ('projects', 'create'):
        final hasIcon = payload.containsKey('icon');
        final hasColor = payload.containsKey('color');
        final colorValue = payload['color'] as String?;
        final remote = await apiClient.postProjects(
          body: PostProjectsRequest(
            name: payload['name'] as String,
            icon: hasIcon ? (value: payload['icon'] as String?) : null,
            color: hasColor
                ? (
                    value: colorValue == null
                        ? null
                        : PostProjectsRequestColor.fromJson(colorValue),
                  )
                : null,
          ),
        );
        if (generation != _sessionGeneration) {
          return;
        }
        await database.remapEntityId(
          entityType: 'projects',
          oldId: op.entityId,
          newId: remote.id,
          afterOutboxId: op.id,
        );
        await database.updateQueuedExpectedVersion(
          entityType: 'projects',
          entityId: remote.id,
          newVersion: remote.version,
          afterOutboxId: op.id,
        );
        final hasMore = await database.hasPendingOutboxAfter(
          entityType: 'projects',
          entityId: remote.id,
          afterOutboxId: op.id,
        );
        await database.upsertProject(
          id: remote.id,
          name: remote.name,
          icon: remote.icon,
          color: remote.color?.toJson(),
          isInbox: remote.isInbox,
          pinnedAt: remote.pinnedAt,
          archivedAt: remote.archivedAt,
          createdBy: remote.createdBy.toJson(),
          createdByLabel: remote.createdByLabel,
          version: remote.version,
          createdAt: remote.createdAt,
          updatedAt: remote.updatedAt,
          syncState: hasMore ? SyncState.pending : SyncState.synced,
        );
      case ('projects', 'update'):
        final version =
            op.expectedVersion ?? (payload['expected_version'] as int);
        final hasIcon = payload.containsKey('icon');
        final hasColor = payload.containsKey('color');
        final colorValue = payload['color'] as String?;
        final remote = await apiClient.patchProjectsByProjectId(
          projectId: op.entityId,
          body: PatchProjectsByProjectIdRequest(
            expectedVersion: version,
            name: payload['name'] as String?,
            icon: hasIcon ? (value: payload['icon'] as String?) : null,
            color: hasColor
                ? (
                    value: colorValue == null
                        ? null
                        : PatchProjectsByProjectIdRequestColor.fromJson(
                            colorValue,
                          ),
                  )
                : null,
            pinned: payload['pinned'] as bool?,
            archived: payload['archived'] as bool?,
          ),
        );
        await database.updateQueuedExpectedVersion(
          entityType: 'projects',
          entityId: remote.id,
          newVersion: remote.version,
          afterOutboxId: op.id,
        );
        final hasMore = await database.hasPendingOutboxAfter(
          entityType: 'projects',
          entityId: remote.id,
          afterOutboxId: op.id,
        );
        await database.upsertProject(
          id: remote.id,
          name: remote.name,
          icon: remote.icon,
          color: remote.color?.toJson(),
          isInbox: remote.isInbox,
          pinnedAt: remote.pinnedAt,
          archivedAt: remote.archivedAt,
          createdBy: remote.createdBy.toJson(),
          createdByLabel: remote.createdByLabel,
          version: remote.version,
          createdAt: remote.createdAt,
          updatedAt: remote.updatedAt,
          syncState: hasMore ? SyncState.pending : SyncState.synced,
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
        final hasColor = payload.containsKey('color');
        final colorValue = payload['color'] as String?;
        final remote = await apiClient.postProjectsByProjectIdTasks(
          projectId: payload['project_id'] as String,
          body: PostProjectsByProjectIdTasksRequest(
            title: payload['title'] as String,
            description: payload['description'] as String?,
            status: statusText != null
                ? PostProjectsByProjectIdTasksRequestStatus.fromJson(statusText)
                : null,
            color: hasColor
                ? (
                    value: colorValue == null
                        ? null
                        : PostProjectsByProjectIdTasksRequestColor.fromJson(
                            colorValue,
                          ),
                  )
                : null,
            parentId: payload.containsKey('parent_id')
                ? (value: payload['parent_id'] as String?)
                : null,
            position: payload['position'] as int?,
          ),
        );
        await database.remapEntityId(
          entityType: 'tasks',
          oldId: op.entityId,
          newId: remote.id,
          afterOutboxId: op.id,
        );
        await database.updateQueuedExpectedVersion(
          entityType: 'tasks',
          entityId: remote.id,
          newVersion: remote.version,
          afterOutboxId: op.id,
        );
        final hasMore = await database.hasPendingOutboxAfter(
          entityType: 'tasks',
          entityId: remote.id,
          afterOutboxId: op.id,
        );
        await database.upsertTask(
          id: remote.id,
          projectId: remote.projectId,
          parentId: remote.parentId,
          title: remote.title,
          status: remote.status.toJson(),
          description: remote.description,
          color: remote.color?.toJson(),
          position: remote.position,
          createdBy: remote.createdBy.toJson(),
          createdByLabel: remote.createdByLabel,
          version: remote.version,
          createdAt: remote.createdAt,
          updatedAt: remote.updatedAt,
          syncState: hasMore ? SyncState.pending : SyncState.synced,
        );
      case ('tasks', 'update'):
        final version =
            op.expectedVersion ?? (payload['expected_version'] as int);
        final statusText = payload['status'] as String?;
        final hasColor = payload.containsKey('color');
        final colorValue = payload['color'] as String?;
        final remote = await apiClient.patchTasksByTaskId(
          taskId: op.entityId,
          body: PatchTasksByTaskIdRequest(
            expectedVersion: version,
            title: payload['title'] as String?,
            description: payload['description'] as String?,
            status: statusText != null
                ? PatchTasksByTaskIdRequestStatus.fromJson(statusText)
                : null,
            color: hasColor
                ? (
                    value: colorValue == null
                        ? null
                        : PatchTasksByTaskIdRequestColor.fromJson(colorValue),
                  )
                : null,
            position: payload['position'] as int?,
          ),
        );
        await database.updateQueuedExpectedVersion(
          entityType: 'tasks',
          entityId: remote.id,
          newVersion: remote.version,
          afterOutboxId: op.id,
        );
        final hasMore = await database.hasPendingOutboxAfter(
          entityType: 'tasks',
          entityId: remote.id,
          afterOutboxId: op.id,
        );
        await database.upsertTask(
          id: remote.id,
          projectId: remote.projectId,
          parentId: remote.parentId,
          title: remote.title,
          status: remote.status.toJson(),
          description: remote.description,
          color: remote.color?.toJson(),
          position: remote.position,
          createdBy: remote.createdBy.toJson(),
          createdByLabel: remote.createdByLabel,
          version: remote.version,
          createdAt: remote.createdAt,
          updatedAt: remote.updatedAt,
          syncState: hasMore ? SyncState.pending : SyncState.synced,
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
        await database.updateQueuedExpectedVersion(
          entityType: 'tasks',
          entityId: remote.id,
          newVersion: remote.version,
          afterOutboxId: op.id,
        );
        final hasMore = await database.hasPendingOutboxAfter(
          entityType: 'tasks',
          entityId: remote.id,
          afterOutboxId: op.id,
        );
        await database.upsertTask(
          id: remote.id,
          projectId: remote.projectId,
          parentId: remote.parentId,
          title: remote.title,
          status: remote.status.toJson(),
          description: remote.description,
          color: remote.color?.toJson(),
          position: remote.position,
          createdBy: remote.createdBy.toJson(),
          createdByLabel: remote.createdByLabel,
          version: remote.version,
          createdAt: remote.createdAt,
          updatedAt: remote.updatedAt,
          syncState: hasMore ? SyncState.pending : SyncState.synced,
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
          color: remote.color?.toJson(),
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
          await database.updateQueuedExpectedVersion(
            entityType: 'tasks',
            entityId: item.id,
            newVersion: item.version,
            afterOutboxId: op.id,
          );
          final hasMore = await database.hasPendingOutboxAfter(
            entityType: 'tasks',
            entityId: item.id,
            afterOutboxId: op.id,
          );
          await database.upsertTask(
            id: item.id,
            projectId: item.projectId,
            parentId: item.parentId,
            title: item.title,
            status: item.status.toJson(),
            description: item.description,
            color: item.color?.toJson(),
            position: item.position,
            createdBy: item.createdBy.toJson(),
            createdByLabel: item.createdByLabel,
            version: item.version,
            createdAt: item.createdAt,
            updatedAt: item.updatedAt,
            syncState: hasMore ? SyncState.pending : SyncState.synced,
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
        final localNoteId = payload['local_note_id'] as String?;
        final localLinkId = payload['local_link_id'] as String?;
        if (localNoteId != null) {
          await database.remapEntityId(
            entityType: 'notes',
            oldId: localNoteId,
            newId: note.id,
            afterOutboxId: op.id,
          );
          if (!_entityRemapsController.isClosed) {
            _entityRemapsController.add((
              entityType: 'notes',
              oldId: localNoteId,
              newId: note.id,
            ));
          }
        }
        if (localLinkId != null) {
          await database.remapEntityId(
            entityType: 'links',
            oldId: localLinkId,
            newId: link.id,
            afterOutboxId: op.id,
          );
        }
        final preview = note.bodyMarkdown.length > 240
            ? note.bodyMarkdown.substring(0, 240)
            : note.bodyMarkdown;
        await database.upsertNote(
          id: note.id,
          projectId: note.projectId,
          title: note.title,
          bodyPreview: preview,
          bodyMarkdown: note.bodyMarkdown,
          color: note.color?.toJson(),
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
        final hasColor = payload.containsKey('color');
        final colorValue = payload['color'] as String?;
        final remote = await apiClient.postProjectsByProjectIdNotes(
          projectId: payload['project_id'] as String,
          body: PostProjectsByProjectIdNotesRequest(
            title: payload['title'] as String,
            bodyMarkdown: payload['body_markdown'] as String?,
            color: hasColor
                ? (
                    value: colorValue == null
                        ? null
                        : PostProjectsByProjectIdNotesRequestColor.fromJson(
                            colorValue,
                          ),
                  )
                : null,
            pinned: payload['pinned'] as bool?,
          ),
        );
        await database.remapEntityId(
          entityType: 'notes',
          oldId: op.entityId,
          newId: remote.id,
          afterOutboxId: op.id,
        );
        if (!_entityRemapsController.isClosed) {
          _entityRemapsController.add((
            entityType: 'notes',
            oldId: op.entityId,
            newId: remote.id,
          ));
        }
        await database.updateQueuedExpectedVersion(
          entityType: 'notes',
          entityId: remote.id,
          newVersion: remote.version,
          afterOutboxId: op.id,
        );
        final hasMore = await database.hasPendingOutboxAfter(
          entityType: 'notes',
          entityId: remote.id,
          afterOutboxId: op.id,
        );
        final currentLocal = hasMore
            ? await database.getNoteById(remote.id)
            : null;
        final preview = remote.bodyMarkdown.length > 240
            ? remote.bodyMarkdown.substring(0, 240)
            : remote.bodyMarkdown;
        await database.upsertNote(
          id: remote.id,
          projectId: currentLocal?.projectId ?? remote.projectId,
          title: currentLocal?.title ?? remote.title,
          bodyPreview: currentLocal?.bodyPreview ?? preview,
          bodyMarkdown: currentLocal?.bodyMarkdown ?? remote.bodyMarkdown,
          color: currentLocal != null
              ? currentLocal.color
              : remote.color?.toJson(),
          pinnedAt: currentLocal != null
              ? currentLocal.pinnedAt
              : remote.pinnedAt,
          createdBy: remote.createdBy.toJson(),
          createdByLabel: remote.createdByLabel,
          version: remote.version,
          createdAt: remote.createdAt,
          updatedAt: currentLocal?.updatedAt ?? remote.updatedAt,
          syncState: hasMore ? SyncState.pending : SyncState.synced,
        );
      case ('notes', 'update'):
        final version =
            op.expectedVersion ?? (payload['expected_version'] as int);
        final hasColor = payload.containsKey('color');
        final colorValue = payload['color'] as String?;
        final remote = await apiClient.patchNotesByNoteId(
          noteId: op.entityId,
          body: PatchNotesByNoteIdRequest(
            expectedVersion: version,
            title: payload['title'] as String?,
            bodyMarkdown: payload['body_markdown'] as String?,
            color: hasColor
                ? (
                    value: colorValue == null
                        ? null
                        : PatchNotesByNoteIdRequestColor.fromJson(colorValue),
                  )
                : null,
            pinned: payload['pinned'] as bool?,
          ),
        );
        await database.updateQueuedExpectedVersion(
          entityType: 'notes',
          entityId: remote.id,
          newVersion: remote.version,
          afterOutboxId: op.id,
        );
        final hasMore = await database.hasPendingOutboxAfter(
          entityType: 'notes',
          entityId: remote.id,
          afterOutboxId: op.id,
        );
        final currentLocal = hasMore
            ? await database.getNoteById(remote.id)
            : null;
        final preview = remote.bodyMarkdown.length > 240
            ? remote.bodyMarkdown.substring(0, 240)
            : remote.bodyMarkdown;
        await database.upsertNote(
          id: remote.id,
          projectId: currentLocal?.projectId ?? remote.projectId,
          title: currentLocal?.title ?? remote.title,
          bodyPreview: currentLocal?.bodyPreview ?? preview,
          bodyMarkdown: currentLocal?.bodyMarkdown ?? remote.bodyMarkdown,
          color: currentLocal != null
              ? currentLocal.color
              : remote.color?.toJson(),
          pinnedAt: currentLocal != null
              ? currentLocal.pinnedAt
              : remote.pinnedAt,
          createdBy: remote.createdBy.toJson(),
          createdByLabel: remote.createdByLabel,
          version: remote.version,
          createdAt: remote.createdAt,
          updatedAt: remote.updatedAt,
          syncState: hasMore ? SyncState.pending : SyncState.synced,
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
        await database.updateQueuedExpectedVersion(
          entityType: 'notes',
          entityId: remote.id,
          newVersion: remote.version,
          afterOutboxId: op.id,
        );
        final hasMore = await database.hasPendingOutboxAfter(
          entityType: 'notes',
          entityId: remote.id,
          afterOutboxId: op.id,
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
          color: remote.color?.toJson(),
          pinnedAt: remote.pinnedAt,
          createdBy: remote.createdBy.toJson(),
          createdByLabel: remote.createdByLabel,
          version: remote.version,
          createdAt: remote.createdAt,
          updatedAt: remote.updatedAt,
          syncState: hasMore ? SyncState.pending : SyncState.synced,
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
        await database.remapEntityId(
          entityType: 'links',
          oldId: op.entityId,
          newId: remote.id,
          afterOutboxId: op.id,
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

  Map<String, Object?> _decodePayload(String payloadJson) {
    final decoded = jsonDecode(payloadJson);
    return decoded is Map<String, Object?> ? decoded : <String, Object?>{};
  }

  Set<String> _extractReferencedIds(Map<String, Object?> payload) {
    final refs = <String>{};
    for (final key in const [
      'project_id',
      'target_project_id',
      'parent_id',
      'task_id',
      'note_id',
    ]) {
      final value = payload[key];
      if (value is String && value.isNotEmpty) {
        refs.add(value);
      }
    }
    final items = payload['items'];
    if (items is List<Object?>) {
      for (final item in items) {
        if (item is Map<Object?, Object?> && item['id'] is String) {
          refs.add(item['id'] as String);
        }
      }
    }
    return refs;
  }

  Future<SyncStatus> _computeStatus({
    bool? isSyncing,
    bool? isOnline,
    DateTime? lastSyncedAt,
    String? lastError,
    bool clearError = false,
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
      lastError: clearError ? null : (lastError ?? _currentStatus.lastError),
    );
    return _currentStatus;
  }

  Future<void> _emitStatus({
    bool? isSyncing,
    bool? isOnline,
    DateTime? lastSyncedAt,
    String? lastError,
    bool clearError = false,
  }) async {
    final status = await _computeStatus(
      isSyncing: isSyncing,
      isOnline: isOnline,
      lastSyncedAt: lastSyncedAt,
      lastError: lastError,
      clearError: clearError,
    );
    if (!_statusController.isClosed) {
      _statusController.add(status);
    }
  }

  void dispose() {
    _statusController.close();
  }
}
