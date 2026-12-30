import 'dart:convert';

class RealtimeEvent {
  const RealtimeEvent({
    required this.type,
    required this.action,
    required this.projectId,
    required this.entityId,
    this.version,
    required this.timestamp,
  });

  final String type;
  final String action;
  final String projectId;
  final String entityId;
  final int? version;
  final String timestamp;

  static RealtimeEvent? tryParse(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty || trimmed == 'pong') {
      return null;
    }
    try {
      final decoded = jsonDecode(trimmed);
      if (decoded is! Map<String, dynamic>) {
        return null;
      }
      final type = decoded['type'];
      final action = decoded['action'];
      final projectId = decoded['project_id'];
      final entityId = decoded['entity_id'];
      final timestamp = decoded['timestamp'];
      final version = decoded['version'];
      if (type is! String ||
          action is! String ||
          projectId is! String ||
          entityId is! String ||
          timestamp is! String) {
        return null;
      }
      if (version != null && version is! int) {
        return null;
      }
      return RealtimeEvent(
        type: type,
        action: action,
        projectId: projectId,
        entityId: entityId,
        version: version as int?,
        timestamp: timestamp,
      );
    } on FormatException {
      return null;
    }
  }
}
