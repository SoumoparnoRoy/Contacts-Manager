import 'package:contacts_manager/data/local/app_database.dart';

/// dummyjson never stores creates (each comes back as id 209), so updating or
/// deleting a contact made here always gets a 404. A 404 on a delete means the
/// record is already gone. Only a 404 updating a server contact is a real
/// failure, and retrying won't fix it.
bool notFoundCountsAsSynced({required SyncOp op, required int contactId}) =>
    contactId < 0 || op == SyncOp.delete;
