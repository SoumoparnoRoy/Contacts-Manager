import 'dart:async';
import 'dart:convert';

import 'package:contacts_manager/data/local/app_database.dart';
import 'package:contacts_manager/data/local/contacts_local_data_source.dart';
import 'package:contacts_manager/data/remote/contacts_remote_data_source.dart';
import 'package:contacts_manager/data/remote/models/user_dto.dart';
import 'package:contacts_manager/data/repositories/contacts_repository_impl.dart';
import 'package:contacts_manager/domain/entities/contact.dart';
import 'package:contacts_manager/domain/entities/sync_status.dart';
import 'package:contacts_manager/domain/failure.dart';
import 'package:dio/dio.dart';
import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

class _MockRemote extends Mock implements ContactsRemoteDataSource {}

const _draft = ContactDraft(
  firstName: 'Ada',
  lastName: 'Lovelace',
  email: 'ada@example.com',
  phone: '+44 20 7946 0000',
);

UserDto _user(
  int id, {
  String firstName = 'Emily',
  String lastName = 'Johnson',
}) => UserDto(
  id: id,
  firstName: firstName,
  lastName: lastName,
  email: '${firstName.toLowerCase()}$id@x.dummyjson.com',
  phone: '+81 965-431-3024',
);

UsersPageDto _page(List<UserDto> users, {int skip = 0, int total = 208}) =>
    UsersPageDto(users: users, total: total, skip: skip, limit: users.length);

