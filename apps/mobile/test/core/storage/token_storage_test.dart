import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:not_mobile/core/storage/token_storage.dart';

class MockFlutterSecureStorage extends Mock implements FlutterSecureStorage {}

void main() {
  late MockFlutterSecureStorage secureStorage;
  late SecureTokenStorage tokenStorage;

  setUp(() {
    secureStorage = MockFlutterSecureStorage();
    tokenStorage = SecureTokenStorage(secureStorage);
  });

  test('writes, reads, and clears bearer token under stable key', () async {
    when(
      () => secureStorage.write(
        key: 'not_session_bearer_token',
        value: 'tok_123',
      ),
    ).thenAnswer((_) async {});
    when(() => secureStorage.read(key: 'not_session_bearer_token'))
        .thenAnswer((_) async => 'tok_123');
    when(() => secureStorage.delete(key: 'not_session_bearer_token'))
        .thenAnswer((_) async {});

    await tokenStorage.writeToken('tok_123');
    expect(await tokenStorage.readToken(), 'tok_123');
    await tokenStorage.clearToken();

    verify(
      () => secureStorage.write(
        key: 'not_session_bearer_token',
        value: 'tok_123',
      ),
    ).called(1);
    verify(() => secureStorage.delete(key: 'not_session_bearer_token'))
        .called(1);
  });

  test('returns null when stored token is empty or whitespace', () async {
    when(() => secureStorage.read(key: 'not_session_bearer_token'))
        .thenAnswer((_) async => '   ');

    expect(await tokenStorage.readToken(), isNull);
  });

  test('throws ArgumentError when writing empty or whitespace token', () async {
    expect(() => tokenStorage.writeToken('   '), throwsA(isA<ArgumentError>()));
  });
}
