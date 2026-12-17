import 'package:contacts_manager/domain/entities/contact.dart';
import 'package:contacts_manager/domain/entities/sync_status.dart';
import 'package:contacts_manager/domain/usecases/load_contacts_page.dart';

/// Records the skip of every page asked for and answers with [onLoad].
class FakeLoadContactsPage implements LoadContactsPage {
  FakeLoadContactsPage(this.onLoad);

  Future<bool> Function(int skip) onLoad;
  final calls = <int>[];

  @override
  int get pageSize => 20;

  @override
  Future<bool> call({required int skip}) {
    calls.add(skip);
    return onLoad(skip);
  }
}

Contact contact(
  int id,
  String firstName, {
  String lastName = 'Cook',
  String email = 'someone@example.com',
  String phone = '+1 555 0100',
  SyncStatus syncStatus = SyncStatus.synced,
}) => Contact(
  id: id,
  firstName: firstName,
  lastName: lastName,
  email: email,
  phone: phone,
  image: '',
  syncStatus: syncStatus,
);
