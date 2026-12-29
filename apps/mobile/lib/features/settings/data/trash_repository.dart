import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';

import '../../../core/api/api_error.dart';

enum TrashEntityType {
  project,
  task,
  note;

  String get wireValue => name;

  static TrashEntityType fromWire(String raw) {
    return switch (raw) {
      'project' => TrashEntityType.project,
      'task' => TrashEntityType.task,
      _ => TrashEntityType.note,
    };
  }
}

@immutable
class TrashItem {
  const TrashItem({
    required this.entityType,
    required this.id,
    required this.projectId,
    required this.projectName,
    required this.title,
    required this.deletedAt,
    required this.version,
  });

  final TrashEntityType entityType;
  final String id;
  final String projectId;
  final String projectName;
  final String title;
  final DateTime deletedAt;
  final int version;
}

class TrashRepository {
  TrashRepository({required this.dio});

  final Dio dio;

  Future<List<TrashItem>> list({String type = 'all', int limit = 30}) async {
    try {
      final response = await dio.get<Map<Object?, Object?>>(
        '/trash',
        queryParameters: {'type': type, 'limit': limit},
      );
      final rawItems = response.data?['items'];
      if (rawItems is! List<Object?>) {
        return const <TrashItem>[];
      }
      final items = <TrashItem>[];
      for (final rawItem in rawItems) {
        if (rawItem is! Map<Object?, Object?>) continue;
        final entityType = rawItem['entity_type'];
        final id = rawItem['id'];
        final projectId = rawItem['project_id'];
        final projectName = rawItem['project_name'];
        final title = rawItem['title'];
        final deletedAtRaw = rawItem['deleted_at'];
        final version = rawItem['version'];
        if (entityType is! String ||
            id is! String ||
            projectId is! String ||
            projectName is! String ||
            title is! String ||
            version is! int) {
          continue;
        }
        items.add(
          TrashItem(
            entityType: TrashEntityType.fromWire(entityType),
            id: id,
            projectId: projectId,
            projectName: projectName,
            title: title,
            deletedAt:
                DateTime.tryParse(deletedAtRaw as String? ?? '')?.toUtc() ??
                DateTime.now().toUtc(),
            version: version,
          ),
        );
      }
      return items;
    } on DioException catch (error) {
      throw ApiError.fromDioException(error);
    }
  }

  Future<void> restore(TrashEntityType entityType, String entityId) async {
    try {
      await dio.post<Map<Object?, Object?>>(
        '/trash/${entityType.wireValue}/$entityId/restore',
      );
    } on DioException catch (error) {
      throw ApiError.fromDioException(error);
    }
  }
}
