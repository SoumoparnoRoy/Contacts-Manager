import 'package:contacts_manager/domain/repositories/contacts_repository.dart';

class WatchFailedSyncCount {
  const WatchFailedSyncCount(this._repository);

  final ContactsRepository _repository;

  Stream<int> call() => _repository.watchFailedSyncCount();
}
