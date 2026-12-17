import 'package:contacts_manager/data/providers.dart';
import 'package:contacts_manager/domain/entities/contact.dart';
import 'package:contacts_manager/domain/failure.dart';
import 'package:contacts_manager/presentation/contact_form/contact_form.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fakes.dart';

const _draft = ContactDraft(
  firstName: 'Ada',
  lastName: '',
  email: '',
  phone: '1234567',
);

void main() {
  late FakeCreateContact create;
  late ProviderContainer container;

  setUp(() {
    create = FakeCreateContact(id: -4);
    container = ProviderContainer(
      overrides: [createContactProvider.overrideWithValue(create)],
    );
    // Keeps the auto-disposed notifier alive between reads.
    container.listen(contactFormProvider(null), (_, _) {});
  });
  tearDown(() => container.dispose());

  ContactFormNotifier notifier() =>
      container.read(contactFormProvider(null).notifier);
  ContactFormState state() => container.read(contactFormProvider(null));

  test('a second save while the first runs creates nothing more', () async {
    final first = notifier().save(_draft);
    final second = notifier().save(_draft);
    expect(state().saving, isTrue);

    create.finish();
    expect(await first, -4);
    expect(await second, isNull);
    expect(create.calls, hasLength(1));
    // Stays locked while the screen closes.
    expect(state().saving, isTrue);
  });

  test('an invalid draft shows errors and calls nothing', () async {
    expect(await notifier().save(_draft.copyWith(firstName: '')), isNull);
    expect(state().showErrors, isTrue);
    expect(state().saving, isFalse);
    expect(create.calls, isEmpty);
  });

  test('a failed save unlocks the form and keeps the failure', () async {
    create.failWith = Exception('disk full');

    expect(await notifier().save(_draft), isNull);
    expect(state().saving, isFalse);
    expect(state().failure, isA<UnknownFailure>());

    create.failWith = null;
    final retry = notifier().save(_draft);
    create.finish();
    expect(await retry, -4);
  });
}
