import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:not_mobile/core/api/api_config.dart';
import 'package:not_mobile/core/api/api_error.dart';
import 'package:not_mobile/core/strings/app_strings.dart';

DioException _dioResponseError(int statusCode, {Object? data}) {
  final options = RequestOptions(path: '/projects');
  return DioException(
    requestOptions: options,
    type: DioExceptionType.badResponse,
    response: Response<Object?>(
      requestOptions: options,
      statusCode: statusCode,
      data: data,
    ),
  );
}

void main() {
  test('maps HTTP status codes to typed ApiError subtypes', () {
    expect(
      ApiError.fromDioException(_dioResponseError(401)),
      isA<UnauthorizedError>(),
    );
    expect(
      ApiError.fromDioException(_dioResponseError(403)),
      isA<ForbiddenError>(),
    );
    expect(
      ApiError.fromDioException(_dioResponseError(404)),
      isA<NotFoundError>(),
    );

    final conflict = ApiError.fromDioException(
      _dioResponseError(409, data: {'message': 'Version mismatch'}),
    );
    expect(conflict, isA<ConflictError>());
    expect(conflict.message, 'Version mismatch');

    expect(
      ApiError.fromDioException(_dioResponseError(422)),
      isA<ValidationError>(),
    );
    expect(
      ApiError.fromDioException(_dioResponseError(429)),
      isA<RateLimitedError>(),
    );
    expect(
      ApiError.fromDioException(_dioResponseError(500)),
      isA<ServerError>(),
    );
  });

  test('maps connection failures and timeouts to NetworkError', () {
    final options = RequestOptions(path: '/projects');
    expect(
      ApiError.fromDioException(
        DioException(
          requestOptions: options,
          type: DioExceptionType.connectionError,
        ),
      ),
      isA<NetworkError>(),
    );
    expect(
      ApiError.fromDioException(
        DioException(
          requestOptions: options,
          type: DioExceptionType.connectionTimeout,
        ),
      ),
      isA<NetworkError>(),
    );
  });

  test('hides raw exception message on unknown DioException and enforces HTTPS in release', () {
    final options = RequestOptions(path: '/projects');
    final unknown = ApiError.fromDioException(
      DioException(
        requestOptions: options,
        type: DioExceptionType.unknown,
        message: 'SocketException: internal/host/path',
      ),
    );
    expect(unknown.message, AppStrings.errorUnknown);

    expect(
      () => ApiConfig.validateBaseUrl(
        'http://10.0.2.2:3001',
        isReleaseMode: true,
      ),
      throwsA(isA<StateError>()),
    );
    expect(
      ApiConfig.validateBaseUrl(
        'https://api.not.muzone.my.id',
        isReleaseMode: true,
      ),
      'https://api.not.muzone.my.id',
    );
  });
}
