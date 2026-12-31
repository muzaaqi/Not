import '../router/app_routes.dart';

final RegExp _safeIdPattern = RegExp(r'^[A-Za-z0-9_-]{1,128}$');

class PushPayload {
  const PushPayload({
    required this.type,
    required this.action,
    required this.projectId,
    required this.entityId,
  });

  final String type;
  final String action;
  final String projectId;
  final String entityId;

  static PushPayload? tryParse(Map<String, dynamic> data) {
    final type = data['type'];
    final action = data['action'];
    final projectId = data['project_id'];
    final entityId = data['entity_id'];
    if (type is! String ||
        action is! String ||
        projectId is! String ||
        entityId is! String) {
      return null;
    }
    final trimmedType = type.trim();
    final trimmedAction = action.trim();
    final trimmedProjectId = projectId.trim();
    final trimmedEntityId = entityId.trim();
    if (trimmedType.isEmpty ||
        trimmedAction.isEmpty ||
        !_safeIdPattern.hasMatch(trimmedProjectId) ||
        !_safeIdPattern.hasMatch(trimmedEntityId)) {
      return null;
    }
    return PushPayload(
      type: trimmedType,
      action: trimmedAction,
      projectId: trimmedProjectId,
      entityId: trimmedEntityId,
    );
  }
}

String resolvePushRoute(PushPayload payload) {
  if (payload.type == 'note.changed' && payload.action != 'deleted') {
    return AppRoutes.noteDetail(payload.entityId);
  }
  return AppRoutes.projectBoard(payload.projectId);
}
