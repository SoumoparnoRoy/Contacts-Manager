import 'package:contacts_manager/domain/entities/contact.dart';
import 'package:contacts_manager/domain/repositories/contacts_repository.dart';

/// One contact from the local database; null once it is deleted or missing.
class WatchContact {
  const WatchContact(this._repository);

  final ContactsRepository _repository;

  Stream<Contact?> call(int id) => _repository.watchContact(id);
}
