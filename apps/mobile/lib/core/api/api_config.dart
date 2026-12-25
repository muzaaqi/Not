class ApiConfig {
  const ApiConfig({required this.baseUrl, this.googleServerClientId});

  factory ApiConfig.fromEnvironment() {
    const rawBaseUrl = String.fromEnvironment(
      'NOT_API_BASE_URL',
      defaultValue: 'http://10.0.2.2:3001',
    );
    const rawGoogleClientId = String.fromEnvironment(
      'NOT_GOOGLE_SERVER_CLIENT_ID',
    );
    final normalizedClientId = rawGoogleClientId.trim().isEmpty
        ? null
        : rawGoogleClientId.trim();
    return ApiConfig(
      baseUrl: rawBaseUrl.trim(),
      googleServerClientId: normalizedClientId,
    );
  }

  final String baseUrl;
  final String? googleServerClientId;
}
