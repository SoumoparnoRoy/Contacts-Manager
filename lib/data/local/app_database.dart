import 'package:contacts_manager/domain/entities/sync_status.dart';
import 'package:drift/drift.dart';

part 'app_database.g.dart';

enum SyncOp { create, update, delete }

@DataClassName('ContactRow')
class Contacts extends Table {
  // Server ids for API contacts, negative ids for ones created here.
  IntColumn get id => integer()();
  TextColumn get firstName => text()();
  TextColumn get lastName => text()();
  TextColumn get email => text()();
  TextColumn get phone => text()();
  TextColumn get image => text().withDefault(const Constant(''))();
  TextColumn get syncStatus => textEnum<SyncStatus>()();

  // The tombstone. It stays after the delete syncs, because dummyjson never
  // deletes anything and a refresh would otherwise bring the contact back.
  BoolColumn get isDeleted => boolean().withDefault(const Constant(false))();

  // Set by a local edit, for the same reason: dummyjson never stores the edit,
  // so a refresh must not put the old server values back.
  BoolColumn get editedLocally =>
      boolean().withDefault(const Constant(false))();

  DateTimeColumn get updatedAt => dateTime().clientDefault(DateTime.now)();

  @override
  Set<Column> get primaryKey => {id};
}

/// Changes waiting to reach the server, flushed in [id] order. There is at
/// most one entry per contact: a new change merges into the waiting one.
@DataClassName('SyncQueueEntry')
class SyncQueue extends Table {
  IntColumn get id => integer().autoIncrement()();
  IntColumn get contactId => integer().unique()();
  TextColumn get op => textEnum<SyncOp>()();

  /// JSON body for create and update; null for delete.
  TextColumn get payload => text().nullable()();

  IntColumn get attempts => integer().withDefault(const Constant(0))();

  /// When the entry may be retried; null means now.
  DateTimeColumn get nextAttemptAt => dateTime().nullable()();
  TextColumn get lastError => text().nullable()();
  DateTimeColumn get createdAt => dateTime().clientDefault(DateTime.now)();
}

@DriftDatabase(tables: [Contacts, SyncQueue])
class AppDatabase extends _$AppDatabase {
  AppDatabase(super.executor);

  @override
  int get schemaVersion => 1;
}
