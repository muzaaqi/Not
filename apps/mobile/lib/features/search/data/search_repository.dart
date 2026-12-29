import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';

import '../../../core/api/api_error.dart';

enum SearchEntityType { task, note }

@immutable
class SearchResultItem {
  const SearchResultItem({
    required this.entityType,
    required this.id,
    required this.projectId,
    required this.projectName,
    required this.title,
    required this.preview,
    required this.updatedAt,
    this.projectIcon,
    this.status,
  });

  final SearchEntityType entityType;
  final String id;
  final String projectId;
  final String projectName;
  final String? projectIcon;
  final String title;
  final String preview;
  final String? status;
  final DateTime updatedAt;
}

class SearchRepository {
  SearchRepository({required this.dio});

  final Dio dio;

  Future<List<SearchResultItem>> search({
    required String query,
    String type = 'all',
    int limit = 20,
  }) async {
    final trimmed = query.trim();
    if (trimmed.isEmpty) {
      return const <SearchResultItem>[];
    }
    try {
      final response = await dio.get<Map<Object?, Object?>>(
        '/search',
        queryParameters: {'q': trimmed, 'type': type, 'limit': limit},
      );
      final rawItems = response.data?['items'];
      if (rawItems is! List<Object?>) {
        return const <SearchResultItem>[];
      }
      final items = <SearchResultItem>[];
      for (final rawItem in rawItems) {
        if (rawItem is! Map<Object?, Object?>) continue;
        final entityTypeRaw = rawItem['entity_type'];
        final id = rawItem['id'];
        final projectId = rawItem['project_id'];
        final projectName = rawItem['project_name'];
        final title = rawItem['title'];
        final updatedAtRaw = rawItem['updated_at'];
        if (id is! String ||
            projectId is! String ||
            projectName is! String ||
            title is! String) {
          continue;
        }
        final isTask = entityTypeRaw == 'task';
        final preview = isTask
            ? (rawItem['description_preview'] as String? ?? '')
            : (rawItem['body_preview'] as String? ?? '');
        items.add(
          SearchResultItem(
            entityType: isTask ? SearchEntityType.task : SearchEntityType.note,
            id: id,
            projectId: projectId,
            projectName: projectName,
            projectIcon: rawItem['project_icon'] as String?,
            title: title,
            preview: preview,
            status: rawItem['status'] as String?,
            updatedAt:
                DateTime.tryParse(updatedAtRaw as String? ?? '')?.toUtc() ??
                DateTime.now().toUtc(),
          ),
        );
      }
      return items;
    } on DioException catch (error) {
      throw ApiError.fromDioException(error);
    }
  }
}
