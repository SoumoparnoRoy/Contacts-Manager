import 'package:contacts_manager/domain/entities/sync_status.dart';
import 'package:freezed_annotation/freezed_annotation.dart';

part 'contact.freezed.dart';

@freezed
abstract class Contact with _$Contact {
  const Contact._();

  /// [id] is the server's id for contacts that came from the API, and a
  /// negative number for contacts created on this device.
  const factory Contact({
    required int id,
    required String firstName,
    required String lastName,
    required String email,
    required String phone,
    required String image,
    required SyncStatus syncStatus,
  }) = _Contact;

  String get fullName => '$firstName $lastName'.trim();
}

/// The fields a user can set when creating or editing a contact.
@freezed
abstract class ContactDraft with _$ContactDraft {
  const factory ContactDraft({
    required String firstName,
    required String lastName,
    required String email,
    required String phone,
  }) = _ContactDraft;
}
