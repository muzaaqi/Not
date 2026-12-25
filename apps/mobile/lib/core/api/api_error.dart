import 'package:dio/dio.dart';

import '../strings/app_strings.dart';

sealed class ApiError implements Exception {
  const ApiError(this.message, {this.statusCode});

  factory ApiError.fromDioException(DioException error) {
    switch (error.type) {
      case DioExceptionType.connectionTimeout:
      case DioExceptionType.sendTimeout:
      case DioExceptionType.receiveTimeout:
      case DioExceptionType.transformTimeout:
      case DioExceptionType.connectionError:
        return const NetworkError(AppStrings.errorNetwork);
      case DioExceptionType.badCertificate:
      case DioExceptionType.unknown:
        return UnknownApiError(
          AppStrings.errorUnknown,
          statusCode: error.response?.statusCode,
        );
      case DioExceptionType.cancel:
        return UnknownApiError(
          error.message ?? AppStrings.errorUnknown,
          statusCode: error.response?.statusCode,
        );
      case DioExceptionType.badResponse:
        final statusCode = error.response?.statusCode;
        final serverMessage = _extractMessage(error.response?.data);
        return switch (statusCode) {
          401 => UnauthorizedError(
            serverMessage ?? AppStrings.errorUnauthorized,
            statusCode: statusCode,
          ),
          403 => ForbiddenError(
            serverMessage ?? AppStrings.errorForbidden,
            statusCode: statusCode,
          ),
          404 => NotFoundError(
            serverMessage ?? AppStrings.errorNotFound,
            statusCode: statusCode,
          ),
          409 => ConflictError(
            serverMessage ?? AppStrings.errorConflict,
            statusCode: statusCode,
          ),
          422 => ValidationError(
            serverMessage ?? AppStrings.errorValidation,
            statusCode: statusCode,
          ),
          429 => RateLimitedError(
            serverMessage ?? AppStrings.errorRateLimited,
            statusCode: statusCode,
          ),
          final code? when code >= 500 => ServerError(
            serverMessage ?? AppStrings.errorServer,
            statusCode: code,
          ),
          _ => UnknownApiError(
            serverMessage ?? AppStrings.errorUnknown,
            statusCode: statusCode,
          ),
        };
    }
  }

  final String message;
  final int? statusCode;

  static String? _extractMessage(Object? data) {
    if (data is Map<Object?, Object?>) {
      final candidate = data['message'] ?? data['error'];
      if (candidate is String && candidate.trim().isNotEmpty) {
        return candidate.trim();
      }
    }
    return null;
  }

  @override
  String toString() =>
      '$runtimeType(statusCode: $statusCode, message: $message)';
}

final class UnauthorizedError extends ApiError {
  const UnauthorizedError(super.message, {super.statusCode});
}

final class ForbiddenError extends ApiError {
  const ForbiddenError(super.message, {super.statusCode});
}

final class NotFoundError extends ApiError {
  const NotFoundError(super.message, {super.statusCode});
}

final class ConflictError extends ApiError {
  const ConflictError(super.message, {super.statusCode});
}

final class ValidationError extends ApiError {
  const ValidationError(super.message, {super.statusCode});
}

final class RateLimitedError extends ApiError {
  const RateLimitedError(super.message, {super.statusCode});
}

final class NetworkError extends ApiError {
  const NetworkError(super.message, {super.statusCode});
}

final class ServerError extends ApiError {
  const ServerError(super.message, {super.statusCode});
}

final class UnknownApiError extends ApiError {
  const UnknownApiError(super.message, {super.statusCode});
}
