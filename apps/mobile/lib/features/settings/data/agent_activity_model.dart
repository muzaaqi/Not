import 'package:flutter/foundation.dart';

enum AgentActivityEntityType {
  task,
  note,
  link,
  unknown;

  static AgentActivityEntityType fromWire(String raw) {
    return switch (raw) {
      'task' => AgentActivityEntityType.task,
      'note' => AgentActivityEntityType.note,
      'link' => AgentActivityEntityType.link,
      _ => AgentActivityEntityType.unknown,
    };
  }
}

enum AgentActivityAction {
  createTask,
  updateTask,
  createNote,
  appendToNote,
  linkTaskNote,
  unknown;

  static AgentActivityAction fromWire(String raw) {
    return switch (raw) {
      'create_task' => AgentActivityAction.createTask,
      'update_task' => AgentActivityAction.updateTask,
      'create_note' => AgentActivityAction.createNote,
      'append_to_note' => AgentActivityAction.appendToNote,
      'link_task_note' => AgentActivityAction.linkTaskNote,
      _ => AgentActivityAction.unknown,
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
