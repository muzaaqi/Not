import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';

enum RecentEntityType { project, task, note }

class RecentItem {
  const RecentItem({
    required this.type,
    required this.id,
    this.projectId,
    required this.title,
    required this.openedAt,
  });

  final RecentEntityType type;
  final String id;
  final String? projectId;
  final String title;
  final DateTime openedAt;

  Map<String, dynamic> toJson() {
    return {
      'type': type.name,
      'id': id,
      'project_id': projectId,
      'title': title,
      'opened_at': openedAt.toUtc().toIso8601String(),
    };
  }

  static RecentItem? fromJson(Map<String, dynamic> json) {
    final typeName = json['type'] as String?;
    final id = json['id'] as String?;
    final title = json['title'] as String?;
    final openedAtRaw = json['opened_at'] as String?;
    if (typeName == null ||
        id == null ||
        title == null ||
        openedAtRaw == null) {
      return null;
    }
    RecentEntityType? type;
    for (final candidate in RecentEntityType.values) {
      if (candidate.name == typeName) {
        type = candidate;
        break;
      }
    }
    final openedAt = DateTime.tryParse(openedAtRaw);
    if (type == null || openedAt == null) {
      return null;
    }
    return RecentItem(
      type: type,
      id: id,
      projectId: json['project_id'] as String?,
      title: title,
      openedAt: openedAt.toUtc(),
    );
  }
}

class RecentItemsStore {
  RecentItemsStore({FlutterSecureStorage? storage, this.maxEntries = 15})
    : _storage =
          storage ??
          const FlutterSecureStorage(
            aOptions: AndroidOptions(resetOnError: true),
          );

  static const String _storageKey = 'not_recent_items_v1';

  final FlutterSecureStorage _storage;
  final int maxEntries;

  Future<List<RecentItem>> load() async {
    try {
      final raw = await _storage.read(key: _storageKey);
      if (raw == null || raw.isEmpty) {
        return const <RecentItem>[];
      }
      final decoded = jsonDecode(raw);
      if (decoded is! List) {
        return const <RecentItem>[];
      }
      final items = <RecentItem>[];
      for (final entry in decoded) {
        if (entry is Map<String, dynamic>) {
          final item = RecentItem.fromJson(entry);
          if (item != null) {
            items.add(item);
          }
        }
      }
      return items;
    } on Object {
      return const <RecentItem>[];
    }
  }

  Future<List<RecentItem>> record(RecentItem item) async {
    final current = await load();
    final updated = <RecentItem>[
      item,
      ...current.where(
        (existing) => !(existing.type == item.type && existing.id == item.id),
      ),
    ];
    final capped = updated.length > maxEntries
        ? updated.sublist(0, maxEntries)
        : updated;
    try {
      await _storage.write(
        key: _storageKey,
        value: jsonEncode(capped.map((entry) => entry.toJson()).toList()),
      );
    } on Object {
      return capped;
    }
    return capped;
  }

  Future<void> clear() async {
    try {
      await _storage.delete(key: _storageKey);
    } on Object {
      return;
    }
  }
}
