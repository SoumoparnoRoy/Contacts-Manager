import 'package:contacts_manager/domain/repositories/network_status.dart';

class WatchOnline {
  const WatchOnline(this._networkStatus);

  final NetworkStatus _networkStatus;

  Stream<bool> call() => _networkStatus.watchOnline();
}
