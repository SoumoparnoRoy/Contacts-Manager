import 'package:contacts_manager/domain/entities/contact.dart';

/// The app's only way to contacts. Reads come from the local database;
/// network calls only fill that database.
///
/// Methods that reach the network throw a `Failure` from
/// `domain/failure.dart`.
abstract interface class ContactsRepository {
  static const pageSize = 20;

  /// Contacts that aren't deleted, filtered when [query] isn't empty by name
  /// or by the email before its @ (the whole email if [query] has an @). Sorted by first then last name; names that don't start with
  /// an ASCII letter come last.
  Stream<List<Contact>> watchContacts({String query = ''});

  /// Emits null while the contact doesn't exist or is deleted.
  Stream<Contact?> watchContact(int id);

  /// Fetches one page from the server and stores it. Rows with local changes
  /// are left alone. Returns whether the server has more pages.
  Future<bool> loadPage({required int skip, int limit = pageSize});

  /// Fetches the server's matches for [query] and stores them, so they show up
  /// in [watchContacts]. A newer call cancels one still in flight, which then
  /// throws `CancelledFailure`.
  Future<void> searchRemote(String query);

  /// Saves the contact locally and queues it for sync. Returns its local id.
  Future<int> createContact(ContactDraft draft);

  Future<void> updateContact(int id, ContactDraft draft);

  Future<void> deleteContact(int id);

  /// Gives changes that stopped retrying another set of retries:
  /// [contactId]'s, or every failed one when it is null.
  Future<void> retryFailedSync({int? contactId});

  /// How many contacts have a change that stopped retrying, deleted ones
  /// included.
  Stream<int> watchFailedSyncCount();
}
