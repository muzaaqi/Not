import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

@immutable
class InstalledAppVersion {
  const InstalledAppVersion({
    required this.versionName,
    required this.versionCode,
  });

  final String versionName;
  final int versionCode;
}

enum AppUpdateInstallFailure {
  invalidArgs,
  invalidPath,
  fileNotFound,
  missingChecksum,
  checksumMismatch,
  installFailed,
}

class AppUpdateInstallException implements Exception {
  const AppUpdateInstallException({required this.reason, this.message});

  final AppUpdateInstallFailure reason;
  final String? message;

  @override
  String toString() =>
      'AppUpdateInstallException(${reason.name}: ${message ?? ''})';
}

abstract interface class AppUpdatePlatform {
  Future<InstalledAppVersion> getAppVersion();
  Future<bool> canRequestPackageInstalls();
  Future<void> openUnknownSourcesSettings();
  Future<void> installApk({required String filePath, String? expectedSha256});
}

class MethodChannelAppUpdatePlatform implements AppUpdatePlatform {
  const MethodChannelAppUpdatePlatform({MethodChannel? channel})
    : _channel = channel ?? _defaultChannel;

  static const MethodChannel _defaultChannel = MethodChannel(
    'id.my.muzone.not_mobile/app_update',
  );

  final MethodChannel _channel;

  @override
  Future<InstalledAppVersion> getAppVersion() async {
    final raw = await _channel.invokeMapMethod<String, Object?>(
      'getAppVersion',
    );
    final versionName = raw?['versionName'];
    final versionCode = raw?['versionCode'];
    return InstalledAppVersion(
      versionName: versionName is String && versionName.isNotEmpty
          ? versionName
          : '0.0.0',
      versionCode: versionCode is num ? versionCode.toInt() : 0,
    );
  }

  @override
  Future<bool> canRequestPackageInstalls() async {
    final allowed = await _channel.invokeMethod<bool>(
      'canRequestPackageInstalls',
    );
    return allowed ?? false;
  }

  @override
  Future<void> openUnknownSourcesSettings() async {
    await _channel.invokeMethod<bool>('openUnknownSourcesSettings');
  }

  @override
  Future<void> installApk({
    required String filePath,
    String? expectedSha256,
  }) async {
    try {
      await _channel.invokeMethod<bool>('installApk', <String, Object?>{
        'filePath': filePath,
        'expectedSha256': expectedSha256,
      });
    } on PlatformException catch (error) {
      throw AppUpdateInstallException(
        reason: _mapInstallFailure(error.code),
        message: error.message,
      );
    }
  }

  AppUpdateInstallFailure _mapInstallFailure(String code) {
    return switch (code) {
      'INVALID_ARGS' => AppUpdateInstallFailure.invalidArgs,
      'INVALID_PATH' => AppUpdateInstallFailure.invalidPath,
      'FILE_NOT_FOUND' => AppUpdateInstallFailure.fileNotFound,
      'MISSING_CHECKSUM' => AppUpdateInstallFailure.missingChecksum,
      'CHECKSUM_MISMATCH' => AppUpdateInstallFailure.checksumMismatch,
      _ => AppUpdateInstallFailure.installFailed,
    };
  }
}
