import 'package:flutter/foundation.dart';

@immutable
class SemVer implements Comparable<SemVer> {
  const SemVer({
    required this.major,
    required this.minor,
    required this.patch,
    this.prerelease = const <String>[],
  });

  final int major;
  final int minor;
  final int patch;
  final List<String> prerelease;

  static final RegExp _pattern = RegExp(
    r'^v?(\d+)\.(\d+)\.(\d+)(?:-([0-9A-Za-z.-]+))?(?:\+[0-9A-Za-z.-]+)?$',
  );

  static SemVer? tryParse(String raw) {
    final match = _pattern.firstMatch(raw.trim());
    if (match == null) {
      return null;
    }
    final major = int.tryParse(match.group(1) ?? '');
    final minor = int.tryParse(match.group(2) ?? '');
    final patch = int.tryParse(match.group(3) ?? '');
    if (major == null || minor == null || patch == null) {
      return null;
    }
    final rawPre = match.group(4);
    final prerelease = rawPre == null || rawPre.isEmpty
        ? const <String>[]
        : rawPre.split('.');
    return SemVer(
      major: major,
      minor: minor,
      patch: patch,
      prerelease: prerelease,
    );
  }

  @override
  int compareTo(SemVer other) {
    if (major != other.major) {
      return major.compareTo(other.major);
    }
    if (minor != other.minor) {
      return minor.compareTo(other.minor);
    }
    if (patch != other.patch) {
      return patch.compareTo(other.patch);
    }
    if (prerelease.isEmpty && other.prerelease.isEmpty) {
      return 0;
    }
    if (prerelease.isEmpty) {
      return 1;
    }
    if (other.prerelease.isEmpty) {
      return -1;
    }
    final minLength = prerelease.length < other.prerelease.length
        ? prerelease.length
        : other.prerelease.length;
    for (var index = 0; index < minLength; index += 1) {
      final left = prerelease[index];
      final right = other.prerelease[index];
      if (left == right) {
        continue;
      }
      final leftNumber = int.tryParse(left);
      final rightNumber = int.tryParse(right);
      if (leftNumber != null && rightNumber != null) {
        return leftNumber.compareTo(rightNumber);
      }
      if (leftNumber != null) {
        return -1;
      }
      if (rightNumber != null) {
        return 1;
      }
      return left.compareTo(right);
    }
    return prerelease.length.compareTo(other.prerelease.length);
  }

  @override
  String toString() {
    final base = '$major.$minor.$patch';
    if (prerelease.isEmpty) {
      return base;
    }
    return '$base-${prerelease.join('.')}';
  }
}

@immutable
class AppReleaseInfo {
  const AppReleaseInfo({
    required this.tagName,
    required this.version,
    required this.name,
    required this.notes,
    required this.downloadUrl,
    required this.isPrerelease,
    this.sha256,
    this.sizeBytes,
    this.publishedAt,
  });

  final String tagName;
  final SemVer version;
  final String name;
  final String notes;
  final String downloadUrl;
  final String? sha256;
  final int? sizeBytes;
  final bool isPrerelease;
  final DateTime? publishedAt;
}

enum AppUpdatePhase {
  idle,
  checking,
  upToDate,
  available,
  downloading,
  permissionRequired,
  installing,
  error,
}

@immutable
class AppUpdateState {
  const AppUpdateState({
    this.phase = AppUpdatePhase.idle,
    this.currentVersion = '0.0.0',
    this.includePrereleases = false,
    this.availableRelease,
    this.downloadProgress,
    this.errorMessage,
  });

  final AppUpdatePhase phase;
  final String currentVersion;
  final bool includePrereleases;
  final AppReleaseInfo? availableRelease;
  final double? downloadProgress;
  final String? errorMessage;

  AppUpdateState copyWith({
    AppUpdatePhase? phase,
    String? currentVersion,
    bool? includePrereleases,
    AppReleaseInfo? availableRelease,
    bool clearAvailableRelease = false,
    double? downloadProgress,
    bool clearDownloadProgress = false,
    String? errorMessage,
    bool clearErrorMessage = false,
  }) {
    return AppUpdateState(
      phase: phase ?? this.phase,
      currentVersion: currentVersion ?? this.currentVersion,
      includePrereleases: includePrereleases ?? this.includePrereleases,
      availableRelease: clearAvailableRelease
          ? null
          : (availableRelease ?? this.availableRelease),
      downloadProgress: clearDownloadProgress
          ? null
          : (downloadProgress ?? this.downloadProgress),
      errorMessage: clearErrorMessage
          ? null
          : (errorMessage ?? this.errorMessage),
    );
  }
}
