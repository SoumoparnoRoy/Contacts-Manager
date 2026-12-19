import 'dart:async';
import 'dart:math' as math;

import 'package:contacts_manager/data/sync/sync_engine.dart';
import 'package:contacts_manager/domain/repositories/network_status.dart';
import 'package:mocktail/mocktail.dart';

/// The device's network as a test sets it.
class FakeNetworkStatus implements NetworkStatus {
  FakeNetworkStatus({this._online = false});

  bool _online;
  final _changes = StreamController<bool>.broadcast();

  set online(bool value) {
    _online = value;
    _changes.add(value);
  }

  @override
  Stream<bool> watchOnline() {
    StreamSubscription<bool>? changes;
    late final StreamController<bool> controller;
    controller = StreamController<bool>(
      onListen: () {
        controller.add(_online);
        changes = _changes.stream.listen(controller.add);
      },
      onCancel: () => changes?.cancel(),
    );
    return controller.stream;
  }
}

/// Stands in for the engine in screen tests that don't use a real database.
class IdleSyncEngine extends Fake implements SyncEngine {}

/// Always picks the top of the backoff's jitter range, so a delay is exactly
/// the doubled base.
class TopRandom implements math.Random {
  @override
  int nextInt(int max) => max - 1;

  @override
  double nextDouble() => throw UnimplementedError();

  @override
  bool nextBool() => throw UnimplementedError();
}