void main() {
  late AppDatabase db;
  late _MockRemote remote;
  late ContactsRepositoryImpl repo;

  setUpAll(() => registerFallbackValue(CancelToken()));

  setUp(() {
    db = AppDatabase(NativeDatabase.memory());
    remote = _MockRemote();
    repo = ContactsRepositoryImpl(remote, ContactsLocalDataSource(db));
  });

  tearDown(() => db.close());

  void serverReturns(UsersPageDto page) {
    when(
      () => remote.fetchPage(
        skip: any(named: 'skip'),
        limit: any(named: 'limit'),
      ),
    ).thenAnswer((_) async => page);
  }

  void serverFails(Failure failure) {
    when(
      () => remote.fetchPage(
        skip: any(named: 'skip'),
        limit: any(named: 'limit'),
      ),
    ).thenThrow(failure);
  }

  Future<List<SyncQueueEntry>> queue() => db.select(db.syncQueue).get();

  Future<ContactRow?> row(int id) =>
      (db.select(db.contacts)..where((c) => c.id.equals(id))).getSingleOrNull();

  group('loadPage', () {
    test('stores the page as synced and reports whether more remain', () async {
      serverReturns(_page([_user(1), _user(2)]));

      final hasMore = await repo.loadPage(skip: 0);

      final contacts = await repo.watchContacts().first;
      expect(contacts.map((c) => c.id), [1, 2]);
      expect(contacts.every((c) => c.syncStatus == SyncStatus.synced), isTrue);
      expect(hasMore, isTrue);
    });

    test('reports no more pages after the last one', () async {
      serverReturns(_page([_user(207), _user(208)], skip: 206));

      expect(await repo.loadPage(skip: 206), isFalse);
    });

    test('an empty page ends paging even if total says more', () async {
      serverReturns(_page([], skip: 100));

      expect(await repo.loadPage(skip: 100), isFalse);
    });

    test('offline: throws NetworkFailure and keeps what is stored', () async {
      serverReturns(_page([_user(1)]));
      await repo.loadPage(skip: 0);
      serverFails(const NetworkFailure());

      await expectLater(repo.loadPage(skip: 0), throwsA(isA<NetworkFailure>()));
      expect((await repo.watchContacts().first).single.id, 1);
    });

    test('a timeout surfaces as TimeoutFailure and stores nothing', () async {
      serverFails(const TimeoutFailure());

      await expectLater(repo.loadPage(skip: 0), throwsA(isA<TimeoutFailure>()));
      expect(await repo.watchContacts().first, isEmpty);
    });

    test('refresh keeps a local edit, before and after it syncs', () async {
      serverReturns(_page([_user(1)]));
      await repo.loadPage(skip: 0);
      await repo.updateContact(1, _draft);

      await repo.loadPage(skip: 0);
      expect((await row(1))!.firstName, 'Ada');

      // dummyjson never stores the edit, so a synced edit must survive too.
      await (db.update(db.contacts)..where((c) => c.id.equals(1))).write(
        const ContactsCompanion(syncStatus: Value(SyncStatus.synced)),
      );
      await repo.loadPage(skip: 0);
      expect((await row(1))!.firstName, 'Ada');
    });

    test('refresh keeps a failed row', () async {
      serverReturns(_page([_user(1)]));
      await repo.loadPage(skip: 0);
      await repo.updateContact(1, _draft);
      await (db.update(db.contacts)..where((c) => c.id.equals(1))).write(
        const ContactsCompanion(syncStatus: Value(SyncStatus.failed)),
      );

      await repo.loadPage(skip: 0);

      final stored = (await row(1))!;
      expect(stored.firstName, 'Ada');
      expect(stored.syncStatus, SyncStatus.failed);
    });

    test('refresh never brings back a deleted contact', () async {
      serverReturns(_page([_user(1), _user(2)]));
      await repo.loadPage(skip: 0);
      await repo.deleteContact(1);

      await repo.loadPage(skip: 0);

      expect((await repo.watchContacts().first).map((c) => c.id), [2]);
    });
  });

  group('writes save locally and queue, with no network call', () {
    test(
      'create gives a negative id, a pending row and a create entry',
      () async {
        final first = await repo.createContact(_draft);
        final second = await repo.createContact(_draft);

        expect([first, second], [-1, -2]);
        expect((await row(-1))!.syncStatus, SyncStatus.pending);
        final entries = await queue();
        expect(entries.map((e) => e.op), [SyncOp.create, SyncOp.create]);
        expect(jsonDecode(entries.first.payload!), {
          'firstName': 'Ada',
          'lastName': 'Lovelace',
          'email': 'ada@example.com',
          'phone': '+44 20 7946 0000',
        });
        verifyZeroInteractions(remote);
      },
    );

    test('a new id stays below tombstoned ones', () async {
      serverReturns(_page([_user(1)]));
      await repo.loadPage(skip: 0);
      final created = await repo.createContact(_draft);
      // Its create synced, then it was deleted: the tombstone keeps the id.
      await db.delete(db.syncQueue).go();
      await repo.deleteContact(created);

      expect(await repo.createContact(_draft), created - 1);
    });

    test('create then edit stays one create with the latest data', () async {
      final id = await repo.createContact(_draft);

      await repo.updateContact(id, _draft.copyWith(firstName: 'Grace'));

      final entry = (await queue()).single;
      expect(entry.op, SyncOp.create);
      expect(jsonDecode(entry.payload!)['firstName'], 'Grace');
    });

    test('create then delete leaves nothing to sync', () async {
      final id = await repo.createContact(_draft);

      await repo.deleteContact(id);

      expect(await row(id), isNull);
      expect(await queue(), isEmpty);
      verifyZeroInteractions(remote);
    });

    test('edit then delete becomes one delete', () async {
      serverReturns(_page([_user(1)]));
      await repo.loadPage(skip: 0);
      await repo.updateContact(1, _draft);

      await repo.deleteContact(1);

      final entry = (await queue()).single;
      expect(entry.op, SyncOp.delete);
      expect(entry.payload, isNull);
      expect((await row(1))!.isDeleted, isTrue);
      expect(await repo.watchContacts().first, isEmpty);
      expect(await repo.watchContact(1).first, isNull);
    });

    test('edit then edit becomes one update with the latest data', () async {
      serverReturns(_page([_user(1)]));
      await repo.loadPage(skip: 0);

      await repo.updateContact(1, _draft);
      await repo.updateContact(1, _draft.copyWith(email: 'new@example.com'));

      final entry = (await queue()).single;
      expect(entry.op, SyncOp.update);
      expect(jsonDecode(entry.payload!)['email'], 'new@example.com');
    });

    test('a new edit restarts the retries of a failing entry', () async {
      final id = await repo.createContact(_draft);
      await db
          .update(db.syncQueue)
          .write(
            const SyncQueueCompanion(
              attempts: Value(4),
              lastError: Value('timeout'),
            ),
          );

      await repo.updateContact(id, _draft);

      final entry = (await queue()).single;
      expect(entry.attempts, 0);
      expect(entry.lastError, isNull);
    });

    test('deleting twice queues one delete', () async {
      serverReturns(_page([_user(1)]));
      await repo.loadPage(skip: 0);

      await repo.deleteContact(1);
      await repo.deleteContact(1);

      expect((await queue()).single.op, SyncOp.delete);
    });

    test('editing a deleted contact throws NotFoundFailure', () async {
      serverReturns(_page([_user(1)]));
      await repo.loadPage(skip: 0);
      await repo.deleteContact(1);

      await expectLater(
        repo.updateContact(1, _draft),
        throwsA(isA<NotFoundFailure>()),
      );
    });
  });

  group('watchContacts', () {
    test(
      'sorts by first then last name, ignoring case, with non-letters last',
      () async {
        serverReturns(
          _page([
            _user(1, firstName: 'zoe', lastName: 'Bennett'),
            _user(2, firstName: 'Øyvind'),
            _user(3, firstName: 'Aaron', lastName: 'West'),
            _user(4, firstName: '1st floor'),
            _user(5, firstName: 'Aaron', lastName: 'Cook'),
            _user(6, firstName: 'Brooklyn'),
          ]),
        );
        await repo.loadPage(skip: 0);
        // A contact created here lands in its place, not at the top.
        final local = await repo.createContact(
          _draft.copyWith(firstName: 'Abigail'),
        );

        final contacts = await repo.watchContacts().first;

        expect(contacts.map((c) => c.id), [5, 3, local, 6, 1, 4, 2]);
      },
    );
  });

  group('search', () {
    test('filters stored contacts by name or email', () async {
      serverReturns(
        _page([
          _user(1, firstName: 'Emily'),
          _user(2, firstName: 'Michael'),
          _user(3, firstName: 'Sophia'),
        ]),
      );
      await repo.loadPage(skip: 0);

      Future<List<int>> ids(String query) async =>
          (await repo.watchContacts(query: query).first)
              .map((c) => c.id)
              .toList();

      expect(await ids('emily johnson'), [1]);
      expect(await ids('MICHAEL2@'), [2]);
      // LIKE wildcards in the query are matched literally.
      expect(await ids('%'), isEmpty);
    });

    test(
      'matches the email before the @ only, unless the query has one',
      () async {
        serverReturns(
          _page([
            _user(1, firstName: 'Emily'),
            _user(2, firstName: 'Michael', lastName: 'Brown'),
          ]),
        );
        await repo.loadPage(skip: 0);

        Future<List<int>> ids(String query) async =>
            (await repo.watchContacts(query: query).first)
                .map((c) => c.id)
                .toList();

        // Every address ends in x.dummyjson.com; "son" there must not match
        // Michael. Emily still matches, by her last name.
        expect(await ids('son'), [1]);
        expect(await ids('dummy'), isEmpty);
        expect(await ids('chael2'), [2]);
        // Someone typing an address gets the whole email searched.
        expect(await ids('michael2@x.dummy'), [2]);
      },
    );

    test('stores remote matches so they show up offline later', () async {
      when(
        () => remote.search(
          'sophia',
          limit: any(named: 'limit'),
          cancelToken: any(named: 'cancelToken'),
        ),
      ).thenAnswer((_) async => _page([_user(30, firstName: 'Sophia')]));

      await repo.searchRemote('sophia');

      final matches = await repo.watchContacts(query: 'sophia').first;
      expect(matches.single.id, 30);
    });

    test('a new search cancels the one still in flight', () async {
      final tokens = <CancelToken>[];
      final firstResponse = Completer<UsersPageDto>();
      when(
        () => remote.search(
          any(),
          limit: any(named: 'limit'),
          cancelToken: any(named: 'cancelToken'),
        ),
      ).thenAnswer((invocation) {
        tokens.add(invocation.namedArguments[#cancelToken] as CancelToken);
        return tokens.length == 1
            ? firstResponse.future
            : Future.value(_page([]));
      });

      final first = repo.searchRemote('em');
      await repo.searchRemote('emily');

      expect(tokens.first.isCancelled, isTrue);
      expect(tokens.last.isCancelled, isFalse);
      firstResponse.completeError(const CancelledFailure());
      await expectLater(first, throwsA(isA<CancelledFailure>()));
    });
  });
}
