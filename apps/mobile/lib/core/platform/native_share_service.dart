import 'package:flutter/services.dart';

abstract final class NativeShareService {
  static const MethodChannel _channel = MethodChannel(
    'id.my.muzone.not_mobile/share',
  );

  static Future<bool> sharePlainText({
    required String text,
    String? subject,
  }) async {
    try {
      final result = await _channel.invokeMethod<bool>('shareText', {
        'text': text,
        'subject': subject,
      });
      return result ?? false;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    }
  }
}
