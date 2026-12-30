import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:path_provider/path_provider.dart';

import 'app_update_model.dart';

const String githubReleasesEndpoint =
    'https://api.github.com/repos/muzaaqi/Not/releases?per_page=10';
const String allowedApkDownloadPrefix =
    'https://github.com/muzaaqi/Not/releases/download/';

const String _lastCheckedKey = 'not_update_last_checked_at';
const String _includePrereleasesKey = 'not_update_include_prereleases';
const String _dismissedTagKey = 'not_update_dismissed_tag';

abstract interface class AppUpdatePreferencesStore {
  Future<String?> read(String key);
  Future<void> write(String key, String value);
  Future<void> delete(String key);
}

class SecureStorageUpdatePreferences implements AppUpdatePreferencesStore {
  const SecureStorageUpdatePreferences({FlutterSecureStorage? storage})
    : _storage = storage ?? _defaultStorage;

  static const FlutterSecureStorage _defaultStorage = FlutterSecureStorage(
    aOptions: AndroidOptions(resetOnError: true),
  );

  final FlutterSecureStorage _storage;

  @override
  Future<String?> read(String key) => _storage.read(key: key);

  @override
  Future<void> write(String key, String value) =>
      _storage.write(key: key, value: value);

  @override
  Future<void> delete(String key) => _storage.delete(key: key);
}

class AppUpdateRepository {
  AppUpdateRepository({
    Dio? dio,
    AppUpdatePreferencesStore? preferencesStore,
    Future<Directory> Function()? updatesDirectoryProvider,
  }) : _dio =
           dio ??
           Dio(
             BaseOptions(
               connectTimeout: const Duration(seconds: 10),
               receiveTimeout: const Duration(minutes: 2),
               headers: const <String, String>{
                 'Accept': 'application/vnd.github+json',
               },
             ),
           ),
       _preferencesStore =
           preferencesStore ?? const SecureStorageUpdatePreferences(),
       _updatesDirectoryProvider =
           updatesDirectoryProvider ?? _defaultUpdatesDirectory;

  final Dio _dio;
  final AppUpdatePreferencesStore _preferencesStore;
  final Future<Directory> Function() _updatesDirectoryProvider;

  static Future<Directory> _defaultUpdatesDirectory() async {
    final tempDir = await getTemporaryDirectory();
    return Directory('${tempDir.path}${Platform.pathSeparator}updates');
  }

  Future<AppReleaseInfo?> fetchLatestRelease({
    required bool includePrereleases,
  }) async {
    final response = await _dio.get<Object?>(
      githubReleasesEndpoint,
      options: Options(
        headers: const <String, String>{
          'Accept': 'application/vnd.github+json',
        },
      ),
    );
    final rawData = response.data;
    if (rawData is! List<Object?>) {
      return null;
    }

    AppReleaseInfo? bestRelease;
    for (final entry in rawData) {
      if (entry is! Map<Object?, Object?>) {
        continue;
      }
      final parsed = _parseRelease(
        entry,
        includePrereleases: includePrereleases,
      );
      if (parsed == null) {
        continue;
      }
      if (bestRelease == null ||
          parsed.version.compareTo(bestRelease.version) > 0) {
        bestRelease = parsed;
      }
    }
    return bestRelease;
  }

  Future<String> downloadApk({
    required AppReleaseInfo release,
    required void Function(int received, int total) onProgress,
    CancelToken? cancelToken,
  }) async {
    if (!release.downloadUrl.startsWith(allowedApkDownloadPrefix)) {
      throw ArgumentError.value(
        release.downloadUrl,
        'release.downloadUrl',
        'Download URL must belong to the official GitHub releases origin.',
      );
    }

    final updatesDir = await _updatesDirectoryProvider();
    if (!updatesDir.existsSync()) {
      await updatesDir.create(recursive: true);
    }
    await _cleanupStaleApks(updatesDir);

    final sanitizedTag = release.tagName.replaceAll(
      RegExp(r'[^A-Za-z0-9._-]'),
      '_',
    );
    final destinationPath =
        '${updatesDir.path}${Platform.pathSeparator}not-update-$sanitizedTag.apk';

    try {
      await _dio.download(
        release.downloadUrl,
        destinationPath,
        onReceiveProgress: onProgress,
        cancelToken: cancelToken,
        options: Options(followRedirects: true, maxRedirects: 5),
      );
      return destinationPath;
    } on Object {
      final partialFile = File(destinationPath);
      if (partialFile.existsSync()) {
        await partialFile.delete();
      }
      rethrow;
    }
  }

