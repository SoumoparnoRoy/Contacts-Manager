import 'package:contacts_manager/data/providers.dart';
import 'package:contacts_manager/domain/entities/contact.dart';
import 'package:contacts_manager/domain/entities/sync_status.dart';
import 'package:contacts_manager/domain/failure.dart';
import 'package:contacts_manager/presentation/app.dart';
import 'package:contacts_manager/presentation/common/retry_sync.dart';
import 'package:contacts_manager/presentation/contact_search/contact_search.dart';
import 'package:contacts_manager/presentation/contact_search/contact_search_screen.dart';
import 'package:contacts_manager/presentation/contacts_list/contacts_paging.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/sync_fakes.dart';
import '../contacts_list/fakes.dart';
import 'fakes.dart';

void main() {
  late FakeSearchRemoteContacts searchRemote;

  final stored = [
    contact(1, 'Emily', lastName: 'Johnson', email: 'emily.j@example.com'),
    contact(
      -2,
      'Emma',
      lastName: 'Miller',
      email: 'emma@example.com',
      syncStatus: SyncStatus.pending,
    ),
    contact(
      88,
      'Lucas',
      lastName: 'Gray',
      email: 'lucas.emery@x.dummyjson.com',
    ),
    contact(4, 'Noah', lastName: 'Hart', email: 'noah@demo.example.com'),
  ];

  setUp(() => searchRemote = FakeSearchRemoteContacts());

  List<Override> overrides(List<Contact> contacts) => [
    networkStatusProvider.overrideWithValue(FakeNetworkStatus()),
    syncEngineProvider.overrideWithValue(IdleSyncEngine()),
    failedSyncCountProvider.overrideWith((ref) => Stream.value(0)),
    searchRemoteContactsProvider.overrideWithValue(searchRemote),
    watchContactsProvider.overrideWithValue(FakeWatchContacts(contacts)),
  ];

  Future<void> showSearch(
    WidgetTester tester, {
    List<Contact>? contacts,
    double textScale = 1,
  }) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: overrides(contacts ?? stored),
        child: MaterialApp(
          theme: ContactsApp.theme(Brightness.light),
          home: MediaQuery.withClampedTextScaling(
            minScaleFactor: textScale,
            maxScaleFactor: textScale,
            child: const ContactSearchScreen(),
          ),
        ),
      ),
    );
  }

  Future<void> type(WidgetTester tester, String text) async {
    await tester.enterText(find.byType(TextField), text);
    await tester.pump(ContactSearchNotifier.debounce);
    await tester.pump();
  }

  testWidgets('opens with the field focused and a prompt', (tester) async {
    await showSearch(tester);

    expect(find.text('Search your contacts'), findsOneWidget);
    final field = tester.widget<TextField>(find.byType(TextField));
    expect(field.autofocus, isTrue);
    expect(find.byTooltip('Clear search'), findsNothing);
  });

  testWidgets('typing shows local matches with the match marked, and one '
      'server request', (tester) async {
    await showSearch(tester);

    await tester.enterText(find.byType(TextField), 'e');
    await tester.pump(const Duration(milliseconds: 100));
    await type(tester, 'em');

    expect(searchRemote.calls, ['em']);
    expect(find.text('3 contacts'), findsOneWidget);
    expect(find.text('Emily Johnson'), findsOneWidget);
    expect(find.text('Emma Miller'), findsOneWidget);
    expect(find.text('Noah Hart'), findsNothing);
    expect(find.text('Pending'), findsOneWidget);
    expect(find.bySemanticsLabel('Searching the server'), findsOneWidget);

    // Lucas matched on his email, so the email carries the mark.
    final email = tester.widget<Text>(find.text('lucas.emery@x.dummyjson.com'));
    final marked = email.textSpan!.toPlainText();
    expect(marked, 'lucas.emery@x.dummyjson.com');
    final hit = (email.textSpan! as TextSpan).children![1] as TextSpan;
    expect(hit.text, 'em');
    expect(hit.style!.fontWeight, FontWeight.w700);

    searchRemote.answers.single.complete();
    await tester.pump();
    expect(find.bySemanticsLabel('Searching the server'), findsNothing);
  });

  testWidgets('offline still shows local matches, with a note', (tester) async {
    searchRemote.failWith = const NetworkFailure();
    await showSearch(tester);

    await type(tester, 'em');

    expect(
      find.text("You're offline. Showing matches saved on this device."),
      findsOneWidget,
    );
    expect(find.text('Emily Johnson'), findsOneWidget);
    expect(find.text('Retry'), findsNothing);
  });

  testWidgets('a server error offers Retry, which asks again', (tester) async {
    searchRemote.failWith = const ServerFailure(500);
    await showSearch(tester);
    await type(tester, 'em');

    expect(find.textContaining("Couldn't reach the server"), findsOneWidget);
    searchRemote.failWith = null;
    await tester.tap(find.text('Retry'));
    await tester.pump();

    expect(searchRemote.calls, ['em', 'em']);
    expect(find.textContaining("Couldn't reach the server"), findsNothing);
  });

  testWidgets('no matches says so once the server has answered', (
    tester,
  ) async {
    await showSearch(tester);
    await type(tester, 'zqx');

    expect(find.textContaining('No matches'), findsNothing);
    searchRemote.answers.single.complete();
    await tester.pump();
    await tester.pump();

    expect(find.text('No matches for “zqx”'), findsOneWidget);
  });

  testWidgets('clear empties the field and goes back to the prompt', (
    tester,
  ) async {
    await showSearch(tester);
    await type(tester, 'em');

    await tester.tap(find.byTooltip('Clear search'));
    await tester.pump();
    await tester.pump();

    expect(find.text('Search your contacts'), findsOneWidget);
    expect(searchRemote.calls, ['em', '']);
  });

  testWidgets('long names at 2x text on a small phone do not overflow', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await showSearch(
      tester,
      textScale: 2,
      contacts: [
        contact(
          -1,
          'Emily-Alexandra',
          lastName: 'Okonkwo-Vandersteen-Featherstonehaugh',
          email: 'emily.alexandra.okonkwo.vandersteen@example.com',
          syncStatus: SyncStatus.failed,
        ),
        contact(
          2,
          'Émeline',
          lastName: 'Ångström',
          email: 'emeline@example.fr',
          phone: '',
        ),
      ],
    );
    await type(tester, 'em');
    expect(tester.takeException(), isNull);
    expect(find.text('2 contacts'), findsOneWidget);
    await type(tester, 'a-very-long-query-that-matches-nothing-at-all');
    searchRemote.answers.last.complete();
    await tester.pump();
    await tester.pump();

    expect(tester.takeException(), isNull);
    expect(find.textContaining('No matches for'), findsOneWidget);
  });

  testWidgets('no matches at 2x text on a wide, short screen does not '
      'overflow', (tester) async {
    // A tablet in landscape with the keyboard up.
    tester.view.physicalSize = const Size(1160, 420);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await showSearch(tester, textScale: 2);
    await type(tester, 'zzqq');
    searchRemote.answers.single.complete();
    await tester.pump();
    await tester.pump();

    expect(tester.takeException(), isNull);
    expect(find.text('No matches for “zzqq”'), findsOneWidget);
  });

  testWidgets('the list search bar opens search and back returns', (
    tester,
  ) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          ...overrides(stored),
          contactsProvider.overrideWith((ref) => Stream.value(stored)),
          loadContactsPageProvider.overrideWithValue(
            FakeLoadContactsPage((_) async => false),
          ),
        ],
        child: const ContactsApp(),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Search contacts'));
    await tester.pumpAndSettle();
    expect(find.byType(ContactSearchScreen), findsOneWidget);

    await tester.tap(find.byTooltip('Back'));
    await tester.pumpAndSettle();
    expect(find.byType(ContactSearchScreen), findsNothing);
    expect(find.text('Emily Johnson'), findsOneWidget);
  });
}
