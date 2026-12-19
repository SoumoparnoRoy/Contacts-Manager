import 'package:contacts_manager/domain/repositories/contacts_repository.dart';

/// Puts changes that ran out of retries back in the queue: one contact's, or
/// every failed one when [contactId] is null.
class RetryFailedSync {
  const RetryFailedSync(this._repository);

  final ContactsRepository _repository;

  Future<void> call({int? contactId}) =>
      _repository.retryFailedSync(contactId: contactId);
}
