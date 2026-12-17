import 'package:contacts_manager/domain/repositories/contacts_repository.dart';

/// Stores the server's matches for [query]; results are read back through
/// `WatchContacts`. A newer call cancels this one with `CancelledFailure`.
class SearchRemoteContacts {
  const SearchRemoteContacts(this._repository);

  final ContactsRepository _repository;

  Future<void> call(String query) => _repository.searchRemote(query);
}
