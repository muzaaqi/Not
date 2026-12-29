import 'package:dio/dio.dart';

import '../../../core/api/api_error.dart';
import 'agent_activity_model.dart';

class AgentActivityRepository {
  AgentActivityRepository({required this.dio});

  final Dio dio;

  Future<List<AgentActivityItem>> list({
    String? projectId,
    int limit = 30,
  }) async {
    try {
      final response = await dio.get<Map<Object?, Object?>>(
        '/agent-activity',
        queryParameters: {'project_id': ?projectId, 'limit': limit},
      );
      final data = response.data;
      final rawItems = data?['items'];
      if (rawItems is! List<Object?>) {
        return const <AgentActivityItem>[];
      }
      final items = <AgentActivityItem>[];
      for (final rawItem in rawItems) {
        if (rawItem is Map<Object?, Object?>) {
          final parsed = _tryParseItem(rawItem);
          if (parsed != null) {
            items.add(parsed);
          }
        }
      }
      return items;
    } on DioException catch (error) {
      throw ApiError.fromDioException(error);
    }
  }

  Future<AgentActivityItem> revert(String activityId) async {
    try {
      final response = await dio.post<Map<Object?, Object?>>(
        '/agent-activity/$activityId/revert',
      );
      final data = response.data;
      if (data == null) {
        throw const UnknownApiError('Empty response when reverting activity.');
      }
      final parsed = _tryParseItem(data);
      if (parsed == null) {
        throw const UnknownApiError('Invalid activity entry in response.');
      }
      return parsed;
    } on DioException catch (error) {
      throw ApiError.fromDioException(error);
    }
  }

  AgentActivityItem? _tryParseItem(Map<Object?, Object?> map) {
    final id = _readString(map['id']);
    final projectId = _readString(map['project_id']);
    final entityType = _readString(map['entity_type']);
    final entityId = _readString(map['entity_id']);
    final action = _readString(map['action']);
    if (id == null ||
        projectId == null ||
        entityType == null ||
        entityId == null ||
        action == null) {
      return null;
    }
    return AgentActivityItem(
      id: id,
      apiKeyId: _readString(map['api_key_id']),
      apiKeyLabel: _readString(map['api_key_label']),
      projectId: projectId,
      entityType: AgentActivityEntityType.fromWire(entityType),
      entityId: entityId,
      action: AgentActivityAction.fromWire(action),
      beforeSnapshot: _readMap(map['before_snapshot']),
      afterSnapshot: _readMap(map['after_snapshot']),
      revertedAt: _parseDateTime(map['reverted_at']),
      createdAt: _parseDateTime(map['created_at']) ?? DateTime.now().toUtc(),
    );
  }

  String? _readString(Object? raw) {
    if (raw is! String) {
      return null;
    }
    final trimmed = raw.trim();
    return trimmed.isEmpty ? null : trimmed;
  }

  Map<String, Object?>? _readMap(Object? raw) {
    if (raw is! Map<Object?, Object?>) {
      return null;
    }
    final result = <String, Object?>{};
    for (final entry in raw.entries) {
      if (entry.key is String) {
        result[entry.key! as String] = entry.value;
      }
    }
    return result;
  }

  DateTime? _parseDateTime(Object? raw) {
    if (raw is! String || raw.trim().isEmpty) {
      return null;
    }
    return DateTime.tryParse(raw)?.toUtc();
  }
}
