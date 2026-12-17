import 'package:contacts_manager/data/local/app_database.dart';
import 'package:contacts_manager/data/local/contacts_local_data_source.dart';
import 'package:contacts_manager/data/providers.dart';
import 'package:contacts_manager/data/remote/contacts_remote_data_source.dart';
import 'package:contacts_manager/data/remote/models/user_dto.dart';
import 'package:contacts_manager/data/repositories/contacts_repository_impl.dart';
import 'package:contacts_manager/domain/entities/contact.dart';
import 'package:contacts_manager/domain/failure.dart';
import 'package:contacts_manager/presentation/app.dart';
import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

class _MockRemote extends Mock implements ContactsRemoteDataSource {}

// From the ⋮ menu to the database, with the server unreachable throughout.
void main() {
  late AppDatabase db;
  late _MockRemote remote;
  late ContactsRepositoryImpl repo;

  setUp(() async {
    // Streams close at once instead of on a zero timer, which a widget test
    // would report as still pending once the app is gone.
    db = AppDatabase(
      DatabaseConnection(
        NativeDatabase.memory(),
        closeStreamsSynchronously: true,
      ),
    );
    remote = _MockRemote();
    repo = ContactsRepositoryImpl(remote, ContactsLocalDataSource(db));

    when(
      () => remote.fetchPage(
        skip: any(named: 'skip'),
        limit: any(named: 'limit'),
      ),
    ).thenAnswer(
      (_) async => const UsersPageDto(
        users: [
          UserDto(
            id: 1,
            firstName: 'Emily',
            lastName: 'Johnson',
            email: 'emily.johnson@x.dummyjson.com',
            phone: '+81 965-431-3024',
          ),
        ],
        total: 1,
        skip: 0,
        limit: 20,
      ),
    );
    await repo.loadPage(skip: 0);

    when(
      () => remote.fetchPage(
        skip: any(named: 'skip'),
        limit: any(named: 'limit'),
      ),
    ).thenThrow(const NetworkFailure());
  });

  tearDown(() => db.close());

  Future<List<SyncQueueEntry>> queue() => db.select(db.syncQueue).get();

  Future<ContactRow?> row(int id) =>
      (db.select(db.contacts)..where((c) => c.id.equals(id))).getSingleOrNull();

  Future<void> openDetail(WidgetTester tester, String name) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          appDatabaseProvider.overrideWithValue(db),
          contactsRemoteDataSourceProvider.overrideWithValue(remote),
        ],
        child: const ContactsApp(),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text(name));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('More options'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete'));
    await tester.pumpAndSettle();
    expect(find.text('Delete contact?'), findsOneWidget);
  }

  Future<void> confirm(WidgetTester tester) async {
    await tester.tap(find.widgetWithText(TextButton, 'Delete'));
    await tester.pumpAndSettle();
  }

  testWidgets('deleting a synced contact tombstones it and queues a delete', (
    tester,
  ) async {
    await openDetail(tester, 'Emily Johnson');

    await confirm(tester);

    expect(find.text('Delete contact?'), findsNothing);
    expect(find.text('Emily Johnson'), findsNothing);
    expect(find.text('Create new contact'), findsOneWidget);
    await tester.runAsync(() async {
      expect((await row(1))!.isDeleted, isTrue);
      final entry = (await queue()).single;
      expect((entry.contactId, entry.op), (1, SyncOp.delete));
    });
  });

  testWidgets('deleting a contact created offline leaves nothing to sync', (
    tester,
  ) async {
    final id = await tester.runAsync(
      () => repo.createContact(
        const ContactDraft(
          firstName: 'Ada',
          lastName: 'Lovelace',
          email: '',
          phone: '+44 20 7946 0000',
        ),
      ),
    );
    await openDetail(tester, 'Ada Lovelace');

    await confirm(tester);

    expect(find.text('Ada Lovelace'), findsNothing);
    expect(find.text('Emily Johnson'), findsOneWidget);
    await tester.runAsync(() async {
      expect(await row(id!), isNull);
      expect(await queue(), isEmpty);
    });
  });

  testWidgets('Cancel keeps the contact and queues nothing', (tester) async {
    await openDetail(tester, 'Emily Johnson');

    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();

    expect(find.text('Delete contact?'), findsNothing);
    expect(find.text('Emily Johnson'), findsOneWidget);
    expect(find.text('Contact info'), findsOneWidget);
    await tester.runAsync(() async {
      expect((await row(1))!.isDeleted, isFalse);
      expect(await queue(), isEmpty);
    });
  });
}
