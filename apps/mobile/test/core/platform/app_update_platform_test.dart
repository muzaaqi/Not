import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:not_mobile/core/platform/app_update_platform.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const channel = MethodChannel('id.my.muzone.not_mobile/app_update');
  final calls = <MethodCall>[];

  tearDown(() {
    calls.clear();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
  });

  test('getAppVersion parses versionName and versionCode', () async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
          calls.add(call);
          return <String, Object?>{'versionName': '0.1.0', 'versionCode': 2};
        });

    final platform = MethodChannelAppUpdatePlatform();
    final version = await platform.getAppVersion();

    expect(calls.single.method, 'getAppVersion');
    expect(version.versionName, '0.1.0');
    expect(version.versionCode, 2);
  });

  test('canRequestPackageInstalls forwards boolean response', () async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
          calls.add(call);
          return false;
        });

    final platform = MethodChannelAppUpdatePlatform();
    expect(await platform.canRequestPackageInstalls(), isFalse);
    expect(calls.single.method, 'canRequestPackageInstalls');
  });

  test('installApk forwards args and maps native errors cleanly', () async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
          calls.add(call);
          throw PlatformException(
            code: 'CHECKSUM_MISMATCH',
            message: 'SHA-256 mismatch',
          );
        });

    final platform = MethodChannelAppUpdatePlatform();
    await expectLater(
      () => platform.installApk(
        filePath: '/data/cache/updates/not.apk',
        expectedSha256: 'abc123',
      ),
      throwsA(
        isA<AppUpdateInstallException>().having(
          (error) => error.reason,
          'reason',
          AppUpdateInstallFailure.checksumMismatch,
        ),
      ),
    );
    expect(calls.single.method, 'installApk');
    expect(calls.single.arguments, {
      'filePath': '/data/cache/updates/not.apk',
      'expectedSha256': 'abc123',
    });

    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
          throw PlatformException(
            code: 'INVALID_PATH',
            message: 'Invalid APK path',
          );
        });

    await expectLater(
      () => platform.installApk(filePath: '/etc/passwd'),
      throwsA(
        isA<AppUpdateInstallException>().having(
          (error) => error.reason,
          'reason',
          AppUpdateInstallFailure.invalidPath,
        ),
      ),
    );

    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
          throw PlatformException(
            code: 'MISSING_CHECKSUM',
            message: 'Missing SHA-256 digest',
          );
        });

    await expectLater(
      () => platform.installApk(filePath: '/data/cache/updates/not.apk'),
      throwsA(
        isA<AppUpdateInstallException>().having(
          (error) => error.reason,
          'reason',
          AppUpdateInstallFailure.missingChecksum,
        ),
      ),
    );
  });
}
