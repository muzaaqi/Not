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
      final summary = _tryParseSummary(data);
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
      await dio.post<Object?>(
        '/api/auth/api-key/delete',
        data: {'keyId': trimmedId},
      );
    } on DioException catch (error) {
      throw ApiError.fromDioException(error);
    }
  }

  ApiKeySummary? _tryParseSummary(Map<Object?, Object?> map) {
    final id = _readString(map['id']);
    if (id == null) {
      return null;
    }
    final rawStart = _readString(map['start']);
    final rawPrefix = _readString(map['prefix']) ?? apiKeyPrefix;
    final start = rawStart ?? rawPrefix;
    final name = _readString(map['name']) ?? start;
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
