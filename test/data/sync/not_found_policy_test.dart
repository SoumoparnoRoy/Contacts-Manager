import 'package:contacts_manager/data/local/app_database.dart';
import 'package:contacts_manager/data/sync/not_found_policy.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('a 404 on a contact created here counts as synced', () {
    expect(notFoundCountsAsSynced(op: SyncOp.update, contactId: -3), isTrue);
    expect(notFoundCountsAsSynced(op: SyncOp.delete, contactId: -3), isTrue);
  });

  test('a 404 on deleting a server contact counts as synced', () {
    expect(notFoundCountsAsSynced(op: SyncOp.delete, contactId: 5), isTrue);
  });

  test('a 404 on updating a server contact is a failure', () {
    expect(notFoundCountsAsSynced(op: SyncOp.update, contactId: 5), isFalse);
  });
}
