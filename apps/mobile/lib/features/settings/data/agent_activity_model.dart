import 'package:flutter/foundation.dart';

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
  final String entityType;
  final String entityId;
  final String action;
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