  Future<DateTime?> readLastCheckedAt() async {
    try {
      final raw = await _preferencesStore.read(_lastCheckedKey);
      return raw == null ? null : DateTime.tryParse(raw);
    } on Object {
      return null;
    }
  }

  Future<void> writeLastCheckedAt(DateTime timestamp) async {
    try {
      await _preferencesStore.write(
        _lastCheckedKey,
        timestamp.toUtc().toIso8601String(),
      );
    } on Object {
      return;
    }
  }

  Future<bool> readIncludePrereleases() async {
    try {
      final raw = await _preferencesStore.read(_includePrereleasesKey);
      return raw == 'true';
    } on Object {
      return false;
    }
  }

  Future<void> writeIncludePrereleases(bool enabled) async {
    try {
      await _preferencesStore.write(
        _includePrereleasesKey,
        enabled ? 'true' : 'false',
      );
    } on Object {
      return;
    }
  }

  Future<String?> readDismissedTag() async {
    try {
      return await _preferencesStore.read(_dismissedTagKey);
    } on Object {
      return null;
    }
  }

  Future<void> writeDismissedTag(String? tagName) async {
    try {
      if (tagName == null || tagName.isEmpty) {
        await _preferencesStore.delete(_dismissedTagKey);
      } else {
        await _preferencesStore.write(_dismissedTagKey, tagName);
      }
    } on Object {
      return;
    }
  }

  Future<void> _cleanupStaleApks(Directory updatesDir) async {
    await for (final entity in updatesDir.list(followLinks: false)) {
      if (entity is File && entity.path.toLowerCase().endsWith('.apk')) {
        try {
          await entity.delete();
        } on Object {
          continue;
        }
      }
    }
  }

  AppReleaseInfo? _parseRelease(
    Map<Object?, Object?> json, {
    required bool includePrereleases,
  }) {
    if (json['draft'] == true) {
      return null;
    }
    final isPrerelease = json['prerelease'] == true;
    if (isPrerelease && !includePrereleases) {
      return null;
    }
    final rawTag = json['tag_name'];
    if (rawTag is! String || rawTag.trim().isEmpty) {
      return null;
    }
    final version = SemVer.tryParse(rawTag);
    if (version == null) {
      return null;
    }
    final assets = json['assets'];
    if (assets is! List<Object?>) {
      return null;
    }
    Map<Object?, Object?>? apkAsset;
    for (final rawAsset in assets) {
      if (rawAsset is! Map<Object?, Object?>) {
        continue;
      }
      final name = rawAsset['name'];
      final downloadUrl = rawAsset['browser_download_url'];
      if (name is String &&
          name.toLowerCase().endsWith('.apk') &&
          downloadUrl is String &&
          downloadUrl.startsWith(allowedApkDownloadPrefix)) {
        apkAsset = rawAsset;
        break;
      }
    }
    if (apkAsset == null) {
      return null;
    }
    final rawDigest = apkAsset['digest'];
    final sha256 = rawDigest is String && rawDigest.startsWith('sha256:')
        ? rawDigest.substring('sha256:'.length).trim().toLowerCase()
        : null;
    final rawSize = apkAsset['size'];
    final rawName = json['name'];
    final rawNotes = json['body'];
    final rawPublishedAt = json['published_at'];
    return AppReleaseInfo(
      tagName: rawTag.trim(),
      version: version,
      name: rawName is String && rawName.trim().isNotEmpty
          ? rawName.trim()
          : rawTag.trim(),
      notes: rawNotes is String ? rawNotes.trim() : '',
      downloadUrl: apkAsset['browser_download_url']! as String,
      sha256: sha256,
      sizeBytes: rawSize is num ? rawSize.toInt() : null,
      isPrerelease: isPrerelease,
      publishedAt: rawPublishedAt is String
          ? DateTime.tryParse(rawPublishedAt)
          : null,
    );
  }
}
