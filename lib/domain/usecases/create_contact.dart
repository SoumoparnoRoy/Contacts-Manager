import 'package:contacts_manager/domain/entities/contact.dart';
import 'package:contacts_manager/domain/entities/contact_rules.dart';
import 'package:contacts_manager/domain/failure.dart';
import 'package:contacts_manager/domain/repositories/contacts_repository.dart';

/// Saves a new contact on this device and queues it for sync. Returns its
/// local id; throws `InvalidContactFailure` if the draft breaks the rules.
class CreateContact {
  const CreateContact(this._repository);

  final ContactsRepository _repository;

  Future<int> call(ContactDraft draft) {
    final problems = ContactRules.check(draft);
    if (problems.isNotEmpty) throw InvalidContactFailure(problems);
    return _repository.createContact(ContactRules.normalize(draft));
  }
}
