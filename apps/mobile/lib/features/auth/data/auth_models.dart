import 'package:freezed_annotation/freezed_annotation.dart';

part 'auth_models.freezed.dart';

@freezed
sealed class AuthUser with _$AuthUser {
  const factory AuthUser({
    required String id,
    required String email,
    required String name,
    String? image,
  }) = _AuthUser;
}

@freezed
sealed class AuthState with _$AuthState {
  const factory AuthState.unauthenticated() = UnauthenticatedState;

  const factory AuthState.authenticated(
    AuthUser user, {
    @Default(false) bool isOfflineSession,
  }) = AuthenticatedState;
}
