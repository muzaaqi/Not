import 'package:flutter/foundation.dart';

enum ApiKeyScope {
  readOnly('read_only'),
  readWrite('read_write');

  const ApiKeyScope(this.wireValue);
  final String wireValue;

  static ApiKeyScope fromWire(String? raw) {
    return raw == 'read_write' ? ApiKeyScope.readWrite : ApiKeyScope.readOnly;
  }
}

@immutable
class ApiKeySummary {
  const ApiKeySummary({
    required this.id,
    required this.name,
    required this.start,
    required this.createdAt,
    required this.enabled,
    this.scope = ApiKeyScope.readOnly,
    this.projectIds,
    this.expiresAt,
  });

  final String id;
  final String name;
  final String start;
  final ApiKeyScope scope;
  final List<String>? projectIds;
  final DateTime createdAt;
  final DateTime? expiresAt;
  final bool enabled;
}

@immutable
class CreatedApiKey {
  const CreatedApiKey({required this.summary, required this.rawKey});

  final ApiKeySummary summary;
  final String rawKey;
}
