import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:not_mobile/core/database/app_database.dart';
import 'package:sqlite3/sqlite3.dart' as sqlite;

void main() {
  test('migrates Drift database from schemaVersion 1 to 2 preserving rows with null color', () async {
    final tempDirectory = await Directory.systemTemp.createTemp(
      'not_drift_v1_v2_',
    );
    addTearDown(() async {
      if (await tempDirectory.exists()) {
        await tempDirectory.delete(recursive: true);
      }
    });
    final databaseFile = File('${tempDirectory.path}/not_offline.sqlite');

    final rawDatabase = sqlite.sqlite3.open(databaseFile.path);
    rawDatabase.execute('''
      CREATE TABLE local_projects (
        id TEXT NOT NULL PRIMARY KEY,
        name TEXT NOT NULL,
        icon TEXT,
        is_inbox INTEGER NOT NULL DEFAULT 0,
        pinned_at INTEGER,
        archived_at INTEGER,
        created_by TEXT NOT NULL,
        created_by_label TEXT,
        version INTEGER NOT NULL DEFAULT 1,
        created_at INTEGER NOT NULL,
        updated_at INTEGER NOT NULL,
        deleted_at INTEGER,
        sync_state TEXT NOT NULL DEFAULT 'synced'
      );
      CREATE TABLE local_tasks (
        id TEXT NOT NULL PRIMARY KEY,
        project_id TEXT NOT NULL,
        parent_id TEXT,
        title TEXT NOT NULL,
        status TEXT NOT NULL,
        description TEXT NOT NULL DEFAULT '',
        position INTEGER NOT NULL DEFAULT 1024,
        created_by TEXT NOT NULL,
        created_by_label TEXT,
        version INTEGER NOT NULL DEFAULT 1,
        created_at INTEGER NOT NULL,
        updated_at INTEGER NOT NULL,
        deleted_at INTEGER,
        sync_state TEXT NOT NULL DEFAULT 'synced'
      );
      CREATE TABLE local_notes (
        id TEXT NOT NULL PRIMARY KEY,
        project_id TEXT NOT NULL,
        title TEXT NOT NULL,
        body_preview TEXT NOT NULL DEFAULT '',
        body_markdown TEXT,
        pinned_at INTEGER,
        created_by TEXT NOT NULL,
        created_by_label TEXT,
        version INTEGER NOT NULL DEFAULT 1,
        created_at INTEGER NOT NULL,
        updated_at INTEGER NOT NULL,
        deleted_at INTEGER,
        sync_state TEXT NOT NULL DEFAULT 'synced'
      );
      CREATE TABLE local_task_note_links (
        id TEXT NOT NULL PRIMARY KEY,
        project_id TEXT NOT NULL,
        task_id TEXT NOT NULL,
        note_id TEXT NOT NULL,
        created_by TEXT NOT NULL,
        created_by_label TEXT,
        version INTEGER NOT NULL DEFAULT 1,
        created_at INTEGER NOT NULL,
        updated_at INTEGER NOT NULL,
        deleted_at INTEGER,
        sync_state TEXT NOT NULL DEFAULT 'synced'
      );
      CREATE TABLE outbox_operations (
        id INTEGER NOT NULL PRIMARY KEY AUTOINCREMENT,
        entity_type TEXT NOT NULL,
        entity_id TEXT NOT NULL,
        operation TEXT NOT NULL,
        payload_json TEXT NOT NULL,
        expected_version INTEGER,
        status TEXT NOT NULL DEFAULT 'pending',
        retry_count INTEGER NOT NULL DEFAULT 0,
        last_error TEXT,
        created_at INTEGER NOT NULL
      );
      PRAGMA user_version = 1;
    ''');
    final nowSeconds =
        DateTime.utc(2026, 12, 20).millisecondsSinceEpoch ~/ 1000;
    rawDatabase.execute(
      "INSERT INTO local_projects (id, name, created_by, created_at, updated_at) VALUES ('p1', 'General', 'human', $nowSeconds, $nowSeconds)",
    );
    rawDatabase.execute(
      "INSERT INTO local_tasks (id, project_id, title, status, created_by, created_at, updated_at) VALUES ('t1', 'p1', 'Task 1', 'todo', 'human', $nowSeconds, $nowSeconds)",
    );
    rawDatabase.execute(
      "INSERT INTO local_notes (id, project_id, title, created_by, created_at, updated_at) VALUES ('n1', 'p1', 'Note 1', 'human', $nowSeconds, $nowSeconds)",
    );
    rawDatabase.close();

    final db = AppDatabase(NativeDatabase(databaseFile));
    addTearDown(db.close);

    expect(db.schemaVersion, 2);

    final project = await db.getProjectById('p1');
    final task = await db.getTaskById('t1');
    final note = await db.getNoteById('n1');

    expect(project, isNotNull);
    expect(project!.color, isNull);
    expect(task, isNotNull);
    expect(task!.color, isNull);
    expect(note, isNotNull);
    expect(note!.color, isNull);

    await db.upsertProject(
      id: project.id,
      name: project.name,
      icon: project.icon,
      color: 'lavender',
      isInbox: project.isInbox,
      pinnedAt: project.pinnedAt,
      archivedAt: project.archivedAt,
      createdBy: project.createdBy,
      createdByLabel: project.createdByLabel,
      version: project.version,
      createdAt: project.createdAt,
      updatedAt: project.updatedAt,
    );
    expect((await db.getProjectById('p1'))!.color, 'lavender');
  });
}
