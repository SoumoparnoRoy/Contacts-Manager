import 'package:contacts_manager/domain/entities/contact.dart';

enum DraftField { firstName, email, phone }

enum DraftProblem { missing, invalid }

/// The rules a contact must meet before it is saved: a first name, and a
/// phone or an email (at least one way to reach the contact). Last name is
/// free text; a phone or email that is filled in must be valid.
abstract final class ContactRules {
  static const minPhoneDigits = 7;
  static const maxPhoneDigits = 15;

  // One @, no spaces, and at least one dot inside the domain.
  static final _email = RegExp(r'^[^@\s]+@[^@\s.]+(\.[^@\s.]+)+$');

  // A + only at the start; spaces, dashes and brackets anywhere after it.
  static final _phone = RegExp(r'^\+?[0-9 ()-]+$');

  /// Each field that breaks a rule, with what is wrong. Empty means valid.
  static Map<DraftField, DraftProblem> check(ContactDraft draft) {
    final d = normalize(draft);
    // Both empty: each field is missing, since either one would fix it.
    final noWayToReach = d.email.isEmpty && d.phone.isEmpty;
    return {
      if (d.firstName.isEmpty) DraftField.firstName: DraftProblem.missing,
      if (noWayToReach) ...{
        DraftField.email: DraftProblem.missing,
        DraftField.phone: DraftProblem.missing,
      },
      if (d.email.isNotEmpty && !_email.hasMatch(d.email))
        DraftField.email: DraftProblem.invalid,
      if (d.phone.isNotEmpty && !_isPhone(d.phone))
        DraftField.phone: DraftProblem.invalid,
    };
  }

  /// What gets stored: the same fields without surrounding whitespace.
  static ContactDraft normalize(ContactDraft draft) => ContactDraft(
    firstName: draft.firstName.trim(),
    lastName: draft.lastName.trim(),
    email: draft.email.trim(),
    phone: draft.phone.trim(),
  );

  static bool _isPhone(String phone) {
    if (!_phone.hasMatch(phone)) return false;
    final digits = phone.codeUnits.where((c) => c >= 0x30 && c <= 0x39).length;
    return digits >= minPhoneDigits && digits <= maxPhoneDigits;
  }
}
