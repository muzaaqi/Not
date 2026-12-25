import 'package:flutter/foundation.dart';

class ApiConfig {
  const ApiConfig({required this.baseUrl, this.googleServerClientId});

  factory ApiConfig.fromEnvironment() {
    const rawBaseUrl = String.fromEnvironment(
      'MOBILE_API_BASE_URL',
      defaultValue: 'http://10.0.2.2:3001',
    );
    const rawGoogleClientId = String.fromEnvironment(
      'MOBILE_GOOGLE_SERVER_CLIENT_ID',
    );
    final normalizedClientId = rawGoogleClientId.trim().isEmpty
        ? null
        : rawGoogleClientId.trim();
    return ApiConfig(
      baseUrl: validateBaseUrl(rawBaseUrl, isReleaseMode: kReleaseMode),
      googleServerClientId: normalizedClientId,
    );
  }

  final String baseUrl;
  final String? googleServerClientId;

  static String validateBaseUrl(
    String rawBaseUrl, {
    required bool isReleaseMode,
  }) {
    final trimmed = rawBaseUrl.trim();
    final parsed = Uri.tryParse(trimmed);
    if (trimmed.isEmpty ||
        parsed == null ||
        !parsed.hasScheme ||
        parsed.host.isEmpty) {
      throw StateError('MOBILE_API_BASE_URL must be a valid URL.');
    }
    if (isReleaseMode && parsed.scheme != 'https') {
      throw StateError('MOBILE_API_BASE_URL must use HTTPS in release builds.');
    }
    return trimmed;
  }
}
