import 'package:dio/dio.dart';
import 'package:not_api_client/not_api_client.dart';

import '../api/api_error.dart';
import '../database/app_database.dart';
import '../database/tables.dart';

sealed class ConflictResolution {
  const ConflictResolution();
}

final class MarkedForManualResolution extends ConflictResolution {
  const MarkedForManualResolution(this.message);

  final String message;
}

final class DroppedDeletedOnServer extends ConflictResolution {
  const DroppedDeletedOnServer();
}

final class ConflictRetryDeferred extends ConflictResolution {
  const ConflictRetryDeferred(this.message);

  final String message;
}

class ConflictResolver {
  ConflictResolver({required this.database, required this.apiClient});

  final AppDatabase database;
  final ApiClient apiClient;

  Future<ConflictResolution> resolveConflict(
    OutboxOperation operation,
    String conflictMessage,
  ) async {
    if (operation.entityType == 'tasks' && operation.operation == 'reorder') {
      await database.markOutboxStatus(
        id: operation.id,
        status: OutboxStatus.conflict,
        retryCount: operation.retryCount + 1,
        lastError: conflictMessage,
      );
      return MarkedForManualResolution(conflictMessage);
    }
    try {
      await _refreshEntityFromServer(operation.entityType, operation.entityId);
      await database.markOutboxStatus(
        id: operation.id,
        status: OutboxStatus.conflict,
        retryCount: operation.retryCount + 1,
        lastError: conflictMessage,
      );
      return MarkedForManualResolution(conflictMessage);
    } on DioException catch (error) {
      final mapped = ApiError.fromDioException(error);
      if (mapped is NetworkError) {
        await database.markOutboxStatus(
          id: operation.id,
          status: OutboxStatus.pending,
          retryCount: operation.retryCount + 1,
          lastError: mapped.message,
        );
        return ConflictRetryDeferred(mapped.message);
      }
      if (mapped is NotFoundError && operation.operation != 'create') {
        await _markLocalDeleted(operation.entityType, operation.entityId);
        await database.deleteOutboxOperation(operation.id);
        return const DroppedDeletedOnServer();
      }
      await database.markOutboxStatus(
        id: operation.id,
        status: OutboxStatus.conflict,
        retryCount: operation.retryCount + 1,
        lastError: conflictMessage,
      );
      return ConflictRetryDeferred(mapped.message);
    }
  }

  Future<void> _refreshEntityFromServer(
    String entityType,
    String entityId,
  ) async {
    switch (entityType) {
      case 'projects':
        final remote = await apiClient.getProjectsByProjectId(
          projectId: entityId,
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
          syncState: SyncState.conflict,
        );
      case 'tasks':
        final remote = await apiClient.getTasksByTaskId(taskId: entityId);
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
          syncState: SyncState.conflict,
        );
      case 'notes':
        final remote = await apiClient.getNotesByNoteId(noteId: entityId);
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
          isContext: remote.isContext,
          createdBy: remote.createdBy.toJson(),
          createdByLabel: remote.createdByLabel,
          version: remote.version,
          createdAt: remote.createdAt,
          updatedAt: remote.updatedAt,
          syncState: SyncState.conflict,
        );
      default:
        break;
    }
  }

  Future<void> _markLocalDeleted(String entityType, String entityId) async {
    final now = DateTime.now().toUtc();
    switch (entityType) {
      case 'projects':
        final local = await database.getProjectById(entityId);
        if (local != null) {
          await database.upsertProject(
            id: local.id,
            name: local.name,
            icon: local.icon,
            isInbox: local.isInbox,
            pinnedAt: local.pinnedAt,
            archivedAt: local.archivedAt,
            createdBy: local.createdBy,
            createdByLabel: local.createdByLabel,
            version: local.version,
            createdAt: local.createdAt,
            updatedAt: now,
            deletedAt: now,
          );
        }
      case 'tasks':
        final local = await database.getTaskById(entityId);
        if (local != null) {
          await database.upsertTask(
            id: local.id,
            projectId: local.projectId,
            parentId: local.parentId,
            title: local.title,
            status: local.status,
            description: local.description,
            position: local.position,
            createdBy: local.createdBy,
            createdByLabel: local.createdByLabel,
            version: local.version,
            createdAt: local.createdAt,
            updatedAt: now,
            deletedAt: now,
          );
        }
      case 'notes':
        final local = await database.getNoteById(entityId);
        if (local != null) {
          await database.upsertNote(
            id: local.id,
            projectId: local.projectId,
            title: local.title,
            bodyPreview: local.bodyPreview,
            bodyMarkdown: local.bodyMarkdown,
            pinnedAt: local.pinnedAt,
            isContext: local.isContext,
            createdBy: local.createdBy,
            createdByLabel: local.createdByLabel,
            version: local.version,
            createdAt: local.createdAt,
            updatedAt: now,
            deletedAt: now,
          );
        }
      default:
        break;
    }
  }
}
