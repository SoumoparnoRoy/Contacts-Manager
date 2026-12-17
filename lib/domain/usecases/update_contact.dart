import 'package:contacts_manager/domain/entities/contact.dart';
import 'package:contacts_manager/domain/entities/contact_rules.dart';
import 'package:contacts_manager/domain/failure.dart';
import 'package:contacts_manager/domain/repositories/contacts_repository.dart';

/// Saves an edit locally and queues it. A contact created offline and not yet
/// synced keeps a single create in the queue, with the new values.
class UpdateContact {
  const UpdateContact(this._repository);

  final ContactsRepository _repository;

  Future<void> call(int id, ContactDraft draft) {
    final problems = ContactRules.check(draft);
    if (problems.isNotEmpty) throw InvalidContactFailure(problems);
    return _repository.updateContact(id, ContactRules.normalize(draft));
  }
}
