import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:not_mobile/features/settings/data/app_update_model.dart';
import 'package:not_mobile/features/settings/data/app_update_repository.dart';

class _MockDio extends Mock implements Dio {}

class _InMemoryUpdatePreferences implements AppUpdatePreferencesStore {
  final Map<String, String> values = <String, String>{};

  @override
  Future<String?> read(String key) async => values[key];

  @override
  Future<void> write(String key, String value) async {
    values[key] = value;
  }

  @override
  Future<void> delete(String key) async {
    values.remove(key);
  }
}

void main() {
  setUpAll(() {
    registerFallbackValue(Options());
    registerFallbackValue(CancelToken());
  });

  const validDigest =
      '0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef';

  group('SemVer', () {
    test('orders prerelease and stable versions properly', () {
      final beta1 = SemVer.tryParse('v0.1.0-beta.1')!;
      final beta2 = SemVer.tryParse('0.1.0-beta.2')!;
      final beta10 = SemVer.tryParse('0.1.0-beta.10')!;
      final stable = SemVer.tryParse('v0.1.0+5')!;
      final nextBeta = SemVer.tryParse('0.2.0-beta.1')!;

      expect(beta1.compareTo(beta2), lessThan(0));
      expect(beta2.compareTo(beta10), lessThan(0));
      expect(beta10.compareTo(stable), lessThan(0));
      expect(stable.compareTo(nextBeta), lessThan(0));
      expect(SemVer.tryParse('not-a-version'), isNull);
    });
  });

  group('AppUpdateRepository', () {
    late _MockDio dio;
    late Directory tempDir;
    late _InMemoryUpdatePreferences store;
    late AppUpdateRepository repository;

    setUp(() async {
      dio = _MockDio();
      tempDir = await Directory.systemTemp.createTemp('not_update_repo_test_');
      store = _InMemoryUpdatePreferences();
      repository = AppUpdateRepository(
        dio: dio,
        preferencesStore: store,
        updatesDirectoryProvider: () async => tempDir,
      );
    });

    tearDown(() async {
      if (tempDir.existsSync()) {
        await tempDir.delete(recursive: true);
      }
    });

    test(
      'filters drafts, prereleases, missing digests, and untrusted URLs',
      () async {
        when(() => dio.get<Object?>(any(), options: any(named: 'options')))
            .thenAnswer(
              (_) async => Response<Object?>(
                requestOptions: RequestOptions(path: '/releases'),
                statusCode: 200,
                data: [
                  {
                    'tag_name': 'v0.3.0',
                    'draft': true,
                    'prerelease': false,
                    'name': 'Draft',
                    'body': 'draft',
                    'published_at': '2026-12-30T10:00:00Z',
                    'assets': [
                      {
                        'name': 'not.apk',
                        'digest': 'sha256:$validDigest',
                        'browser_download_url': 'https://github.com/muzaaqi/Not/releases/download/v0.3.0/not.apk',
                      },
                    ],
                  },
                  {
                    'tag_name': 'v0.2.0',
                    'draft': false,
                    'prerelease': false,
                    'name': 'Evil URL',
                    'body': 'bad',
                    'published_at': '2026-12-30T10:00:00Z',
                    'assets': [
                      {
                        'name': 'not.apk',
                        'digest': 'sha256:$validDigest',
                        'browser_download_url': 'https://evil.example/not.apk',
                      },
                    ],
                  },
                  {
                    'tag_name': 'v0.9.0',
                    'draft': false,
                    'prerelease': false,
                    'name': 'Missing digest',
                    'body': 'no sha256',
                    'published_at': '2026-12-30T10:00:00Z',
                    'assets': [
                      {
                        'name': 'not-v0.9.0-android.apk',
                        'browser_download_url': 'https://github.com/muzaaqi/Not/releases/download/v0.9.0/not-v0.9.0-android.apk',
                      },
                    ],
                  },
                  {
                    'tag_name': 'v0.8.0',
                    'draft': false,
                    'prerelease': false,
                    'name': 'Traversal URL',
                    'body': 'dotdot',
                    'published_at': '2026-12-30T10:00:00Z',
                    'assets': [
                      {
                        'name': 'not-v0.8.0-android.apk',
                        'digest': 'sha256:$validDigest',
                        'browser_download_url': 'https://github.com/muzaaqi/Not/releases/download/../evil/not.apk',
                      },
                    ],
                  },
                  {
                    'tag_name': 'v0.1.0-beta.2',
                    'draft': false,
                    'prerelease': true,
                    'name': 'Beta 2',
                    'body': 'notes',
                    'published_at': '2026-12-30T10:00:00Z',
                    'assets': [
                      {
                        'name': 'not-v0.1.0-beta.2-android.apk',
                        'size': 1234,
                        'digest': 'sha256:$validDigest',
                        'browser_download_url': 'https://github.com/muzaaqi/Not/releases/download/v0.1.0-beta.2/not-v0.1.0-beta.2-android.apk',
                      },
                    ],
                  },
                  {
                    'tag_name': 'v0.1.0-beta.1',
                    'draft': false,
                    'prerelease': true,
                    'name': 'Beta 1',
                    'body': 'older',
                    'published_at': '2026-12-29T10:00:00Z',
                    'assets': [
                      {
                        'name': 'not-v0.1.0-beta.1-android.apk',
                        'digest': 'sha256:$validDigest',
                        'browser_download_url': 'https://github.com/muzaaqi/Not/releases/download/v0.1.0-beta.1/not-v0.1.0-beta.1-android.apk',
                      },
                    ],
                  },
                ],
              ),
            );

        final stableOnly = await repository.fetchLatestRelease(
          includePrereleases: false,
        );
        expect(stableOnly, isNull);

        final withBeta = await repository.fetchLatestRelease(
          includePrereleases: true,
        );
        expect(withBeta, isNotNull);
        expect(withBeta!.tagName, 'v0.1.0-beta.2');
        expect(withBeta.sha256, validDigest);
        expect(withBeta.sizeBytes, 1234);
      },
    );

    test('cleans stale APKs and removes partial file on cancel', () async {
      final staleFile = File('${tempDir.path}/stale.apk');
      await staleFile.writeAsString('old');

      final release = AppReleaseInfo(
        tagName: 'v0.1.0-beta.2',
        version: SemVer.tryParse('v0.1.0-beta.2')!,
        name: 'Beta 2',
        notes: 'Notes',
        downloadUrl: 'https://github.com/muzaaqi/Not/releases/download/v0.1.0-beta.2/not.apk',
        sha256: validDigest,
        isPrerelease: true,
      );

      when(
        () => dio.download(
          any(),
          any(),
          onReceiveProgress: any(named: 'onReceiveProgress'),
          cancelToken: any(named: 'cancelToken'),
          options: any(named: 'options'),
        ),
      ).thenAnswer((invocation) async {
        final savePath = invocation.positionalArguments[1] as String;
        await File(savePath).writeAsString('partial');
        throw DioException.requestCancelled(
          requestOptions: RequestOptions(path: release.downloadUrl),
          reason: 'cancelled',
        );
      });

      await expectLater(
        () => repository.downloadApk(
          release: release,
          onProgress: (_, _) {},
          cancelToken: CancelToken(),
        ),
        throwsA(isA<DioException>()),
      );

      expect(staleFile.existsSync(), isFalse);
      expect(
        File('${tempDir.path}/not-update-v0.1.0-beta.2.apk').existsSync(),
        isFalse,
      );
    });

    test('isTrustedApkDownloadUrl rejects path traversal and userinfo', () {
      expect(
        isTrustedApkDownloadUrl(
          'https://github.com/muzaaqi/Not/releases/download/v0.1.0/not.apk',
        ),
        isTrue,
      );
      expect(
        isTrustedApkDownloadUrl(
          'https://github.com/muzaaqi/Not/releases/download/../other/not.apk',
        ),
        isFalse,
      );
      expect(
        isTrustedApkDownloadUrl(
          'https://user@github.com/muzaaqi/Not/releases/download/v0.1.0/not.apk',
        ),
        isFalse,
      );
      expect(
        isTrustedApkDownloadUrl(
          'http://github.com/muzaaqi/Not/releases/download/v0.1.0/not.apk',
        ),
        isFalse,
      );
    });
  });
}
