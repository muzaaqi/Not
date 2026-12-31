import 'package:not_api_client/not_api_client.dart';

class PushTokenRepository {
  PushTokenRepository({required ApiClient apiClient}) : _apiClient = apiClient;

  final ApiClient _apiClient;

  Future<void> registerToken(String token) async {
    await _apiClient.postDevicesPushToken(
      body: PostDevicesPushTokenRequest(
        token: token,
        platform: PostDevicesPushTokenRequestPlatform.android,
      ),
    );
  }

  Future<void> unregisterToken(String token) async {
    await _apiClient.deleteDevicesPushToken(
      body: DeleteDevicesPushTokenRequest(token: token),
    );
  }
}
