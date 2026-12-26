import 'package:dio/dio.dart';

import '../../../core/api/api_error.dart';
import 'api_key_model.dart';

class ApiKeysRepository {
  ApiKeysRepository({required this.dio});

  static const String apiKeyPrefix = 'not_';
  static const int _secondsPerDay = 60 * 60 * 24;

  final Dio dio;

  Future<List<ApiKeySummary>> listKeys() async {
    try {
      final response = await dio.get<Object?>('/api/auth/api-key/list');
      final data = response.data;
      final rawItems = switch (data) {
        final Map<Object?, Object?> map when map['apiKeys'] is List<Object?> =>
          map['apiKeys']! as List<Object?>,
        final List<Object?> list => list,
        _ => const <Object?>[],
      };

      final items = <ApiKeySummary>[];
      for (final rawItem in rawItems) {
        if (rawItem is Map<Object?, Object?>) {
          items.add(_parseSummary(rawItem));
        }
      }
      return items;
    } on DioException catch (error) {
      throw ApiError.fromDioException(error);
    }
  }

  Future<CreatedApiKey> createKey({
    required String name,
    int expiresInDays = 90,
  }) async {
    final trimmedName = name.trim();
    if (trimmedName.isEmpty) {
      throw ArgumentError.value(name, 'name', 'API key name cannot be empty');
    }
    if (expiresInDays < 1 || expiresInDays > 365) {
      throw RangeError.range(expiresInDays, 1, 365, 'expiresInDays');
    }

    try {
      final response = await dio.post<Map<Object?, Object?>>(
        '/api/auth/api-key/create',
        data: {
          'name': trimmedName,
          'prefix': apiKeyPrefix,
          'expiresIn': expiresInDays * _secondsPerDay,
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
      return CreatedApiKey(summary: _parseSummary(data), rawKey: rawKey);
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
      await dio.post<Object?>(
        '/api/auth/api-key/delete',
        data: {'keyId': trimmedId},
      );
    } on DioException catch (error) {
      throw ApiError.fromDioException(error);
    }
  }

  ApiKeySummary _parseSummary(Map<Object?, Object?> map) {
    final id = (map['id'] as String?) ?? '';
    final rawStart = (map['start'] as String?)?.trim() ?? '';
    final rawPrefix = (map['prefix'] as String?)?.trim() ?? apiKeyPrefix;
    final start = rawStart.isNotEmpty ? rawStart : rawPrefix;
    final rawName = (map['name'] as String?)?.trim();
    final name = (rawName != null && rawName.isNotEmpty) ? rawName : start;
    final enabled = map['enabled'] is bool ? map['enabled']! as bool : true;
    final createdAt =
        _parseDateTime(map['createdAt']) ?? DateTime.now().toUtc();
    final expiresAt = _parseDateTime(map['expiresAt']);

    return ApiKeySummary(
      id: id,
      name: name,
      start: start,
      createdAt: createdAt,
      expiresAt: expiresAt,
      enabled: enabled,
    );
  }

  DateTime? _parseDateTime(Object? raw) {
    if (raw is! String || raw.trim().isEmpty) {
      return null;
    }
    return DateTime.tryParse(raw)?.toUtc();
  }
}
