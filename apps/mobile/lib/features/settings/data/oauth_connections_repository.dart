import 'package:dio/dio.dart';
import 'package:not_api_client/not_api_client.dart';

import '../../../core/api/api_error.dart';

class OAuthConnection {
  const OAuthConnection({
    required this.clientId,
    required this.clientName,
    required this.redirectHost,
    required this.scopes,
    this.allowedProjectIds,
    required this.createdAt,
  });

  final String clientId;
  final String? clientName;
  final String redirectHost;
  final List<String> scopes;
  final List<String>? allowedProjectIds;
  final DateTime? createdAt;

  String get displayName {
    final trimmed = clientName?.trim();
    if (trimmed != null && trimmed.isNotEmpty) {
      return trimmed;
    }
    return clientId;
  }

  bool get canWrite => scopes.contains('not:write');
}

class OAuthConnectionsRepository {
  OAuthConnectionsRepository({required ApiClient apiClient})
    : _apiClient = apiClient;

  final ApiClient _apiClient;

  Future<List<OAuthConnection>> listConnections() async {
    try {
      final response = await _apiClient.getOauthConnections();
      return response.data
          .map(
            (item) => OAuthConnection(
              clientId: item.clientId,
              clientName: item.clientName,
              redirectHost: item.redirectHost,
              scopes: item.scopes,
              allowedProjectIds: item.allowedProjectIds?.value,
              createdAt: item.createdAt != null
                  ? DateTime.tryParse(item.createdAt!)
                  : null,
            ),
          )
          .toList(growable: false);
    } on DioException catch (error) {
      throw ApiError.fromDioException(error);
    }
  }

  Future<void> revokeConnection(String clientId) async {
    try {
      await _apiClient.deleteOauthConnectionsByClientId(clientId: clientId);
    } on DioException catch (error) {
      throw ApiError.fromDioException(error);
    }
  }
}
