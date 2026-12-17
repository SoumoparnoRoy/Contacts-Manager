import 'package:contacts_manager/domain/repositories/contacts_repository.dart';

/// Removes a contact locally and queues the delete; one created here and
/// never synced is dropped with nothing queued.
class DeleteContact {
  const DeleteContact(this._repository);

  final ContactsRepository _repository;

  Future<void> call(int id) => _repository.deleteContact(id);
}
