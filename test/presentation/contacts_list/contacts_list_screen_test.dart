import 'dart:async';

import 'package:contacts_manager/data/providers.dart';
import 'package:contacts_manager/domain/entities/contact.dart';
import 'package:contacts_manager/domain/entities/sync_status.dart';
import 'package:contacts_manager/domain/failure.dart';
import 'package:contacts_manager/domain/usecases/retry_failed_sync.dart';
import 'package:contacts_manager/presentation/app.dart';
import 'package:contacts_manager/presentation/common/failure_message.dart';
import 'package:contacts_manager/presentation/common/retry_sync.dart';
import 'package:contacts_manager/presentation/contacts_list/contacts_list_screen.dart';
import 'package:contacts_manager/presentation/contacts_list/contacts_paging.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fakes.dart';

class _FakeRetryFailedSync extends Fake implements RetryFailedSync {
  final calls = <int?>[];

  @override
  Future<void> call({int? contactId}) async => calls.add(contactId);
}

void main() {
  late StreamController<List<Contact>> rows;
  late FakeLoadContactsPage loadPage;

  setUp(() {
    rows = StreamController<List<Contact>>.broadcast();
    loadPage = FakeLoadContactsPage((_) async => false);
  });

  tearDown(() => rows.close());

  Future<void> showList(
    WidgetTester tester,
    List<Contact> initial, {
    int failedCount = 0,
    RetryFailedSync? retry,
  }) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          contactsProvider.overrideWith((ref) async* {
            yield initial;
            yield* rows.stream;
          }),
          loadContactsPageProvider.overrideWithValue(loadPage),
          failedSyncCountProvider.overrideWith(
            (ref) => Stream.value(failedCount),
          ),
          if (retry != null) retryFailedSyncProvider.overrideWithValue(retry),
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

  testWidgets('the offline state at 2x text on a wide, short screen scrolls '
      'instead of overflowing', (tester) async {
    // A tablet in landscape: wider than the message's 360 limit, so the
    // text wraps more than the full width would suggest.
    tester.view.physicalSize = const Size(1160, 560);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    loadPage.onLoad = (_) async => throw const NetworkFailure();

    await showList(tester, const []);

    expect(tester.takeException(), isNull);
    await tester.scrollUntilVisible(
      find.widgetWithText(FilledButton, 'Retry'),
      100,
      scrollable: find.byType(Scrollable).last,
    );
    expect(find.widgetWithText(FilledButton, 'Retry'), findsOneWidget);
  });

  group('the header above the list', () {
    final many = [for (var i = 1; i <= 30; i++) contact(i, 'Person$i')];

    void useScreen(WidgetTester tester, Size size, {double textScale = 2}) {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      tester.platformDispatcher.textScaleFactorTestValue = textScale;
      addTearDown(tester.view.reset);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    }

    double? searchTop(WidgetTester tester) {
      final field = find.text('Search contacts');
      if (field.evaluate().isEmpty) return null;
      final top = tester.getTopLeft(field).dy;
      return top < 0 ? null : top;
    }

    testWidgets('scrolls away on a short screen and comes back at the top', (
      tester,
    ) async {
      useScreen(tester, const Size(800, 330));
      await showList(tester, many);
      expect(tester.takeException(), isNull);
      expect(searchTop(tester), isNotNull);

      await tester.drag(find.byType(CustomScrollView), const Offset(0, -400));
      await tester.pumpAndSettle();
      expect(searchTop(tester), isNull);

      await tester.drag(find.byType(CustomScrollView), const Offset(0, 2000));
      await tester.pumpAndSettle();
      expect(searchTop(tester), isNotNull);
    });

    testWidgets('scrolls away at normal text when less than two cards of '
        'list would show', (tester) async {
      useScreen(tester, const Size(800, 300), textScale: 1);
      await showList(tester, many, failedCount: 1);

      await tester.drag(find.byType(CustomScrollView), const Offset(0, -400));
      await tester.pumpAndSettle();

      expect(searchTop(tester), isNull);
    });

    testWidgets('keeps the scroll position when the header starts scrolling', (
      tester,
    ) async {
      // Portrait, then the screen gets short (the keyboard on the route
      // above, or a rotation).
      useScreen(tester, const Size(400, 850));
      await showList(tester, many);
      await tester.drag(find.byType(CustomScrollView), const Offset(0, -900));
      await tester.pumpAndSettle();
      expect(find.text('Person1 Cook'), findsNothing);

      tester.view.physicalSize = const Size(800, 330);
      await tester.pumpAndSettle();

      expect(searchTop(tester), isNull);
      expect(find.text('Person1 Cook'), findsNothing);
    });

    testWidgets('stays pinned on a tablet in landscape at 2x text', (
      tester,
    ) async {
      useScreen(tester, const Size(1160, 733));
      await showList(tester, many, failedCount: 1);
      final before = searchTop(tester);

      await tester.drag(find.byType(CustomScrollView), const Offset(0, -400));
      await tester.pumpAndSettle();

      expect(searchTop(tester), before);
    });

    testWidgets('stays pinned on a tall screen', (tester) async {
      useScreen(tester, const Size(400, 850));
      await showList(tester, many);
      final before = searchTop(tester);
      expect(before, isNotNull);

      await tester.drag(find.byType(CustomScrollView), const Offset(0, -400));
      await tester.pumpAndSettle();

      expect(searchTop(tester), before);
      expect(find.text('Person1 Cook'), findsNothing);
    });

    testWidgets(
      'the banner\'s Retry still works once scrolled back into view',
      (tester) async {
        useScreen(tester, const Size(800, 330));
        final retry = _FakeRetryFailedSync();
        await showList(tester, many, failedCount: 2, retry: retry);

        await tester.drag(find.byType(CustomScrollView), const Offset(0, -600));
        await tester.pumpAndSettle();
        expect(find.text("2 changes couldn't sync"), findsNothing);

        await tester.drag(find.byType(CustomScrollView), const Offset(0, 2000));
        await tester.pumpAndSettle();
        await tester.tap(find.widgetWithText(TextButton, 'Retry'));
        await tester.pump();

        expect(retry.calls, [null]);
      },
    );
  });
}
