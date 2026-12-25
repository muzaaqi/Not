import 'package:freezed_annotation/freezed_annotation.dart';

part 'sync_status.freezed.dart';

@freezed
sealed class SyncStatus with _$SyncStatus {
  const factory SyncStatus({
    @Default(false) bool isSyncing,
    @Default(true) bool isOnline,
    @Default(0) int pendingCount,
    @Default(0) int conflictCount,
    @Default(0) int failedCount,
    DateTime? lastSyncedAt,
    String? lastError,
  }) = _SyncStatus;
}
