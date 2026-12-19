import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:contacts_manager/data/local/app_database.dart';
import 'package:contacts_manager/data/local/contacts_local_data_source.dart';
import 'package:contacts_manager/data/remote/contacts_remote_data_source.dart';
import 'package:contacts_manager/data/sync/backoff.dart';
import 'package:contacts_manager/data/sync/not_found_policy.dart';
import 'package:contacts_manager/domain/failure.dart';
import 'package:contacts_manager/domain/repositories/network_status.dart';

/// Sends the queue to the server, oldest entry first.
///
/// A pass runs when the network comes back, when the app starts or resumes,
/// after every write to the queue, and when a delayed retry falls due. Only
/// one pass runs at a time.
class SyncEngine {
  SyncEngine({
    required this._local,
    required this._remote,
    required this._network,
    DateTime Function()? now,
    math.Random? random,
  }) : _now = now ?? DateTime.now,
       _random = random ?? math.Random();

  /// Failed pushes before an entry gives up and its contact shows as failed.
  /// With the backoff that is about half a minute of server errors: soon
  /// enough that the user hears about a stuck change while still in the app.
  /// Time spent offline never counts.
  static const maxAttempts = 5;

  final ContactsLocalDataSource _local;
  final ContactsRemoteDataSource _remote;
  final NetworkStatus _network;
  final DateTime Function() _now;
  final math.Random _random;

  final _subscriptions = <StreamSubscription<void>>[];
  Timer? _timer;

  DateTime? _nextDue;

  /// What the device reports; false until the first report arrives.
  bool _online = false;
  bool _disposed = false;
  Future<void>? _running;
  bool _again = false;

  /// Passes in a row cut short by a request that couldn't connect while the
  /// device reported a network (a captive portal, a router with no uplink).
  /// Nothing tells the app when that clears, so it tries again on a backoff.
  int _unreachable = 0;

  void start() {
    _subscriptions
      ..add(
        _network.watchOnline().listen(
          _onNetwork,
          // If the platform can't say, assume a network and let the requests
          // decide: one that can't connect still ends the pass as offline.
          onError: (Object _) => _onNetwork(true),
        ),
      )
      ..add(_local.watchQueueWrites().listen((_) => unawaited(sync())));
  }

  void _onNetwork(bool online) {
    final cameBack = online && !_online;
    _online = online;
    if (cameBack) {
      _unreachable = 0;
      unawaited(sync());
    } else if (!online) {
      _timer?.cancel();
    }
  }

  /// Completes once every change requested so far has had its turn: a call
  /// during a pass gets one more pass after it, so a write landing mid-pass
  /// isn't missed. Does nothing while the device reports no network.
  Future<void> sync() {
    if (!_online) return Future.value();
    _again = true;
    return _running ??= _drain();
  }

  Future<void> _drain() async {
    try {
      while (_again && _online) {
        _again = false;
        await _pass();
      }
    } finally {
      _running = null;
    }
  }

  /// Stops after the push in flight, if any. A push whose answer arrives
  /// after this writes nothing, so a caller that can't wait for the returned
  /// future can still close the database straight away.
  Future<void> dispose() async {
    _disposed = true;
    _online = false;
    _timer?.cancel();
    for (final subscription in _subscriptions) {
      await subscription.cancel();
    }
    await _running;
  }

  Future<void> _pass() async {
    _timer?.cancel();
    _nextDue = null;
    for (final listed in await _local.queueInOrder()) {
      if (!_online) return;
      if (listed.attempts >= maxAttempts) continue;
      // Read again: the user may have changed or dropped it since the list
      // was taken, and the push must carry what the queue holds now.
      final entry = await _local.queueEntry(listed.id);
      if (entry == null || entry.attempts >= maxAttempts) continue;

      final due = entry.nextAttemptAt;
      if (due != null && due.isAfter(_now())) {
        _noteDue(due);
        continue;
      }

      if (!await _push(entry)) {
        // Every later entry would fail the same way, and none of this counts
        // against their retries.
        _unreachable++;
        _schedule(_now().add(backoffDelay(_unreachable, _random)));
        return;
      }
    }
    _unreachable = 0;
    if (_nextDue case final due?) _schedule(due);
  }

  void _noteDue(DateTime due) {
    final earliest = _nextDue;
    if (earliest == null || due.isBefore(earliest)) _nextDue = due;
  }

  /// False when the server couldn't be reached, which ends the pass.
  Future<bool> _push(SyncQueueEntry entry) async {
    Failure? failure;
    try {
      switch (entry.op) {
        case SyncOp.create:
          await _remote.createUser(_body(entry));
        case SyncOp.update:
          await _remote.updateUser(entry.contactId, _body(entry));
        case SyncOp.delete:
          await _remote.deleteUser(entry.contactId);
      }
    } on Failure catch (caught) {
      failure = caught;
    }
    // Disposed while the request was out: the database may already be shut.
    if (_disposed) return false;
    switch (failure) {
      case null:
        await _local.completeEntry(entry);
      case NetworkFailure() || TimeoutFailure() || CancelledFailure():
        return false;
      case NotFoundFailure():
        if (notFoundCountsAsSynced(op: entry.op, contactId: entry.contactId)) {
          await _local.completeEntry(entry);
        } else {
          await _giveUp(entry, 'not found');
        }
      case ServerFailure(:final statusCode):
        if (statusCode != null && _wontChangeOnRetry(statusCode)) {
          await _giveUp(entry, 'rejected ($statusCode)');
        } else {
          await _retryLater(entry, 'server error ($statusCode)');
        }
      case final other:
        await _retryLater(entry, other.runtimeType.toString());
    }
    return true;
  }

  /// A 4xx says the request itself is wrong, so sending it again can't help.
  /// 408 and 429 are the exceptions: the server asks to try again later.
  static bool _wontChangeOnRetry(int status) =>
      status >= 400 && status < 500 && status != 408 && status != 429;

  Future<void> _retryLater(SyncQueueEntry entry, String error) async {
    final attempts = entry.attempts + 1;
    final retryAt = attempts >= maxAttempts
        ? null
        : _wholeSecondUp(_now().add(backoffDelay(attempts, _random)));
    final written = await _local.recordFailure(
      entry,
      attempts: attempts,
      error: error,
      retryAt: retryAt,
    );
    // Not written means the entry changed during the push and starts again
    // with no wait; the write that changed it already asked for a pass.
    if (written && retryAt != null) _noteDue(retryAt);
  }

  /// The database keeps whole seconds and drops the rest, so a time stored
  /// as it is would read back up to a second early and a pass started by
  /// something else would retry before the backoff ran out.
  static DateTime _wholeSecondUp(DateTime at) {
    final past = at.microsecondsSinceEpoch % Duration.microsecondsPerSecond;
    return past == 0
        ? at
        : at.add(Duration(microseconds: Duration.microsecondsPerSecond - past));
  }

  Future<void> _giveUp(SyncQueueEntry entry, String error) => _local
      .recordFailure(entry, attempts: maxAttempts, error: error, retryAt: null);

  void _schedule(DateTime at) {
    _timer?.cancel();
    // A pass that ends after dispose leaves nothing behind to fire.
    if (_disposed) return;
    final wait = at.difference(_now());
    _timer = Timer(
      wait.isNegative ? Duration.zero : wait,
      () => unawaited(sync()),
    );
  }

  static Map<String, Object?> _body(SyncQueueEntry entry) =>
      jsonDecode(entry.payload!) as Map<String, Object?>;
}
