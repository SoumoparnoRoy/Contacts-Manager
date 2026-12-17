import 'dart:async';

import 'package:contacts_manager/domain/entities/contact.dart';
import 'package:contacts_manager/domain/usecases/search_remote_contacts.dart';
import 'package:contacts_manager/domain/usecases/watch_contacts.dart';
import 'package:contacts_manager/presentation/common/match_range.dart';

/// Each call waits on its own completer, so a test picks the answer order.
class FakeSearchRemoteContacts implements SearchRemoteContacts {
  final calls = <String>[];
  final answers = <Completer<void>>[];

  Object? failWith;

  @override
  Future<void> call(String query) {
    calls.add(query);
    if (query.isEmpty) return Future.value();
    if (failWith case final error?) return Future.error(error);
    final answer = Completer<void>();
    answers.add(answer);
    return answer.future;
  }
}

class FakeWatchContacts implements WatchContacts {
  FakeWatchContacts(this.contacts);

  final List<Contact> contacts;

  @override
  Stream<List<Contact>> call({String query = ''}) => Stream.value([
    for (final c in contacts)
      if (matchRange(c.fullName, query) != null ||
          emailMatchRange(c.email, query) != null)
        c,
  ]);
}
