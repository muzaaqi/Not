import 'package:flutter/foundation.dart';

@immutable
class ApiKeySummary {
  const ApiKeySummary({
    required this.id,
    required this.name,
    required this.start,
    required this.createdAt,
    required this.enabled,
    this.expiresAt,
  });

  final String id;
  final String name;
  final String start;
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
