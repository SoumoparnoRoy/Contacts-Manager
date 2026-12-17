import 'package:contacts_manager/domain/repositories/contacts_repository.dart';

/// Fetches one server page into the local database. Returns whether the
/// server has more pages; throws a `Failure` when the fetch fails.
class LoadContactsPage {
  const LoadContactsPage(this._repository);

  final ContactsRepository _repository;

  int get pageSize => ContactsRepository.pageSize;

  Future<bool> call({required int skip}) =>
      _repository.loadPage(skip: skip, limit: pageSize);
}
