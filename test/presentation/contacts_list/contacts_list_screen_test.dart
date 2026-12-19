import 'dart:async';

import 'package:contacts_manager/data/providers.dart';
import 'package:contacts_manager/domain/entities/contact.dart';
import 'package:contacts_manager/domain/entities/sync_status.dart';
import 'package:contacts_manager/domain/failure.dart';
import 'package:contacts_manager/presentation/app.dart';
import 'package:contacts_manager/presentation/common/failure_message.dart';
import 'package:contacts_manager/presentation/common/retry_sync.dart';
import 'package:contacts_manager/presentation/contacts_list/contacts_list_screen.dart';
import 'package:contacts_manager/presentation/contacts_list/contacts_paging.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fakes.dart';

void main() {
  late StreamController<List<Contact>> rows;
  late FakeLoadContactsPage loadPage;

  setUp(() {
    rows = StreamController<List<Contact>>.broadcast();
    loadPage = FakeLoadContactsPage((_) async => false);
  });

  tearDown(() => rows.close());

  Future<void> showList(WidgetTester tester, List<Contact> initial) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          contactsProvider.overrideWith((ref) async* {
            yield initial;
            yield* rows.stream;
          }),
          loadContactsPageProvider.overrideWithValue(loadPage),
          failedSyncCountProvider.overrideWith((ref) => Stream.value(0)),
        ],
        child: MaterialApp(
          theme: ContactsApp.theme(Brightness.light),
          home: const ContactsListScreen(),
        ),
      ),
    );
    // Lets the first page and the first rows arrive.
    await tester.pump();
    await tester.pump();
  }

  testWidgets('shows placeholder cards while the first page loads', (
    tester,
  ) async {
    loadPage.onLoad = (_) => Completer<bool>().future;

    await showList(tester, const []);

    expect(find.bySemanticsLabel('Loading contacts'), findsOneWidget);
    expect(find.text("You're offline"), findsNothing);
  });

  testWidgets(
    'groups contacts under letters, shows sync chips and loads the next page',
    (tester) async {
      final nextPage = Completer<bool>();
      loadPage.onLoad = (skip) async => skip == 0 ? true : nextPage.future;

      await showList(tester, [
        contact(5, 'Aaron', email: ''),
        contact(-1, 'Abigail', syncStatus: SyncStatus.pending),
        contact(41, 'Brooklyn', syncStatus: SyncStatus.failed),
        contact(-2, '1st floor', phone: ''),
      ]);
      await tester.pump();

      for (final letter in ['A', 'B', '#']) {
        expect(find.byKey(ValueKey('header-$letter')), findsOneWidget);
      }
      expect(find.text('Aaron Cook'), findsOneWidget);
      expect(find.text('No email'), findsOneWidget);
      expect(find.text(' · No phone'), findsOneWidget);
      expect(find.text('Pending'), findsOneWidget);
      expect(find.text('Failed'), findsOneWidget);
      // Reaching the end of page one asks for the next server page.
      expect(find.bySemanticsLabel('Loading more contacts'), findsOneWidget);
      expect(loadPage.calls, [0, 20]);
    },
  );

  testWidgets('first launch offline shows the offline state; Retry recovers', (
    tester,
  ) async {
    loadPage.onLoad = (_) async => throw const NetworkFailure();

    await showList(tester, const []);

    expect(find.text("You're offline"), findsOneWidget);
    expect(find.byType(CircularProgressIndicator), findsNothing);

    loadPage.onLoad = (_) async => false;
    await tester.tap(find.widgetWithText(FilledButton, 'Retry'));
    rows.add([contact(1, 'Emily')]);
    await tester.pump();
    await tester.pump();

    expect(find.text('Emily Cook'), findsOneWidget);
    expect(loadPage.calls, [0, 0]);
  });

  testWidgets('other failures show the error state with their message', (
    tester,
  ) async {
    loadPage.onLoad = (_) async => throw const TimeoutFailure();

    await showList(tester, const []);

    expect(find.text("Couldn't load contacts"), findsOneWidget);
    expect(find.text(failureMessage(const TimeoutFailure())), findsOneWidget);
    expect(find.widgetWithText(FilledButton, 'Retry'), findsOneWidget);
  });

  testWidgets('an empty server list shows the empty state', (tester) async {
    await showList(tester, const []);

    expect(find.text('No contacts yet'), findsOneWidget);
    expect(find.widgetWithText(FilledButton, 'Retry'), findsNothing);
  });

  testWidgets('a failed next page keeps the list and offers Retry below it', (
    tester,
  ) async {
    loadPage.onLoad = (skip) async =>
        skip == 0 ? true : throw const NetworkFailure();

    await showList(tester, [contact(1, 'Emily')]);
    await tester.pump();

    expect(find.text('Emily Cook'), findsOneWidget);
    expect(find.text(failureMessage(const NetworkFailure())), findsOneWidget);

    loadPage.onLoad = (_) async => false;
    await tester.tap(find.widgetWithText(TextButton, 'Retry'));
    await tester.pump();

    expect(loadPage.calls, [0, 20, 20]);
    expect(find.widgetWithText(TextButton, 'Retry'), findsNothing);
  });

  testWidgets('pull to refresh reloads page one', (tester) async {
    await showList(tester, [contact(1, 'Emily')]);

    await tester.fling(find.text('Emily Cook'), const Offset(0, 400), 1000);
    await tester.pumpAndSettle();

    expect(loadPage.calls, [0, 0]);
  });

  testWidgets('long names and large text fit a small screen', (tester) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

    await showList(tester, [
      contact(
        -1,
        'Bartholomew-Alexander',
        lastName: 'Oyelaran-Featherstonehaugh',
        email: 'bartholomew.alexander.oyelaran@example.com',
        phone: '+44 7700 900123',
        syncStatus: SyncStatus.pending,
      ),
      contact(2, 'Chloë', lastName: 'Ångström-Łukasiewicz'),
      contact(3, '李', lastName: '小龙'),
    ]);

    expect(tester.takeException(), isNull);
    expect(
      find.text('Bartholomew-Alexander Oyelaran-Featherstonehaugh'),
      findsOneWidget,
    );
    // Large text puts the phone on its own line instead of cutting it short.
    expect(find.text('+44 7700 900123'), findsOneWidget);
  });
}
