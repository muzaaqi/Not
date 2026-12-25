import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  final resDir = Directory('android/app/src/main/res');

  test('AndroidManifest configures app label, backup off, and INTERNET', () {
    final manifest = File('android/app/src/main/AndroidManifest.xml')
        .readAsStringSync();

    expect(manifest, contains('android:label="Not"'));
    expect(manifest, contains('android:allowBackup="false"'));
    expect(manifest, contains('android.permission.INTERNET'));
  });

  test('Android 12+ light and dark splash styles reference ic_splash_logo', () {
    final lightStyles = File('${resDir.path}/values-v31/styles.xml')
        .readAsStringSync();
    final darkStyles = File('${resDir.path}/values-night-v31/styles.xml')
        .readAsStringSync();

    expect(
      lightStyles,
      contains(
        '<item name="android:windowSplashScreenBackground">#F8FAFD</item>',
      ),
    );
    expect(
      lightStyles,
      contains(
        '<item name="android:windowSplashScreenAnimatedIcon">@drawable/ic_splash_logo</item>',
      ),
    );
    expect(
      lightStyles,
      isNot(contains('android:windowSplashScreenIconBackgroundColor')),
    );
    expect(
      darkStyles,
      contains(
        '<item name="android:windowSplashScreenBackground">#0A1018</item>',
      ),
    );
    expect(
      darkStyles,
      contains(
        '<item name="android:windowSplashScreenAnimatedIcon">@drawable/ic_splash_logo</item>',
      ),
    );
    expect(
      darkStyles,
      isNot(contains('android:windowSplashScreenIconBackgroundColor')),
    );
  });

  test(
    'splash vector logos and legacy launch backgrounds exist for both modes',
    () {
      final lightLogo = File('${resDir.path}/drawable/ic_splash_logo.xml')
          .readAsStringSync();
      final darkLogo = File('${resDir.path}/drawable-night/ic_splash_logo.xml')
          .readAsStringSync();
      final lightBg = File('${resDir.path}/drawable/launch_background.xml')
          .readAsStringSync();
      final darkBg = File('${resDir.path}/drawable-night/launch_background.xml')
          .readAsStringSync();
      final v21Bg = File('${resDir.path}/drawable-v21/launch_background.xml')
          .readAsStringSync();

      expect(lightLogo, contains('#3A5A8C'));
      expect(lightLogo, contains('fillAlpha="0.88"'));
      expect(darkLogo, contains('#C8D3EA'));
      expect(darkLogo, contains('fillAlpha="0.88"'));
      expect(lightBg, contains('#F8FAFD'));
      expect(lightBg, contains('android:width="288dp"'));
      expect(lightBg, contains('@drawable/ic_splash_logo'));
      expect(darkBg, contains('#0A1018'));
      expect(darkBg, contains('android:width="288dp"'));
      expect(darkBg, contains('@drawable/ic_splash_logo'));
      expect(v21Bg, contains('#F8FAFD'));
      expect(v21Bg, contains('android:width="288dp"'));
      expect(v21Bg, contains('@drawable/ic_splash_logo'));
    },
  );
}
