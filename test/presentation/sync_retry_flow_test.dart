import 'package:contacts_manager/data/local/app_database.dart';
import 'package:contacts_manager/data/local/contacts_local_data_source.dart';
import 'package:contacts_manager/data/providers.dart';
import 'package:contacts_manager/data/remote/contacts_remote_data_source.dart';
import 'package:contacts_manager/data/remote/models/user_dto.dart';
import 'package:contacts_manager/data/sync/sync_engine.dart';
import 'package:contacts_manager/domain/entities/contact.dart';
import 'package:contacts_manager/domain/entities/sync_status.dart';
import 'package:contacts_manager/domain/failure.dart';
import 'package:contacts_manager/presentation/app.dart';
import 'package:contacts_manager/presentation/contacts_list/failed_sync_banner.dart';
import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import '../helpers/sync_fakes.dart';

class _MockRemote extends Mock implements ContactsRemoteDataSource {}

const _edit = ContactDraft(
  firstName: 'Emily',
  lastName: 'Johnson-Hart',
  email: 'emily@example.com',
  phone: '+81 965-431-3024',
);

// The retry controls through the real repository and an in-memory database.
// The device is offline, so the engine sends nothing and each test sees the
// changes go back to waiting.
void main() {
  late AppDatabase db;
  late ContactsLocalDataSource local;
  late _MockRemote remote;

  setUp(() async {
    db = AppDatabase(
      DatabaseConnection(
        NativeDatabase.memory(),
        closeStreamsSynchronously: true,
      ),
    );
    local = ContactsLocalDataSource(db);
    remote = _MockRemote();
    when(
      () => remote.fetchPage(
        skip: any(named: 'skip'),
        limit: any(named: 'limit'),
      ),
    ).thenThrow(const NetworkFailure());
    await local.upsertFromServer(const [
      UserDto(id: 1, firstName: 'Emily', lastName: 'Johnson'),
      UserDto(id: 2, firstName: 'Michael', lastName: 'Williams'),
    ]);
  });

  tearDown(() => db.close());

  /// Gives the contact's waiting change up, as the engine does after its
  /// last retry.
  Future<void> giveUp(int contactId) async {
    final entry = (await local.queueInOrder()).firstWhere(
      (e) => e.contactId == contactId,
    );
    await local.recordFailure(
      entry,
      attempts: SyncEngine.maxAttempts,
      error: 'rejected (400)',
      retryAt: null,
    );
  }

  Future<ContactRow> row(int id) =>
      (db.select(db.contacts)..where((c) => c.id.equals(id))).getSingle();

  Future<void> showApp(WidgetTester tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          appDatabaseProvider.overrideWithValue(db),
          contactsRemoteDataSourceProvider.overrideWithValue(remote),
          networkStatusProvider.overrideWithValue(FakeNetworkStatus()),
        ],
        child: const ContactsApp(),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('the list banner retries every failed change, a delete too', (
    tester,
  ) async {
    await tester.runAsync(() async {
      await local.updateContact(1, _edit);
      await local.deleteContact(2);
      await giveUp(1);
      await giveUp(2);
    });
    await showApp(tester);

    expect(find.text("2 changes couldn't sync"), findsOneWidget);
    // The deleted contact stays hidden; only the banner speaks for it.
    expect(find.text('Michael Williams'), findsNothing);

    await tester.tap(
      find.descendant(
        of: find.byType(FailedSyncBanner),
        matching: find.text('Retry'),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.textContaining("couldn't sync"), findsNothing);
    await tester.runAsync(() async {
      expect((await row(1)).syncStatus, SyncStatus.pending);
      expect((await row(2)).syncStatus, SyncStatus.pending);
      expect((await row(2)).isDeleted, isTrue);
      final entries = await local.queueInOrder();
      expect(entries.map((e) => e.attempts), [0, 0]);
      expect(entries.map((e) => e.op), [SyncOp.update, SyncOp.delete]);
    });
  });

  testWidgets("the detail's Try Again retries only that contact", (
    tester,
  ) async {
    await tester.runAsync(() async {
      await local.updateContact(1, _edit);
      await local.updateContact(2, _edit.copyWith(firstName: 'Michael'));
      await giveUp(1);
      await giveUp(2);
    });
    await showApp(tester);
    await tester.tap(find.text('Emily Johnson-Hart'));
    await tester.pumpAndSettle();
    expect(find.text("Couldn't sync"), findsOneWidget);

    await tester.tap(find.widgetWithText(TextButton, 'Try Again'));
    await tester.pumpAndSettle();

    expect(find.text('Waiting to sync'), findsOneWidget);
    expect(find.widgetWithText(TextButton, 'Try Again'), findsNothing);
    await tester.runAsync(() async {
      expect((await row(1)).syncStatus, SyncStatus.pending);
      expect((await row(2)).syncStatus, SyncStatus.failed);
    });
  });
}
