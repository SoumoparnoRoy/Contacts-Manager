import 'package:contacts_manager/data/local/app_database.dart';
import 'package:contacts_manager/data/local/contacts_local_data_source.dart';
import 'package:contacts_manager/data/remote/contacts_remote_data_source.dart';
import 'package:contacts_manager/domain/entities/contact.dart';
import 'package:contacts_manager/domain/repositories/contacts_repository.dart';
import 'package:dio/dio.dart';

class ContactsRepositoryImpl implements ContactsRepository {
  ContactsRepositoryImpl(this._remote, this._local);

  final ContactsRemoteDataSource _remote;
  final ContactsLocalDataSource _local;

  CancelToken? _searchToken;

  @override
  Stream<List<Contact>> watchContacts({String query = ''}) => _local
      .watchContacts(query)
      .map((rows) => rows.map(_toEntity).toList(growable: false));

  @override
  Stream<Contact?> watchContact(int id) =>
      _local.watchContact(id).map((row) => row == null ? null : _toEntity(row));

  @override
  Future<bool> loadPage({
    required int skip,
    int limit = ContactsRepository.pageSize,
  }) async {
    final page = await _remote.fetchPage(skip: skip, limit: limit);
    await _local.upsertFromServer(page.users);
    return page.users.isNotEmpty && page.skip + page.users.length < page.total;
  }

  @override
  Future<void> searchRemote(String query) async {
    _searchToken?.cancel();
    final trimmed = query.trim();
    if (trimmed.isEmpty) {
      _searchToken = null;
      return;
    }
    final token = _searchToken = CancelToken();
    final page = await _remote.search(
      trimmed,
      limit: ContactsRepository.pageSize,
      cancelToken: token,
    );
    await _local.upsertFromServer(page.users);
  }

  // Writes never touch the network. The sync engine sees each queue write
  // and carries it to the server.
  @override
  Future<int> createContact(ContactDraft draft) => _local.createContact(draft);

  @override
  Future<void> updateContact(int id, ContactDraft draft) =>
      _local.updateContact(id, draft);

  @override
  Future<void> deleteContact(int id) => _local.deleteContact(id);

  @override
  Future<void> retryFailedSync({int? contactId}) =>
      _local.retryFailed(contactId: contactId);

  @override
  Stream<int> watchFailedSyncCount() => _local.watchFailedCount();

  Contact _toEntity(ContactRow row) => Contact(
    id: row.id,
    firstName: row.firstName,
    lastName: row.lastName,
    email: row.email,
    phone: row.phone,
    image: row.image,
    syncStatus: row.syncStatus,
  );
}
