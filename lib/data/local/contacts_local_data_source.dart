import 'dart:convert';
import 'dart:math' as math;

import 'package:contacts_manager/data/local/app_database.dart';
import 'package:contacts_manager/data/remote/models/user_dto.dart';
import 'package:contacts_manager/domain/entities/contact.dart';
import 'package:contacts_manager/domain/entities/sync_status.dart';
import 'package:contacts_manager/domain/failure.dart';
import 'package:drift/drift.dart';

/// Owns every write to the database. Each local change and its queue entry
/// are written in one transaction, so a crash can't leave one without the
/// other.
class ContactsLocalDataSource {
  ContactsLocalDataSource(this._db);

  final AppDatabase _db;

  Stream<List<ContactRow>> watchContacts(String query) {
    final select = _db.select(_db.contacts)..where((c) => c.isDeleted.not());
    final trimmed = query.trim();
    if (trimmed.isNotEmpty) {
      final pattern = '%${_escapeLike(trimmed)}%';
      // Server emails all end in the same domain, so matching it would turn
      // "son" or "json" into every contact. Only the part before the @ counts,
      // unless the query has an @ itself: then it's an address being typed.
      final emailPattern = trimmed.contains('@') ? pattern : '$pattern@%';
      select.where(
        (c) =>
            (c.firstName + const Constant(' ') + c.lastName).like(
              pattern,
              escapeChar: r'\',
            ) |
            c.email.like(emailPattern, escapeChar: r'\'),
      );
    }
    // A to Z by first then last name, so local creates land in their place.
    // Names not starting with an ASCII letter go last, as sectionLetter()'s "#".
    select.orderBy([
      (c) => OrderingTerm.desc(
        c.firstName.substr(1, 1).upper().isBetweenValues('A', 'Z'),
      ),
      (c) => OrderingTerm.asc(c.firstName.collate(Collate.noCase)),
      (c) => OrderingTerm.asc(c.lastName.collate(Collate.noCase)),
      (c) => OrderingTerm.asc(c.id),
    ]);
    return select.watch();
  }

  Stream<ContactRow?> watchContact(int id) => (_db.select(
    _db.contacts,
  )..where((c) => c.id.equals(id) & c.isDeleted.not())).watchSingleOrNull();

  /// Stores server rows, except over rows with local changes: pending, failed,
  /// edited here or deleted here.
  Future<void> upsertFromServer(List<UserDto> users) => _db.batch((batch) {
    for (final user in users) {
      batch.insert(
        _db.contacts,
        ContactsCompanion.insert(
          id: Value(user.id),
          firstName: user.firstName,
          lastName: user.lastName,
          email: user.email,
          phone: user.phone,
          image: Value(user.image),
          syncStatus: SyncStatus.synced,
        ),
        onConflict: DoUpdate<$ContactsTable, ContactRow>(
          (_) => ContactsCompanion(
            firstName: Value(user.firstName),
            lastName: Value(user.lastName),
            email: Value(user.email),
            phone: Value(user.phone),
            image: Value(user.image),
            updatedAt: Value(DateTime.now()),
          ),
          where: (old) =>
              old.syncStatus.equalsValue(SyncStatus.synced) &
              old.isDeleted.not() &
              old.editedLocally.not(),
        ),
      );
    }
  });

  Future<int> createContact(ContactDraft draft) => _db.transaction(() async {
    final minId = _db.contacts.id.min();
    final lowest = await (_db.selectOnly(
      _db.contacts,
    )..addColumns([minId])).map((row) => row.read(minId)).getSingle();
    // Tombstones count too, so an id the server may have seen is never reused.
    final id = math.min(lowest ?? 0, 0) - 1;

    await _db
        .into(_db.contacts)
        .insert(
          ContactsCompanion.insert(
            id: Value(id),
            firstName: draft.firstName,
            lastName: draft.lastName,
            email: draft.email,
            phone: draft.phone,
            syncStatus: SyncStatus.pending,
          ),
        );
    await _db
        .into(_db.syncQueue)
        .insert(
          SyncQueueCompanion.insert(
            contactId: id,
            op: SyncOp.create,
            payload: Value(_payload(draft)),
          ),
        );
    return id;
  });

  Future<void> updateContact(int id, ContactDraft draft) =>
      _db.transaction(() async {
        final updated =
            await (_db.update(
              _db.contacts,
            )..where((c) => c.id.equals(id) & c.isDeleted.not())).write(
              ContactsCompanion(
                firstName: Value(draft.firstName),
                lastName: Value(draft.lastName),
                email: Value(draft.email),
                phone: Value(draft.phone),
                syncStatus: const Value(SyncStatus.pending),
                editedLocally: const Value(true),
                updatedAt: Value(DateTime.now()),
              ),
            );
        if (updated == 0) throw const NotFoundFailure();

        final waiting = await _entryFor(id);
        if (waiting == null) {
          await _db
              .into(_db.syncQueue)
              .insert(
                SyncQueueCompanion.insert(
                  contactId: id,
                  op: SyncOp.update,
                  payload: Value(_payload(draft)),
                ),
              );
        } else {
          // A waiting create stays a create and a waiting update stays an
          // update; either way only the latest data needs to reach the server.
          await _restartEntry(
            waiting,
            SyncQueueCompanion(payload: Value(_payload(draft))),
          );
        }
      });

  Future<void> deleteContact(int id) => _db.transaction(() async {
    final waiting = await _entryFor(id);
    if (waiting?.op == SyncOp.create) {
      // The server never saw this contact, so there is nothing to tell it.
      await (_db.delete(
        _db.syncQueue,
      )..where((q) => q.id.equals(waiting!.id))).go();
      await (_db.delete(_db.contacts)..where((c) => c.id.equals(id))).go();
      return;
    }

    final tombstoned =
        await (_db.update(
          _db.contacts,
        )..where((c) => c.id.equals(id) & c.isDeleted.not())).write(
          ContactsCompanion(
            isDeleted: const Value(true),
            syncStatus: const Value(SyncStatus.pending),
            updatedAt: Value(DateTime.now()),
          ),
        );
    // Already deleted or never there: a second confirm tap changes nothing.
    if (tombstoned == 0) return;

    if (waiting == null) {
      await _db
          .into(_db.syncQueue)
          .insert(SyncQueueCompanion.insert(contactId: id, op: SyncOp.delete));
    } else {
      // A waiting update is pointless once the contact is going away.
      await _restartEntry(
        waiting,
        const SyncQueueCompanion(
          op: Value(SyncOp.delete),
          payload: Value(null),
        ),
      );
    }
  });

  // The sync engine's side of the queue. An entry at the engine's attempt
  // limit stays, so the change isn't lost, and waits for the user's retry.

  Future<List<SyncQueueEntry>> queueInOrder() => (_db.select(
    _db.syncQueue,
  )..orderBy([(q) => OrderingTerm.asc(q.id)])).get();

  Future<SyncQueueEntry?> queueEntry(int id) => (_db.select(
    _db.syncQueue,
  )..where((q) => q.id.equals(id))).getSingleOrNull();

  /// Fires after every write to the queue, the engine's own included.
  Stream<void> watchQueueWrites() =>
      _db.tableUpdates(TableUpdateQuery.onTable(_db.syncQueue));

  /// Marks [pushed] as delivered, unless the user changed the contact while
  /// it was on its way.
  Future<void> completeEntry(SyncQueueEntry pushed) =>
      _db.transaction(() async {
        final current = await queueEntry(pushed.id);
        // Deleted mid-push: a create's delete removes the row and the entry,
        // and nothing must bring either back.
        if (current == null) return;
        if (current.op != pushed.op || current.payload != pushed.payload) {
          // A newer change landed during the push and still has to go out.
          // After a create the server knows the contact, so it goes as an
          // update; any other merged entry already says what to send.
          if (pushed.op == SyncOp.create && current.op == SyncOp.create) {
            await (_db.update(_db.syncQueue)
                  ..where((q) => q.id.equals(current.id)))
                .write(const SyncQueueCompanion(op: Value(SyncOp.update)));
          }
          return;
        }
        await (_db.delete(
          _db.syncQueue,
        )..where((q) => q.id.equals(current.id))).go();
        await _setStatus(current.contactId, SyncStatus.synced);
      });

  /// Records a push that failed. With [retryAt] null the entry has given up
  /// and the contact shows as failed. False when nothing was written because
  /// the entry changed or went away during the push.
  Future<bool> recordFailure(
    SyncQueueEntry pushed, {
    required int attempts,
    required String error,
    required DateTime? retryAt,
  }) => _db.transaction(() async {
    final current = await queueEntry(pushed.id);
    // Changed during the push: the new content starts with fresh retries.
    if (current == null ||
        current.op != pushed.op ||
        current.payload != pushed.payload) {
      return false;
    }
    await (_db.update(
      _db.syncQueue,
    )..where((q) => q.id.equals(current.id))).write(
      SyncQueueCompanion(
        attempts: Value(attempts),
        lastError: Value(error),
        nextAttemptAt: Value(retryAt),
      ),
    );
    if (retryAt == null) await _setStatus(current.contactId, SyncStatus.failed);
    return true;
  });

  Future<void> retryFailed({int? contactId}) => _db.transaction(() async {
    final failed = _db.selectOnly(_db.contacts)
      ..addColumns([_db.contacts.id])
      ..where(
        _db.contacts.syncStatus.equalsValue(SyncStatus.failed) &
            (contactId == null
                ? const Constant(true)
                : _db.contacts.id.equals(contactId)),
      );
    final ids = await failed.map((row) => row.read(_db.contacts.id)!).get();
    if (ids.isEmpty) return;
    await (_db.update(
      _db.syncQueue,
    )..where((q) => q.contactId.isIn(ids))).write(
      const SyncQueueCompanion(
        attempts: Value(0),
        nextAttemptAt: Value(null),
        lastError: Value(null),
      ),
    );
    await (_db.update(_db.contacts)..where((c) => c.id.isIn(ids))).write(
      const ContactsCompanion(syncStatus: Value(SyncStatus.pending)),
    );
  });

  /// Contacts whose last change gave up, deleted ones included: their rows
  /// are hidden, so only this count can tell the user about them.
  Stream<int> watchFailedCount() {
    final count = _db.contacts.id.count();
    return (_db.selectOnly(_db.contacts)
          ..addColumns([count])
          ..where(_db.contacts.syncStatus.equalsValue(SyncStatus.failed)))
        .map((row) => row.read(count)!)
        .watchSingle();
  }

  Future<void> _setStatus(int contactId, SyncStatus status) =>
      (_db.update(_db.contacts)..where((c) => c.id.equals(contactId))).write(
        ContactsCompanion(syncStatus: Value(status)),
      );

  Future<SyncQueueEntry?> _entryFor(int contactId) => (_db.select(
    _db.syncQueue,
  )..where((q) => q.contactId.equals(contactId))).getSingleOrNull();

  /// Replaces a waiting entry's content in place, which keeps its place in
  /// the queue, and gives the new content a fresh set of retries.
  Future<void> _restartEntry(
    SyncQueueEntry entry,
    SyncQueueCompanion changes,
  ) => (_db.update(_db.syncQueue)..where((q) => q.id.equals(entry.id))).write(
    changes.copyWith(
      attempts: const Value(0),
      nextAttemptAt: const Value(null),
      lastError: const Value(null),
    ),
  );

  String _payload(ContactDraft draft) => jsonEncode({
    'firstName': draft.firstName,
    'lastName': draft.lastName,
    'email': draft.email,
    'phone': draft.phone,
  });

  static String _escapeLike(String input) => input
      .replaceAll(r'\', r'\\')
      .replaceAll('%', r'\%')
      .replaceAll('_', r'\_');
}
