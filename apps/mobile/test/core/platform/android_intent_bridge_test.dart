import 'package:flutter_test/flutter_test.dart';
import 'package:not_mobile/core/platform/android_intent_bridge.dart';

void main() {
  test('maps short single-line text share to task intent', () {
    final intent = IncomingCaptureIntent.fromMap({
      'action': 'send_text',
      'text': 'Buy groceries',
      'subject': null,
    });
    expect(intent, isNotNull);
    expect(intent!.title, 'Buy groceries');
    expect(intent.body, isNull);
    expect(intent.preferNote, isFalse);
  });

  test('maps multi-line shared text with subject to note intent', () {
    final intent = IncomingCaptureIntent.fromMap({
      'action': 'send_text',
      'subject': 'Meeting recap',
      'text': 'Line one\nLine two',
    });
    expect(intent, isNotNull);
    expect(intent!.title, 'Meeting recap');
    expect(intent.body, 'Line one\nLine two');
    expect(intent.preferNote, isTrue);
  });

  test('maps long single-line text (> 120 chars) to note intent', () {
    final longText = 'A' * 125;
    final intent = IncomingCaptureIntent.fromMap({
      'action': 'send_text',
      'text': longText,
    });
    expect(intent, isNotNull);
    expect(intent!.preferNote, isTrue);
    expect(intent.body, longText);
  });

  test('maps quick_capture action to empty task intent', () {
    final intent = IncomingCaptureIntent.fromMap({'action': 'quick_capture'});
    expect(intent, isNotNull);
    expect(intent!.title, isNull);
    expect(intent.body, isNull);
    expect(intent.preferNote, isFalse);
  });

  test('returns null for unknown action or blank send_text', () {
    expect(IncomingCaptureIntent.fromMap({'action': 'other'}), isNull);
    expect(
      IncomingCaptureIntent.fromMap({'action': 'send_text', 'text': '   '}),
      isNull,
    );
  });
}
