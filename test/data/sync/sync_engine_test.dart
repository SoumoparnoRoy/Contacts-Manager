import 'dart:async';

import 'package:contacts_manager/data/local/app_database.dart';
import 'package:contacts_manager/data/local/contacts_local_data_source.dart';
import 'package:contacts_manager/data/remote/contacts_remote_data_source.dart';
import 'package:contacts_manager/data/remote/models/user_dto.dart';
import 'package:contacts_manager/data/sync/sync_engine.dart';
import 'package:contacts_manager/domain/entities/contact.dart';
import 'package:contacts_manager/domain/entities/sync_status.dart';
import 'package:contacts_manager/domain/failure.dart';
import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import '../../helpers/sync_fakes.dart';

class _MockRemote extends Mock implements ContactsRemoteDataSource {}

const _ada = ContactDraft(
  firstName: 'Ada',
  lastName: 'Lovelace',
  email: 'ada@example.com',
  phone: '+44 20 7946 0000',
);

void main() {
  late AppDatabase db;
  late ContactsLocalDataSource local;
  late _MockRemote remote;
  late FakeNetworkStatus network;
  late DateTime now;
  late SyncEngine engine;

  setUpAll(() {
    registerFallbackValue(<String, Object?>{});
    registerFallbackValue(
      SyncQueueEntry(
        id: 0,
        contactId: 0,
        op: SyncOp.delete,
        attempts: 0,
        createdAt: DateTime(2026),
      ),
    );
  });

  setUp(() async {
    db = AppDatabase(
      DatabaseConnection(
        NativeDatabase.memory(),
        closeStreamsSynchronously: true,
      ),
    );
    local = ContactsLocalDataSource(db);
    remote = _MockRemote();
    network = FakeNetworkStatus(online: true);
    now = DateTime(2026, 12, 19, 10);
    engine = SyncEngine(
      local: local,
      remote: remote,
      network: network,
      now: () => now,
      random: TopRandom(),
    );
    when(() => remote.createUser(any())).thenAnswer((_) async {});
    when(() => remote.updateUser(any(), any())).thenAnswer((_) async {});
    when(() => remote.deleteUser(any())).thenAnswer((_) async {});

    // Two server contacts, as a refresh stores them.
    await local.upsertFromServer(const [
      UserDto(id: 1, firstName: 'Emily', lastName: 'Johnson'),
      UserDto(id: 2, firstName: 'Michael', lastName: 'Williams'),
    ]);
  });

  tearDown(() async {
    await engine.dispose();
    await db.close();
  });

  Future<List<SyncQueueEntry>> queue() =>
      (db.select(db.syncQueue)..orderBy([(q) => OrderingTerm.asc(q.id)])).get();

  Future<ContactRow?> row(int id) =>
      (db.select(db.contacts)..where((c) => c.id.equals(id))).getSingleOrNull();

  Future<SyncStatus?> status(int id) async => (await row(id))?.syncStatus;

  /// Runs passes the way the engine would, by starting it, without waiting
  /// for stream events: each test drives [SyncEngine.sync] itself.
  Future<void> sync() async {
    engine.start();
    await pumpEventQueue();
    await engine.sync();
  }

  group('a pass', () {
    test('sends every change in queue order and marks each synced', () async {
      await local.updateContact(2, _ada);
      final created = await local.createContact(_ada);
      await local.deleteContact(1);

      await sync();

      verifyInOrder([
        () => remote.updateUser(2, any()),
        () => remote.createUser(any()),
        () => remote.deleteUser(1),
      ]);
      expect(await queue(), isEmpty);
      expect(await status(2), SyncStatus.synced);
      expect(await status(created), SyncStatus.synced);
      // The tombstone stays so a refresh can't bring the contact back.
      expect((await row(1))!.isDeleted, isTrue);
      expect(await status(1), SyncStatus.synced);
    });

    test('sends the stored fields as the body', () async {
      await local.createContact(_ada);

      await sync();

      final body =
          verify(() => remote.createUser(captureAny())).captured.single
              as Map<String, Object?>;
      expect(body, {
        'firstName': 'Ada',
        'lastName': 'Lovelace',
        'email': 'ada@example.com',
        'phone': '+44 20 7946 0000',
      });
    });
  });

  group('offline', () {
    test(
      'a request that cannot connect stops the pass and costs no retry',
      () async {
        await local.updateContact(1, _ada);
        await local.updateContact(2, _ada);
        when(() => remote.updateUser(1, any()))
            .thenThrow(const NetworkFailure());

        await sync();

        verify(() => remote.updateUser(1, any()));
        verifyNever(() => remote.updateUser(2, any()));
        final entries = await queue();
        expect(entries, hasLength(2));
        expect(entries.map((e) => e.attempts), [0, 0]);
        expect(await status(1), SyncStatus.pending);
      },
    );

    test('a timeout counts as offline too', () async {
      await local.updateContact(1, _ada);
      when(() => remote.updateUser(1, any())).thenThrow(const TimeoutFailure());

      await sync();

      expect((await queue()).single.attempts, 0);
      expect(await status(1), SyncStatus.pending);
    });

    test('the connection dropping mid-sync keeps what already went', () async {
      await local.updateContact(1, _ada);
      await local.updateContact(2, _ada);
      final created = await local.createContact(_ada);
      when(() => remote.updateUser(2, any())).thenThrow(const NetworkFailure());

      await sync();

      expect(await status(1), SyncStatus.synced);
      expect(await status(2), SyncStatus.pending);
      expect(await status(created), SyncStatus.pending);
      verifyNever(() => remote.createUser(any()));
      expect((await queue()).map((e) => e.contactId), [2, created]);
    });

    test('nothing is sent while the device reports no network', () async {
      network = FakeNetworkStatus();
      engine = SyncEngine(local: local, remote: remote, network: network);
      await local.updateContact(1, _ada);

      await sync();

      verifyNever(() => remote.updateUser(any(), any()));
    });
  });

  group('server errors', () {
    test('retry with a doubling delay, then give up as failed', () async {
      await local.updateContact(1, _ada);
      when(() => remote.updateUser(1, any()))
          .thenThrow(const ServerFailure(503));

      await sync();
      var entry = (await queue()).single;
      expect(entry.attempts, 1);
      expect(entry.lastError, 'server error (503)');
      expect(entry.nextAttemptAt, now.add(const Duration(seconds: 2)));
      expect(await status(1), SyncStatus.pending);

      // Not due yet: nothing is sent.
      now = now.add(const Duration(seconds: 1));
      await engine.sync();
      verify(() => remote.updateUser(1, any())).called(1);

      for (final (wait, attempts) in [(2, 2), (4, 3), (8, 4)]) {
        now = (await queue()).single.nextAttemptAt!;
        await engine.sync();
        entry = (await queue()).single;
        expect(entry.attempts, attempts);
        expect(entry.nextAttemptAt, now.add(Duration(seconds: wait * 2)));
      }

      now = entry.nextAttemptAt!;
      await engine.sync();
      entry = (await queue()).single;
      expect(entry.attempts, SyncEngine.maxAttempts);
      expect(entry.nextAttemptAt, isNull);
      expect(await status(1), SyncStatus.failed);
      expect(await local.watchFailedCount().first, 1);

      // A failed change waits for the user, however long it has been.
      now = now.add(const Duration(days: 1));
      await engine.sync();
      verify(() => remote.updateUser(1, any())).called(4);
    });

    test('the user retrying a failed change sends it again', () async {
      await local.updateContact(1, _ada);
      when(() => remote.updateUser(1, any()))
          .thenThrow(const ServerFailure(500));
      await sync();
      for (var i = 1; i < SyncEngine.maxAttempts; i++) {
        now = (await queue()).single.nextAttemptAt!;
        await engine.sync();
      }
      expect(await status(1), SyncStatus.failed);

      when(() => remote.updateUser(1, any())).thenAnswer((_) async {});
      await local.retryFailed(contactId: 1);
      expect(await status(1), SyncStatus.pending);
      expect((await queue()).single.attempts, 0);
      await engine.sync();

      expect(await queue(), isEmpty);
      expect(await status(1), SyncStatus.synced);
      expect(await local.watchFailedCount().first, 0);
    });

    test('a request the server rejects fails at once', () async {
      await local.updateContact(1, _ada);
      when(() => remote.updateUser(1, any()))
          .thenThrow(const ServerFailure(400));

      await sync();

      expect((await queue()).single.lastError, 'rejected (400)');
      expect(await status(1), SyncStatus.failed);
    });

    test('a retry time between seconds is never read back early', () async {
      // Stored as is, 10:00:02.600 would read back as 10:00:02, and a pass
      // at 10:00:02.300 would retry early.
      now = now.add(const Duration(milliseconds: 600));
      await local.updateContact(1, _ada);
      when(() => remote.updateUser(1, any()))
          .thenThrow(const ServerFailure(503));
      await sync();

      final due = (await queue()).single.nextAttemptAt!;
      expect(due, DateTime(2026, 12, 19, 10, 0, 3));

      now = DateTime(2026, 12, 19, 10, 0, 2, 300);
      await engine.sync();
      verify(() => remote.updateUser(1, any())).called(1);
    });

    test('an entry backing off does not hold up the ones after it', () async {
      await local.updateContact(1, _ada);
      await local.updateContact(2, _ada);
      when(() => remote.updateUser(1, any()))
          .thenThrow(const ServerFailure(503));

      await sync();
      await engine.sync();

      verify(() => remote.updateUser(1, any())).called(1);
      verify(() => remote.updateUser(2, any())).called(1);
      expect(await status(2), SyncStatus.synced);
    });
  });

  group('404', () {
    test('on a contact created here counts as synced', () async {
      final created = await local.createContact(_ada);
      await sync();
      await local.updateContact(created, _ada.copyWith(lastName: 'King'));
      when(() => remote.updateUser(created, any()))
          .thenThrow(const NotFoundFailure());

      await engine.sync();

      expect(await queue(), isEmpty);
      expect(await status(created), SyncStatus.synced);
    });

    test('on deleting a server contact counts as synced', () async {
      await local.deleteContact(1);
      when(() => remote.deleteUser(1)).thenThrow(const NotFoundFailure());

      await sync();

      expect(await queue(), isEmpty);
      expect(await status(1), SyncStatus.synced);
    });

    test('on updating a server contact fails with no retry', () async {
      await local.updateContact(1, _ada);
      when(() => remote.updateUser(1, any()))
          .thenThrow(const NotFoundFailure());

      await sync();
      now = now.add(const Duration(hours: 1));
      await engine.sync();

      verify(() => remote.updateUser(1, any())).called(1);
      expect((await queue()).single.lastError, 'not found');
      expect(await status(1), SyncStatus.failed);
    });
  });

  group('a change landing mid-push', () {
    // The create is held on its way; the user acts; then the server answers.
    Future<void> holdCreate(Future<void> Function() meanwhile) async {
      final answer = Completer<void>();
      when(() => remote.createUser(any())).thenAnswer((_) => answer.future);
      engine.start();
      await pumpEventQueue();
      verify(() => remote.createUser(any())).called(1);
      await meanwhile();
      answer.complete();
      await engine.sync();
    }

    test('a delete during a create leaves nothing behind', () async {
      final created = await local.createContact(_ada);

      await holdCreate(() => local.deleteContact(created));

      expect(await row(created), isNull);
      expect(await queue(), isEmpty);
      verifyNever(() => remote.deleteUser(any()));
    });

    test('an edit during a create goes out next as an update', () async {
      final created = await local.createContact(_ada);

      await holdCreate(
        () => local.updateContact(created, _ada.copyWith(lastName: 'King')),
      );

      final body =
          verify(() => remote.updateUser(created, captureAny())).captured.single
              as Map<String, Object?>;
      expect(body['lastName'], 'King');
      verifyNoMoreInteractions(remote);
      expect(await queue(), isEmpty);
      expect(await status(created), SyncStatus.synced);
    });
  });
}
