import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:not_mobile/core/platform/app_update_platform.dart';
import 'package:not_mobile/core/strings/app_strings.dart';
import 'package:not_mobile/features/settings/data/app_update_model.dart';
import 'package:not_mobile/features/settings/data/app_update_repository.dart';
import 'package:not_mobile/features/settings/providers/app_update_providers.dart';

class _MockPlatform extends Mock implements AppUpdatePlatform {}

class _MockRepository extends Mock implements AppUpdateRepository {}

void main() {
  setUpAll(() {
    registerFallbackValue(
      AppReleaseInfo(
        tagName: 'v0.1.0',
        version: SemVer.tryParse('0.1.0')!,
        name: '0.1.0',
        notes: '',
        downloadUrl:
            'https://github.com/muzaaqi/Not/releases/download/v0.1.0/not.apk',
        sha256:
            '0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef',
        isPrerelease: false,
      ),
    );
    registerFallbackValue(CancelToken());
  });

  late _MockPlatform platform;
  late _MockRepository repository;
  late ProviderContainer container;

  final newerRelease = AppReleaseInfo(
    tagName: 'v0.2.0',
    version: SemVer.tryParse('0.2.0')!,
    name: 'Not 0.2.0',
    notes: 'Changelog',
    downloadUrl:
        'https://github.com/muzaaqi/Not/releases/download/v0.2.0/not.apk',
    sha256: '0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef',
    isPrerelease: false,
  );

  setUp(() {
    platform = _MockPlatform();
    repository = _MockRepository();

    when(() => platform.getAppVersion()).thenAnswer(
      (_) async =>
          const InstalledAppVersion(versionName: '0.1.0', versionCode: 1),
    );
    when(() => platform.canRequestPackageInstalls())
        .thenAnswer((_) async => true);
    when(() => platform.openUnknownSourcesSettings()).thenAnswer((_) async {});
    when(
      () => platform.installApk(
        filePath: any(named: 'filePath'),
        expectedSha256: any(named: 'expectedSha256'),
      ),
    ).thenAnswer((_) async {});

    when(() => repository.readIncludePrereleases())
        .thenAnswer((_) async => false);
    when(() => repository.readLastCheckedAt()).thenAnswer((_) async => null);
    when(() => repository.writeLastCheckedAt(any())).thenAnswer((_) async {});
    when(() => repository.readDismissedTag()).thenAnswer((_) async => null);

    container = ProviderContainer(
      overrides: [
        appUpdatePlatformProvider.overrideWithValue(platform),
        appUpdateRepositoryProvider.overrideWithValue(repository),
      ],
    );
  });

  tearDown(() => container.dispose());

  test('auto-check respects 12h cache while force check bypasses it', () async {
    when(() => repository.readLastCheckedAt()).thenAnswer(
      (_) async => DateTime.now().toUtc().subtract(const Duration(hours: 2)),
    );
    when(() => repository.fetchLatestRelease(includePrereleases: false))
        .thenAnswer((_) async => newerRelease);

    final notifier = container.read(appUpdateControllerProvider.notifier);
    final cached = await notifier.checkForUpdates(force: false);
    expect(cached, isNull);
    verifyNever(
      () => repository.fetchLatestRelease(
        includePrereleases: any(named: 'includePrereleases'),
      ),
    );

    final forced = await notifier.checkForUpdates(force: true);
    expect(forced?.tagName, 'v0.2.0');
    expect(
      container.read(appUpdateControllerProvider).phase,
      AppUpdatePhase.available,
    );
  });

  test(
    'downloadAndInstall emits downloading progress and installing phase',
    () async {
      final observedPhases = <AppUpdatePhase>[];
      final observedProgress = <double?>[];
      container.listen(appUpdateControllerProvider, (_, next) {
        observedPhases.add(next.phase);
        observedProgress.add(next.downloadProgress);
      });
      when(() => repository.fetchLatestRelease(includePrereleases: false))
          .thenAnswer((_) async => newerRelease);
      when(
        () => repository.downloadApk(
          release: any(named: 'release'),
          onProgress: any(named: 'onProgress'),
          cancelToken: any(named: 'cancelToken'),
        ),
      ).thenAnswer((invocation) async {
        final onProgress =
            invocation.namedArguments[#onProgress] as void Function(int, int);
        onProgress(25, 100);
        onProgress(75, 100);
        return '/cache/updates/not-update-v0.2.0.apk';
      });

      final notifier = container.read(appUpdateControllerProvider.notifier);
      await notifier.checkForUpdates(force: true);
      await notifier.downloadAndInstall();

      expect(observedPhases, contains(AppUpdatePhase.downloading));
      expect(observedProgress, containsAll([0.25, 0.75, 1.0]));
      expect(observedPhases, contains(AppUpdatePhase.installing));
      verify(
        () => platform.installApk(
          filePath: '/cache/updates/not-update-v0.2.0.apk',
          expectedSha256: newerRelease.sha256,
        ),
      ).called(1);
    },
  );

  test(
    'auto-check suppresses dismissed tag while manual check surfaces it',
    () async {
      when(() => repository.readDismissedTag())
          .thenAnswer((_) async => 'v0.2.0');
      when(() => repository.fetchLatestRelease(includePrereleases: false))
          .thenAnswer((_) async => newerRelease);

      final notifier = container.read(appUpdateControllerProvider.notifier);
      expect(await notifier.checkForUpdates(force: false), isNull);
      expect((await notifier.checkForUpdates(force: true))?.tagName, 'v0.2.0');
    },
  );

  test(
    'downloadAndInstall transitions to permissionRequired when disallowed',
    () async {
      when(() => platform.canRequestPackageInstalls())
          .thenAnswer((_) async => false);
      when(() => repository.fetchLatestRelease(includePrereleases: false))
          .thenAnswer((_) async => newerRelease);

      final notifier = container.read(appUpdateControllerProvider.notifier);
      await notifier.checkForUpdates(force: true);
      await notifier.downloadAndInstall();

      expect(
        container.read(appUpdateControllerProvider).phase,
        AppUpdatePhase.permissionRequired,
      );
      verifyNever(
        () => repository.downloadApk(
          release: any(named: 'release'),
          onProgress: any(named: 'onProgress'),
          cancelToken: any(named: 'cancelToken'),
        ),
      );
    },
  );

  test('downloadAndInstall handles checksum mismatch cleanly', () async {
    when(() => repository.fetchLatestRelease(includePrereleases: false))
        .thenAnswer((_) async => newerRelease);
    when(
      () => repository.downloadApk(
        release: any(named: 'release'),
        onProgress: any(named: 'onProgress'),
        cancelToken: any(named: 'cancelToken'),
      ),
    ).thenAnswer((invocation) async {
      final onProgress =
          invocation.namedArguments[#onProgress] as void Function(int, int);
      onProgress(50, 100);
      return '/cache/updates/not-update-v0.2.0.apk';
    });
    when(
      () => platform.installApk(
        filePath: '/cache/updates/not-update-v0.2.0.apk',
        expectedSha256:
            '0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef',
      ),
    ).thenThrow(
      const AppUpdateInstallException(
        reason: AppUpdateInstallFailure.checksumMismatch,
      ),
    );

    final notifier = container.read(appUpdateControllerProvider.notifier);
    await notifier.checkForUpdates(force: true);
    await notifier.downloadAndInstall();

    final state = container.read(appUpdateControllerProvider);
    expect(state.phase, AppUpdatePhase.error);
    expect(state.errorMessage, AppStrings.updateChecksumFailed);
  });

  test('cancelDownload aborts and returns to available state', () async {
    when(() => repository.fetchLatestRelease(includePrereleases: false))
        .thenAnswer((_) async => newerRelease);
    when(
      () => repository.downloadApk(
        release: any(named: 'release'),
        onProgress: any(named: 'onProgress'),
        cancelToken: any(named: 'cancelToken'),
      ),
    ).thenAnswer((invocation) async {
      final token = invocation.namedArguments[#cancelToken] as CancelToken;
      final completer = Completer<String>();
      token.whenCancel.then((_) {
        if (!completer.isCompleted) {
          completer.completeError(
            DioException.requestCancelled(
              requestOptions: RequestOptions(path: newerRelease.downloadUrl),
              reason: 'user_cancelled',
            ),
          );
        }
      });
      return completer.future;
    });

    final notifier = container.read(appUpdateControllerProvider.notifier);
    await notifier.checkForUpdates(force: true);
    final downloadFuture = notifier.downloadAndInstall();
    await Future<void>.delayed(Duration.zero);
    notifier.cancelDownload();
    await downloadFuture;

    expect(
      container.read(appUpdateControllerProvider).phase,
      AppUpdatePhase.available,
    );
  });

  test(
    'downloadAndInstall emits downloading progress and installing phase',
    () async {
      final observedPhases = <AppUpdatePhase>[];
      final observedProgress = <double?>[];
      container.listen(appUpdateControllerProvider, (_, next) {
        observedPhases.add(next.phase);
        observedProgress.add(next.downloadProgress);
      });
      when(() => repository.fetchLatestRelease(includePrereleases: false))
          .thenAnswer((_) async => newerRelease);
      when(
        () => repository.downloadApk(
          release: any(named: 'release'),
          onProgress: any(named: 'onProgress'),
          cancelToken: any(named: 'cancelToken'),
        ),
      ).thenAnswer((invocation) async {
        final onProgress =
            invocation.namedArguments[#onProgress] as void Function(int, int);
        onProgress(25, 100);
        onProgress(75, 100);
        return '/cache/updates/not-update-v0.2.0.apk';
      });

      final notifier = container.read(appUpdateControllerProvider.notifier);
      await notifier.checkForUpdates(force: true);
      await notifier.downloadAndInstall();

      expect(observedPhases, contains(AppUpdatePhase.downloading));
      expect(observedProgress, containsAll([0.25, 0.75, 1.0]));
      expect(observedPhases, contains(AppUpdatePhase.installing));
      verify(
        () => platform.installApk(
          filePath: '/cache/updates/not-update-v0.2.0.apk',
          expectedSha256: newerRelease.sha256,
        ),
      ).called(1);
    },
  );
}
