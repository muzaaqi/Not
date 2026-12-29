import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

class IncomingCaptureIntent {
  const IncomingCaptureIntent({this.title, this.body, this.preferNote = false});

  final String? title;
  final String? body;
  final bool preferNote;

  static IncomingCaptureIntent? fromMap(Map<Object?, Object?> raw) {
    final action = raw['action'] as String?;
    if (action == 'quick_capture') {
      return const IncomingCaptureIntent();
    }
    if (action != 'send_text') {
      return null;
    }
    final text = (raw['text'] as String?)?.trim() ?? '';
    final subject = (raw['subject'] as String?)?.trim() ?? '';
    if (text.isEmpty && subject.isEmpty) {
      return null;
    }
    final isMultiLineOrLong = text.contains('\n') || text.length > 120;
    if (isMultiLineOrLong) {
      return IncomingCaptureIntent(
        title: subject.isNotEmpty ? subject : text.split('\n').first.trim(),
        body: text,
        preferNote: true,
      );
    }
    return IncomingCaptureIntent(
      title: subject.isNotEmpty ? subject : text,
      body: subject.isNotEmpty && text.isNotEmpty ? text : null,
      preferNote: false,
    );
  }
}

class AndroidIntentBridge {
  AndroidIntentBridge() {
    _channel.setMethodCallHandler(_handleMethodCall);
  }

  static const MethodChannel _channel = MethodChannel(
    'id.my.muzone.not_mobile/intents',
  );

  final StreamController<IncomingCaptureIntent> _controller =
      StreamController<IncomingCaptureIntent>.broadcast();
  IncomingCaptureIntent? _pendingIntent;

  Stream<IncomingCaptureIntent> get intents => _controller.stream;

  Future<void> _handleMethodCall(MethodCall call) async {
    if (call.method != 'onIncomingIntent') {
      return;
    }
    final arguments = call.arguments;
    if (arguments is! Map<Object?, Object?>) {
      return;
    }
    final parsed = IncomingCaptureIntent.fromMap(arguments);
    if (parsed == null) {
      return;
    }
    _pendingIntent = parsed;
    _controller.add(parsed);
  }

  Future<IncomingCaptureIntent?> consumePendingIntent() async {
    if (_pendingIntent != null) {
      final intent = _pendingIntent;
      _pendingIntent = null;
      return intent;
    }
    try {
      final result = await _channel.invokeMethod<Map<Object?, Object?>>(
        'consumePendingIntent',
      );
      if (result == null) {
        return null;
      }
      return IncomingCaptureIntent.fromMap(result);
    } on MissingPluginException {
      return null;
    } on PlatformException {
      return null;
    }
  }

  void dispose() {
    unawaited(_controller.close());
  }
}

final androidIntentBridgeProvider = Provider<AndroidIntentBridge>((ref) {
  final bridge = AndroidIntentBridge();
  ref.onDispose(bridge.dispose);
  return bridge;
});
