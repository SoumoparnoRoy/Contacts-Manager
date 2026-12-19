import 'dart:async';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:contacts_manager/domain/repositories/network_status.dart';

class ConnectivityNetworkStatus implements NetworkStatus {
  ConnectivityNetworkStatus(this._connectivity);

  final Connectivity _connectivity;

  @override
  Stream<bool> watchOnline() {
    final controller = StreamController<bool>();
    StreamSubscription<List<ConnectivityResult>>? changes;
    controller
      ..onListen = () {
        // Listening before the first check, so a change during it isn't lost.
        changes = _connectivity.onConnectivityChanged.listen(
          (results) => controller.add(_hasNetwork(results)),
          onError: controller.addError,
        );
        _connectivity.checkConnectivity().then((results) {
          if (!controller.isClosed) controller.add(_hasNetwork(results));
        }, onError: controller.addError);
      }
      ..onCancel = () => changes?.cancel();
    return controller.stream.distinct();
  }

  static bool _hasNetwork(List<ConnectivityResult> results) =>
      results.any((r) => r != ConnectivityResult.none);
}
