import 'dart:typed_data';

import 'package:dio/dio.dart';

import '../../../core/api/api_error.dart';
import '../../../core/strings/app_strings.dart';

class AccountRepository {
  AccountRepository({required this.dio});

  final Dio dio;

  Future<Uint8List> exportZip() async {
    try {
      final response = await dio.get<List<int>>(
        '/account/export',
        options: Options(responseType: ResponseType.bytes),
      );
      final bytes = response.data;
      if (bytes == null || bytes.isEmpty) {
        throw const UnknownApiError(AppStrings.exportEmptyArchiveError);
      }
      return Uint8List.fromList(bytes);
    } on DioException catch (error) {
      throw ApiError.fromDioException(error);
    }
  }

  Future<void> deleteAccount(String confirmationPhrase) async {
    try {
      await dio.delete<Map<Object?, Object?>>(
        '/account',
        data: {'confirm': confirmationPhrase},
      );
    } on DioException catch (error) {
      throw ApiError.fromDioException(error);
    }
  }
}
