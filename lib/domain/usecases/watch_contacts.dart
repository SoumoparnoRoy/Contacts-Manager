import 'package:contacts_manager/domain/entities/contact.dart';
import 'package:contacts_manager/domain/repositories/contacts_repository.dart';

/// The contacts the list shows, always from the local database.
class WatchContacts {
  const WatchContacts(this._repository);

  final ContactsRepository _repository;

  Stream<List<Contact>> call({String query = ''}) =>
      _repository.watchContacts(query: query);
}
