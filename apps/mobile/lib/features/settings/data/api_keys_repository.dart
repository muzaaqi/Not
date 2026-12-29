import 'package:dio/dio.dart';

import '../../../core/api/api_error.dart';
import 'api_key_model.dart';

class ApiKeysRepository {
  ApiKeysRepository({required this.dio});

  static const String apiKeyPrefix = 'not_';

  final Dio dio;

  Future<List<ApiKeySummary>> listKeys() async {
    try {
      final response = await dio.get<Object?>('/agent-keys');
      final data = response.data;
      final rawItems = switch (data) {
        final Map<Object?, Object?> map when map['items'] is List<Object?> =>
          map['items']! as List<Object?>,
        _ => const <Object?>[],
      };

      final items = <ApiKeySummary>[];
      for (final rawItem in rawItems) {
        if (rawItem is Map<Object?, Object?>) {
          final parsed = _tryParseSummary(rawItem);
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

  Future<CreatedApiKey> createKey({
    required String name,
    ApiKeyScope scope = ApiKeyScope.readOnly,
    List<String>? projectIds,
    int expiresInDays = 90,
  }) async {
    final trimmedName = name.trim();
    if (trimmedName.isEmpty) {
      throw ArgumentError.value(name, 'name', 'API key name cannot be empty');
    }
    if (expiresInDays < 1 || expiresInDays > 365) {
      throw RangeError.range(expiresInDays, 1, 365, 'expiresInDays');
    }

    final normalizedProjectIds = (projectIds != null && projectIds.isNotEmpty)
        ? projectIds
        : null;

    try {
      final response = await dio.post<Map<Object?, Object?>>(
        '/agent-keys',
        data: {
          'name': trimmedName,
          'scope': scope.wireValue,
          'project_ids': ?normalizedProjectIds,
          'expires_in_days': expiresInDays,
        },
      );
      final data = response.data;
      if (data == null) {
        throw const UnknownApiError('Empty response when creating API key.');
      }
      final rawKey = data['key'];
      if (rawKey is! String || rawKey.trim().isEmpty) {
        throw const UnknownApiError('Missing API key in server response.');
      }
      final rawApiKey = data['api_key'];
      if (rawApiKey is! Map<Object?, Object?>) {
        throw const UnknownApiError('Missing API key metadata in response.');
      }
      final summary = _tryParseSummary(rawApiKey);
      if (summary == null) {
        throw const UnknownApiError('Missing API key ID in server response.');
      }
      return CreatedApiKey(summary: summary, rawKey: rawKey);
    } on DioException catch (error) {
      throw ApiError.fromDioException(error);
    }
  }

  Future<void> revokeKey(String keyId) async {
    final trimmedId = keyId.trim();
    if (trimmedId.isEmpty) {
      throw ArgumentError.value(keyId, 'keyId', 'API key ID cannot be empty');
    }
    try {
      await dio.delete<Object?>('/agent-keys/$trimmedId');
    } on DioException catch (error) {
      throw ApiError.fromDioException(error);
    }
  }

  ApiKeySummary? _tryParseSummary(Map<Object?, Object?> map) {
    final id = _readString(map['id']);
    if (id == null) {
      return null;
    }
    final start = _readString(map['start']) ?? apiKeyPrefix;
    final name = _readString(map['name']) ?? start;
    final scope = ApiKeyScope.fromWire(_readString(map['scope']));
    final projectIds = _readStringList(map['project_ids']);
    final enabled = map['enabled'] is bool ? map['enabled']! as bool : true;
    final createdAt =
        _parseDateTime(map['created_at']) ?? DateTime.now().toUtc();
    final expiresAt = _parseDateTime(map['expires_at']);

    return ApiKeySummary(
      id: id,
      name: name,
      start: start,
      scope: scope,
      projectIds: projectIds,
      createdAt: createdAt,
      expiresAt: expiresAt,
      enabled: enabled,
    );
  }

  List<String>? _readStringList(Object? raw) {
    if (raw is! List<Object?>) {
      return null;
    }
    final values = <String>[];
    for (final entry in raw) {
      final parsed = _readString(entry);
      if (parsed != null) {
        values.add(parsed);
      }
    }
    return values.isEmpty ? null : values;
  }

  String? _readString(Object? raw) {
    if (raw is! String) {
      return null;
    }
    final trimmed = raw.trim();
    return trimmed.isEmpty ? null : trimmed;
  }

  DateTime? _parseDateTime(Object? raw) {
    if (raw is! String || raw.trim().isEmpty) {
      return null;
    }
    return DateTime.tryParse(raw)?.toUtc();
  }
}
