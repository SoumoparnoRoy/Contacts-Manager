import 'package:contacts_manager/data/providers.dart';
import 'package:contacts_manager/domain/entities/contact.dart';
import 'package:contacts_manager/domain/entities/contact_rules.dart';
import 'package:contacts_manager/domain/failure.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Keyed by the contact being edited; null creates a new one.
final contactFormProvider = NotifierProvider.autoDispose
    .family<ContactFormNotifier, ContactFormState, int?>(
      ContactFormNotifier.new,
    );

class ContactFormState {
  const ContactFormState({
    this.saving = false,
    this.showErrors = false,
    this.failure,
  });

  /// True from the first tap on Save until the save fails; after a success
  /// it stays true while the screen closes, so a late tap saves nothing.
  final bool saving;

  /// Errors appear only once the user has tried to save, then follow every
  /// edit.
  final bool showErrors;

  /// Why the last save failed, if it did.
  final Failure? failure;
}

class ContactFormNotifier extends Notifier<ContactFormState> {
  ContactFormNotifier(this.contactId);

  final int? contactId;

  @override
  ContactFormState build() => const ContactFormState();

  /// Returns the saved contact's id, or null when nothing was saved: a save
  /// already running, a draft that breaks the rules, or a failure (in state).
  Future<int?> save(ContactDraft draft) async {
    if (state.saving) return null;
    if (ContactRules.check(draft).isNotEmpty) {
      state = const ContactFormState(showErrors: true);
      return null;
    }
    // Set before the first await, so a second tap in the same frame sees it.
    state = const ContactFormState(saving: true, showErrors: true);
    try {
      final id = contactId;
      if (id == null) return await ref.read(createContactProvider)(draft);
      await ref.read(updateContactProvider)(id, draft);
      return id;
    } on Failure catch (failure) {
      if (ref.mounted) {
        state = ContactFormState(showErrors: true, failure: failure);
      }
      return null;
    } catch (error) {
      if (ref.mounted) {
        state = ContactFormState(
          showErrors: true,
          failure: UnknownFailure(error),
        );
      }
      return null;
    }
  }
}
