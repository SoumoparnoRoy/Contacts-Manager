import 'dart:async';

import 'package:contacts_manager/domain/entities/contact.dart';
import 'package:contacts_manager/domain/entities/contact_rules.dart';
import 'package:contacts_manager/domain/usecases/create_contact.dart';
import 'package:contacts_manager/domain/usecases/update_contact.dart';
import 'package:contacts_manager/domain/usecases/watch_contact.dart';

/// Saves finish only when a test completes [pending], so it can tap again
/// while one is running.
class FakeCreateContact implements CreateContact {
  FakeCreateContact({this.id = -1});

  final int id;
  final calls = <ContactDraft>[];
  Completer<int>? pending;
  Object? failWith;

  @override
  Future<int> call(ContactDraft draft) {
    calls.add(ContactRules.normalize(draft));
    if (failWith case final error?) return Future.error(error);
    final completer = pending = Completer<int>();
    return completer.future;
  }

  void finish() => pending!.complete(id);
}

class FakeUpdateContact implements UpdateContact {
  final calls = <(int, ContactDraft)>[];

  @override
  Future<void> call(int id, ContactDraft draft) async =>
      calls.add((id, ContactRules.normalize(draft)));
}

class FakeWatchContact implements WatchContact {
  FakeWatchContact(this.contacts);

  final Map<int, Contact> contacts;

  @override
  Stream<Contact?> call(int id) => Stream.value(contacts[id]);
}

/// One contact whose stored value a test can change while a screen shows it.
class LiveWatchContact implements WatchContact {
  LiveWatchContact(this._latest);

  Contact _latest;
  final _changes = StreamController<Contact>.broadcast();

  void emit(Contact contact) {
    _latest = contact;
    _changes.add(contact);
  }

  @override
  Stream<Contact?> call(int id) {
    StreamSubscription<Contact>? changes;
    late final StreamController<Contact?> controller;
    controller = StreamController<Contact?>(
      onListen: () {
        controller.add(_latest);
        changes = _changes.stream.listen(controller.add);
      },
      onCancel: () => changes?.cancel(),
    );
    return controller.stream;
  }
}
