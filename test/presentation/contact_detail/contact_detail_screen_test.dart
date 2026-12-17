import 'package:contacts_manager/data/providers.dart';
import 'package:contacts_manager/domain/entities/contact.dart';
import 'package:contacts_manager/domain/entities/sync_status.dart';
import 'package:contacts_manager/presentation/app.dart';
import 'package:contacts_manager/presentation/contact_detail/contact_detail_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../contact_form/fakes.dart';
import '../contacts_list/fakes.dart';

void main() {
  Future<void> showDetail(
    WidgetTester tester,
    Map<int, Contact> stored,
    int id,
  ) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          watchContactProvider.overrideWithValue(FakeWatchContact(stored)),
        ],
        child: MaterialApp(
          theme: ContactsApp.theme(Brightness.light),
          home: ContactDetailScreen(id: id),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('shows every field and that it is synced', (tester) async {
    await showDetail(tester, {
      1: contact(1, 'Emily', lastName: 'Johnson', email: 'emily@example.com'),
    }, 1);

    expect(find.text('Emily Johnson'), findsOneWidget);
    expect(find.text('emily@example.com'), findsOneWidget);
    expect(find.text('+1 555 0100'), findsOneWidget);
    expect(find.text('Synced'), findsOneWidget);
    expect(find.text('Pending'), findsNothing);
    expect(find.byTooltip('Edit contact'), findsOneWidget);
  });

  testWidgets('a contact created offline says it is waiting to sync', (
    tester,
  ) async {
    await showDetail(tester, {
      -3: contact(-3, 'Ada', email: '', syncStatus: SyncStatus.pending),
    }, -3);

    expect(find.text('Pending'), findsOneWidget);
    expect(find.text('Waiting to sync'), findsOneWidget);
    expect(find.text('No email'), findsOneWidget);
  });

  testWidgets('a failed sync is shown plainly', (tester) async {
    await showDetail(tester, {
      5: contact(5, 'Jeremiah', syncStatus: SyncStatus.failed),
    }, 5);

    expect(find.text('Failed'), findsOneWidget);
    expect(find.text("Couldn't sync"), findsOneWidget);
  });

  testWidgets('a deleted or unknown contact says so, with no edit', (
    tester,
  ) async {
    await showDetail(tester, {}, 9);

    expect(find.text('This contact no longer exists.'), findsOneWidget);
    expect(find.byTooltip('Edit contact'), findsNothing);
  });

  testWidgets('long names and emails at 2x text on a small phone fit', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

    await showDetail(tester, {
      -1: contact(
        -1,
        'Emily-Alexandra',
        lastName: 'Okonkwo-Vandersteen-Featherstonehaugh',
        email: 'emily.alexandra.okonkwo.vandersteen@example.com',
        syncStatus: SyncStatus.failed,
      ),
    }, -1);

    expect(tester.takeException(), isNull);
  });
}
