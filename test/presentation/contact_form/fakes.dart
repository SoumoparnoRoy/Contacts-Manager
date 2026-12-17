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
