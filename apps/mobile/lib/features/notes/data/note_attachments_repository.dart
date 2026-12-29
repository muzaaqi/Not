import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/api/api_error.dart';
import '../../../core/api/api_providers.dart';

const int maxNoteImageSizeBytes = 5 * 1024 * 1024;

class UploadedNoteImage {
  const UploadedNoteImage({
    required this.id,
    required this.url,
    required this.contentType,
    required this.sizeBytes,
  });

  final String id;
  final String url;
  final String contentType;
  final int sizeBytes;
}

class NoteAttachmentsRepository {
  NoteAttachmentsRepository({required Dio dio}) : _dio = dio;

  final Dio _dio;

  Future<UploadedNoteImage> uploadNoteImage({
    required String noteId,
    required Uint8List bytes,
    required String contentType,
  }) async {
    if (bytes.isEmpty) {
      throw const ValidationError('Image payload is empty.');
    }
    if (bytes.lengthInBytes > maxNoteImageSizeBytes) {
      throw const ValidationError('Image must be 5 MB or smaller.');
    }
    try {
      final response = await _dio.post<Map<String, dynamic>>(
        '/notes/$noteId/images',
        data: bytes,
        options: Options(
          contentType: contentType,
          headers: {'content-length': bytes.lengthInBytes},
        ),
      );
      final data = response.data;
      if (data == null) {
        throw const UnknownApiError('Could not upload image.');
      }
      return UploadedNoteImage(
        id: data['id'] as String,
        url: data['url'] as String,
        contentType: data['content_type'] as String,
        sizeBytes: data['size_bytes'] as int,
      );
    } on DioException catch (error) {
      throw ApiError.fromDioException(error);
    }
  }

  Future<Uint8List?> fetchAttachmentBytes(String url) async {
    try {
      final response = await _dio.get<List<int>>(
        url,
        options: Options(responseType: ResponseType.bytes),
      );
      final data = response.data;
      if (data == null) {
        return null;
      }
      return Uint8List.fromList(data);
    } on Object {
      return null;
    }
  }
}

final noteAttachmentsRepositoryProvider = Provider<NoteAttachmentsRepository>((
  ref,
) {
  return NoteAttachmentsRepository(dio: ref.read(dioProvider));
});
