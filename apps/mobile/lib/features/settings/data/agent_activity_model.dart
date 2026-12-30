import 'package:flutter/foundation.dart';

import '../../../core/strings/app_strings.dart';

enum AgentActivityEntityType {
  project,
  task,
  note,
  link,
  unknown;

  static AgentActivityEntityType fromWire(String raw) {
    return switch (raw) {
      'project' => AgentActivityEntityType.project,
      'task' => AgentActivityEntityType.task,
      'note' => AgentActivityEntityType.note,
      'link' => AgentActivityEntityType.link,
      _ => AgentActivityEntityType.unknown,
    };
  }
}

enum AgentActivityAction {
  createProject,
  updateProject,
  deleteProject,
  createTask,
  updateTask,
  moveTask,
  duplicateTask,
  reorderTasks,
  deleteTask,
  createNote,
  updateNote,
  appendToNote,
  moveNote,
  restoreNoteRevision,
  deleteNote,
  linkTaskNote,
  unlinkTaskNote,
  unknown;

  static AgentActivityAction fromWire(String raw) {
    return switch (raw) {
      'create_project' => AgentActivityAction.createProject,
      'update_project' => AgentActivityAction.updateProject,
      'delete_project' => AgentActivityAction.deleteProject,
      'create_task' => AgentActivityAction.createTask,
      'update_task' => AgentActivityAction.updateTask,
      'move_task' => AgentActivityAction.moveTask,
      'duplicate_task' => AgentActivityAction.duplicateTask,
      'reorder_tasks' => AgentActivityAction.reorderTasks,
      'delete_task' => AgentActivityAction.deleteTask,
      'create_note' => AgentActivityAction.createNote,
      'update_note' => AgentActivityAction.updateNote,
      'append_to_note' => AgentActivityAction.appendToNote,
      'move_note' => AgentActivityAction.moveNote,
      'restore_note_revision' => AgentActivityAction.restoreNoteRevision,
      'delete_note' => AgentActivityAction.deleteNote,
      'link_task_note' => AgentActivityAction.linkTaskNote,
      'unlink_task_note' => AgentActivityAction.unlinkTaskNote,
      _ => AgentActivityAction.unknown,
    };
  }

  String get label {
    return switch (this) {
      AgentActivityAction.createProject => AppStrings.agentActionCreateProject,
      AgentActivityAction.updateProject => AppStrings.agentActionUpdateProject,
      AgentActivityAction.deleteProject => AppStrings.agentActionDeleteProject,
      AgentActivityAction.createTask => AppStrings.agentActionCreateTask,
      AgentActivityAction.updateTask => AppStrings.agentActionUpdateTask,
      AgentActivityAction.moveTask => AppStrings.agentActionMoveTask,
      AgentActivityAction.duplicateTask => AppStrings.agentActionDuplicateTask,
      AgentActivityAction.reorderTasks => AppStrings.agentActionReorderTasks,
      AgentActivityAction.deleteTask => AppStrings.agentActionDeleteTask,
      AgentActivityAction.createNote => AppStrings.agentActionCreateNote,
      AgentActivityAction.updateNote => AppStrings.agentActionUpdateNote,
      AgentActivityAction.appendToNote => AppStrings.agentActionAppendNote,
      AgentActivityAction.moveNote => AppStrings.agentActionMoveNote,
      AgentActivityAction.restoreNoteRevision =>
        AppStrings.agentActionRestoreNoteRevision,
      AgentActivityAction.deleteNote => AppStrings.agentActionDeleteNote,
      AgentActivityAction.linkTaskNote => AppStrings.agentActionLinkTaskNote,
      AgentActivityAction.unlinkTaskNote =>
        AppStrings.agentActionUnlinkTaskNote,
      AgentActivityAction.unknown => AppStrings.agentLabel,
    };
  }
}

@immutable
class AgentActivityItem {
  const AgentActivityItem({
    required this.id,
    required this.projectId,
    required this.entityType,
    required this.entityId,
    required this.action,
    required this.createdAt,
    this.apiKeyId,
    this.apiKeyLabel,
    this.beforeSnapshot,
    this.afterSnapshot,
    this.revertedAt,
  });

  final String id;
  final String? apiKeyId;
  final String? apiKeyLabel;
  final String projectId;
  final AgentActivityEntityType entityType;
  final String entityId;
  final AgentActivityAction action;
  final Map<String, Object?>? beforeSnapshot;
  final Map<String, Object?>? afterSnapshot;
  final DateTime? revertedAt;
  final DateTime createdAt;

  bool get isReverted => revertedAt != null;

  AgentActivityItem copyWith({DateTime? revertedAt}) {
    return AgentActivityItem(
      id: id,
      apiKeyId: apiKeyId,
      apiKeyLabel: apiKeyLabel,
      projectId: projectId,
      entityType: entityType,
      entityId: entityId,
      action: action,
      beforeSnapshot: beforeSnapshot,
      afterSnapshot: afterSnapshot,
      revertedAt: revertedAt ?? this.revertedAt,
      createdAt: createdAt,
    );
  }
}
