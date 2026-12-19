import 'package:contacts_manager/data/providers.dart';
import 'package:contacts_manager/domain/entities/contact.dart';
import 'package:contacts_manager/domain/entities/sync_status.dart';
import 'package:contacts_manager/domain/usecases/watch_contact.dart';
import 'package:contacts_manager/presentation/app.dart';
import 'package:contacts_manager/presentation/common/retry_sync.dart';
import 'package:contacts_manager/presentation/contact_detail/contact_detail_screen.dart';
import 'package:contacts_manager/presentation/contact_form/contact_form_screen.dart';
import 'package:contacts_manager/presentation/contacts_list/contacts_paging.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/sync_fakes.dart';
import '../contacts_list/fakes.dart';
import 'fakes.dart';

void main() {
  late FakeCreateContact create;
  late FakeUpdateContact update;
  late Map<int, Contact> stored;

  setUp(() {
    create = FakeCreateContact(id: -1);
    update = FakeUpdateContact();
    stored = {
      1: contact(1, 'Emily', lastName: 'Johnson', email: 'emily@example.com'),
    };
  });

  /// The whole app, so the tests go through the real routes.
  Future<void> showApp(
    WidgetTester tester, {
    WatchContact? watchContact,
  }) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          syncEngineProvider.overrideWithValue(IdleSyncEngine()),
          failedSyncCountProvider.overrideWith((ref) => Stream.value(0)),
          contactsProvider.overrideWith(
            (ref) => Stream.value(stored.values.toList()),
          ),
          loadContactsPageProvider.overrideWithValue(
            FakeLoadContactsPage((_) async => false),
          ),
          createContactProvider.overrideWithValue(create),
          updateContactProvider.overrideWithValue(update),
          watchContactProvider.overrideWithValue(
            watchContact ?? FakeWatchContact(stored),
          ),
        ],
        child: const ContactsApp(),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> openCreate(WidgetTester tester) async {
    await showApp(tester);
    await tester.tap(find.text('Create new contact'));
    await tester.pumpAndSettle();
  }

  Finder field(String label) => find.widgetWithText(TextField, label);
  Finder save() => find.widgetWithText(FilledButton, 'Save');

  Future<void> fill(WidgetTester tester, Map<String, String> values) async {
    for (final MapEntry(:key, :value) in values.entries) {
      await tester.enterText(field(key), value);
    }
    await tester.pump();
  }

  testWidgets('the list pill opens an empty create form', (tester) async {
    await openCreate(tester);

    expect(find.text('Create contact'), findsOneWidget);
    expect(find.text('Required'), findsOneWidget);
    expect(find.text('Phone or email required'), findsNWidgets(2));
    expect(find.textContaining('Enter'), findsNothing);
  });

  testWidgets('Save on an empty form shows inline errors and saves nothing', (
    tester,
  ) async {
    await openCreate(tester);

    await tester.tap(save());
    await tester.pump();

    const reach = 'Add a phone number or an email';
    expect(find.text('Enter a first name'), findsOneWidget);
    expect(find.text(reach), findsNWidgets(2));
    expect(create.calls, isEmpty);
    // The first field to fix takes the focus.
    final first = tester.widget<TextField>(field('First name'));
    expect(first.focusNode!.hasFocus, isTrue);

    // Once shown, errors follow the text.
    await fill(tester, {'First name': 'Ada'});
    expect(find.text('Enter a first name'), findsNothing);
    expect(find.text(reach), findsNWidgets(2));

    // Either way to reach the contact clears it from both fields.
    await fill(tester, {'Email': 'ada@example.com'});
    expect(find.text(reach), findsNothing);
  });

  testWidgets('a valid phone does not let a bad email through', (tester) async {
    await openCreate(tester);
    await fill(tester, {
      'First name': 'Ada',
      'Email': 'ada@mail',
      'Phone': '+44 20 7946 0958',
    });

    await tester.tap(save());
    await tester.pump();

    expect(find.text('Enter an email like name@example.com'), findsOneWidget);
    expect(find.text('Enter 7 to 15 digits'), findsNothing);
    expect(create.calls, isEmpty);
  });

  testWidgets('a bad email and a short phone get their own messages', (
    tester,
  ) async {
    await openCreate(tester);
    await fill(tester, {
      'First name': 'Ada',
      'Email': 'ada@mail',
      'Phone': '12-34',
    });

    await tester.tap(save());
    await tester.pump();

    expect(find.text('Enter an email like name@example.com'), findsOneWidget);
    expect(find.text('Enter 7 to 15 digits'), findsOneWidget);
    expect(create.calls, isEmpty);
  });

  testWidgets('a double tap on Save creates one contact', (tester) async {
    await openCreate(tester);
    await fill(tester, {'First name': ' Ada ', 'Phone': '+44 20 7946 0958'});

    await tester.tap(save());
    await tester.pump();
    // The button is now disabled and says so; a second tap does nothing.
    expect(find.text('Saving'), findsOneWidget);
    final button = tester.widget<FilledButton>(
      find.ancestor(
        of: find.text('Saving'),
        matching: find.byType(FilledButton),
      ),
    );
    expect(button.onPressed, isNull);
    await tester.tap(find.text('Saving'), warnIfMissed: false);
    await tester.pump();
    expect(create.calls, hasLength(1));
    expect(create.calls.single.firstName, 'Ada');

    // The new contact opens on its own page.
    stored[-1] = contact(
      -1,
      'Ada',
      lastName: '',
      email: '',
      phone: '+44 20 7946 0958',
      syncStatus: SyncStatus.pending,
    );
    create.finish();
    await tester.pumpAndSettle();
    expect(find.byType(ContactDetailScreen), findsOneWidget);
    expect(find.text('Waiting to sync'), findsOneWidget);
    expect(create.calls, hasLength(1));
  });

  testWidgets('back with unsaved changes asks first', (tester) async {
    await openCreate(tester);
    await fill(tester, {'First name': 'Ada'});

    await tester.tap(find.byTooltip('Close'));
    await tester.pumpAndSettle();
    expect(find.text('Discard changes?'), findsOneWidget);

    await tester.tap(find.text('Keep editing'));
    await tester.pumpAndSettle();
    expect(find.byType(ContactFormScreen), findsOneWidget);
    expect(find.text('Ada'), findsOneWidget);

    await tester.tap(find.byTooltip('Close'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Discard'));
    await tester.pumpAndSettle();
    expect(find.byType(ContactFormScreen), findsNothing);
    expect(find.text('Create new contact'), findsOneWidget);
    expect(create.calls, isEmpty);
  });

  testWidgets('back with nothing typed leaves without asking', (tester) async {
    await openCreate(tester);

    await tester.tap(find.byTooltip('Close'));
    await tester.pumpAndSettle();
    expect(find.text('Discard changes?'), findsNothing);
    expect(find.byType(ContactFormScreen), findsNothing);
  });

  testWidgets('edit opens filled in, saves to that id and returns to detail', (
    tester,
  ) async {
    await showApp(tester);
    await tester.tap(find.text('Emily Johnson'));
    await tester.pumpAndSettle();
    expect(find.byType(ContactDetailScreen), findsOneWidget);

    await tester.tap(find.byTooltip('Edit contact'));
    await tester.pumpAndSettle();
    expect(find.text('Edit contact'), findsOneWidget);
    expect(find.text('emily@example.com'), findsOneWidget);

    await fill(tester, {'Last name': 'Johnson-Hart'});
    await tester.tap(save());
    await tester.pumpAndSettle();

    expect(update.calls.single.$1, 1);
    expect(update.calls.single.$2.lastName, 'Johnson-Hart');
    expect(find.byType(ContactFormScreen), findsNothing);
    expect(find.byType(ContactDetailScreen), findsOneWidget);
  });

  testWidgets('a stored change while editing reaches untouched fields only', (
    tester,
  ) async {
    final emily = stored[1]!;
    final live = LiveWatchContact(emily);
    await showApp(tester, watchContact: live);
    await tester.tap(find.text('Emily Johnson'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Edit contact'));
    await tester.pumpAndSettle();
    await fill(tester, {'Last name': 'Johnson-Hart'});

    // A refresh rewrites the stored email and last name, and the sync status
    // changes, while the form is open.
    live.emit(
      emily.copyWith(
        lastName: 'Johnston',
        email: 'emily.j@example.com',
        syncStatus: SyncStatus.pending,
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('emily.j@example.com'), findsOneWidget);
    expect(find.text('Johnson-Hart'), findsOneWidget);

    await tester.tap(save());
    await tester.pumpAndSettle();
    final saved = update.calls.single.$2;
    expect(saved.email, 'emily.j@example.com');
    expect(saved.lastName, 'Johnson-Hart');
  });

  testWidgets('Save with nothing changed leaves the contact as it was', (
    tester,
  ) async {
    await showApp(tester);
    await tester.tap(find.text('Emily Johnson'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Edit contact'));
    await tester.pumpAndSettle();

    await tester.tap(save());
    await tester.pumpAndSettle();

    expect(update.calls, isEmpty);
    expect(find.byType(ContactFormScreen), findsNothing);
    expect(find.byType(ContactDetailScreen), findsOneWidget);
  });

  testWidgets('the form at 2x text on a small phone does not overflow', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

    await openCreate(tester);
    await tester.tap(save());
    await tester.pump();
    await tester.drag(find.byType(ListView), const Offset(0, -600));
    await tester.pump();

    expect(tester.takeException(), isNull);
    expect(find.text('Add a phone number or an email'), findsWidgets);
  });
}
