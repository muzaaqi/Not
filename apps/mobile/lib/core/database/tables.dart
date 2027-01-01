import 'package:drift/drift.dart';

enum SyncState { synced, pending, conflict }

enum OutboxStatus { pending, failed, conflict }

class LocalProjects extends Table {
  TextColumn get id => text()();
  TextColumn get name => text()();
  TextColumn get icon => text().nullable()();
  TextColumn get color => text().nullable()();
  BoolColumn get isInbox => boolean().withDefault(const Constant(false))();
  DateTimeColumn get pinnedAt => dateTime().nullable()();
  DateTimeColumn get archivedAt => dateTime().nullable()();
  TextColumn get createdBy => text()();
  TextColumn get createdByLabel => text().nullable()();
  IntColumn get version => integer().withDefault(const Constant(1))();
  DateTimeColumn get createdAt => dateTime()();
  DateTimeColumn get updatedAt => dateTime()();
  DateTimeColumn get deletedAt => dateTime().nullable()();
  TextColumn get syncState => text().withDefault(const Constant('synced'))();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

class LocalTasks extends Table {
  TextColumn get id => text()();
  TextColumn get projectId => text()();
  TextColumn get parentId => text().nullable()();
  TextColumn get title => text()();
  TextColumn get status => text()();
  TextColumn get description => text().withDefault(const Constant(''))();
  TextColumn get color => text().nullable()();
  IntColumn get position => integer().withDefault(const Constant(1024))();
  TextColumn get createdBy => text()();
  TextColumn get createdByLabel => text().nullable()();
  IntColumn get version => integer().withDefault(const Constant(1))();
  DateTimeColumn get createdAt => dateTime()();
  DateTimeColumn get updatedAt => dateTime()();
  DateTimeColumn get deletedAt => dateTime().nullable()();
  TextColumn get syncState => text().withDefault(const Constant('synced'))();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

class LocalNotes extends Table {
  TextColumn get id => text()();
  TextColumn get projectId => text()();
  TextColumn get title => text()();
  TextColumn get bodyPreview => text().withDefault(const Constant(''))();
  TextColumn get bodyMarkdown => text().nullable()();
  TextColumn get color => text().nullable()();
  DateTimeColumn get pinnedAt => dateTime().nullable()();
  BoolColumn get isContext => boolean().withDefault(const Constant(false))();
  TextColumn get createdBy => text()();
  TextColumn get createdByLabel => text().nullable()();
  IntColumn get version => integer().withDefault(const Constant(1))();
  DateTimeColumn get createdAt => dateTime()();
  DateTimeColumn get updatedAt => dateTime()();
  DateTimeColumn get deletedAt => dateTime().nullable()();
  TextColumn get syncState => text().withDefault(const Constant('synced'))();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

class LocalTaskNoteLinks extends Table {
  TextColumn get id => text()();
  TextColumn get projectId => text()();
  TextColumn get taskId => text()();
  TextColumn get noteId => text()();
  TextColumn get createdBy => text()();
  TextColumn get createdByLabel => text().nullable()();
  IntColumn get version => integer().withDefault(const Constant(1))();
  DateTimeColumn get createdAt => dateTime()();
  DateTimeColumn get updatedAt => dateTime()();
  DateTimeColumn get deletedAt => dateTime().nullable()();
  TextColumn get syncState => text().withDefault(const Constant('synced'))();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

class OutboxOperations extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get entityType => text()();
  TextColumn get entityId => text()();
  TextColumn get operation => text()();
  TextColumn get payloadJson => text()();
  IntColumn get expectedVersion => integer().nullable()();
  TextColumn get status => text().withDefault(const Constant('pending'))();
  IntColumn get retryCount => integer().withDefault(const Constant(0))();
  TextColumn get lastError => text().nullable()();
  DateTimeColumn get createdAt => dateTime()();
}
