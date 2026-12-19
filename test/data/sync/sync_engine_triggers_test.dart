import 'dart:async';

import 'package:contacts_manager/data/local/app_database.dart';
import 'package:contacts_manager/data/local/contacts_local_data_source.dart';
import 'package:contacts_manager/data/remote/contacts_remote_data_source.dart';
import 'package:contacts_manager/data/sync/sync_engine.dart';
import 'package:contacts_manager/domain/failure.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import '../../helpers/sync_fakes.dart';

class _MockRemote extends Mock implements ContactsRemoteDataSource {}

class _MockLocal extends Mock implements ContactsLocalDataSource {}

// What makes the engine run a pass on its own. The database is mocked so
// nothing waits on real I/O: testWidgets runs on a fake clock, timers fire on
// tester.pump without real waiting, and the engine reads the same clock.
void main() {
  late _MockRemote remote;
  late FakeNetworkStatus network;
  late SyncEngine engine;

  setUpAll(() {
    registerFallbackValue(<String, Object?>{});
    registerFallbackValue(
      SyncQueueEntry(
        id: 0,
        contactId: 0,
        op: SyncOp.delete,
        attempts: 0,
        createdAt: DateTime(2026),
      ),
    );
  });

  setUp(() {
    remote = _MockRemote();
    when(() => remote.updateUser(any(), any())).thenAnswer((_) async {});
  });

  late _MockLocal mockLocal;
  late StreamController<void> queueWrites;
  late List<SyncQueueEntry> entries;

  SyncQueueEntry update1({int attempts = 0, DateTime? nextAttemptAt}) =>
      SyncQueueEntry(
        id: 1,
        contactId: 1,
        op: SyncOp.update,
        payload: '{"firstName":"Ada"}',
        attempts: attempts,
        nextAttemptAt: nextAttemptAt,
        createdAt: DateTime(2026),
      );

  Future<void> start(WidgetTester tester, {required bool online}) async {
    mockLocal = _MockLocal();
    queueWrites = StreamController<void>.broadcast();
    entries = [];
    when(() => mockLocal.watchQueueWrites())
        .thenAnswer((_) => queueWrites.stream);
    when(() => mockLocal.queueInOrder())
        .thenAnswer((_) async => List.of(entries));
    when(() => mockLocal.queueEntry(any())).thenAnswer(
      (i) async => entries
          .where((e) => e.id == i.positionalArguments.single)
          .firstOrNull,
    );
    when(() => mockLocal.completeEntry(any())).thenAnswer((i) async {
      entries.remove(i.positionalArguments.single);
    });
    network = FakeNetworkStatus(online: online);
    engine = SyncEngine(
      local: mockLocal,
      remote: remote,
      network: network,
      now: () => tester.binding.clock.now(),
      random: TopRandom(),
    )..start();
    await tester.pump();
  }

  // Awaiting the stream cancels in dispose never finishes on the fake clock,
  // so the engine is stopped without waiting; a pump runs what it can.
  Future<void> stop(WidgetTester tester) async {
    unawaited(engine.dispose());
    await tester.pump();
  }

  testWidgets('when the network comes back', (tester) async {
    await start(tester, online: false);
    entries.add(update1());
    queueWrites.add(null);
    await tester.pump();
    verifyNever(() => remote.updateUser(any(), any()));

    network.online = true;
    await tester.pump();

    verify(() => remote.updateUser(1, any())).called(1);
    expect(entries, isEmpty);
    await stop(tester);
  });

  testWidgets('after a local write while online', (tester) async {
    await start(tester, online: true);

    entries.add(update1());
    queueWrites.add(null);
    await tester.pump();

    verify(() => remote.updateUser(1, any())).called(1);
    await stop(tester);
  });

  testWidgets('when a delayed retry falls due', (tester) async {
    await start(tester, online: true);
    final failedAt = tester.binding.clock.now();
    when(
      () => mockLocal.recordFailure(
        any(),
        attempts: any(named: 'attempts'),
        error: any(named: 'error'),
        retryAt: any(named: 'retryAt'),
      ),
    ).thenAnswer((i) async {
      entries[0] = update1(
        attempts: i.namedArguments[#attempts] as int,
        nextAttemptAt: i.namedArguments[#retryAt] as DateTime?,
      );
      return true;
    });
    when(() => remote.updateUser(1, any())).thenThrow(const ServerFailure(503));

    entries.add(update1());
    queueWrites.add(null);
    await tester.pump();
    verify(() => remote.updateUser(1, any())).called(1);
    final due = entries.single.nextAttemptAt!;
    expect(due.microsecondsSinceEpoch % Duration.microsecondsPerSecond, 0);
    expect(due.isBefore(failedAt.add(const Duration(seconds: 2))), isFalse);
    expect(due.isBefore(failedAt.add(const Duration(seconds: 3))), isTrue);

    when(() => remote.updateUser(1, any())).thenAnswer((_) async {});
    await tester.pump(
      due.difference(tester.binding.clock.now()) -
          const Duration(milliseconds: 1),
    );
    verifyNever(() => remote.updateUser(1, any()));

    await tester.pump(const Duration(milliseconds: 1));
    verify(() => remote.updateUser(1, any())).called(1);
    expect(entries, isEmpty);
    await stop(tester);
  });

  testWidgets('not when the failure was never recorded', (tester) async {
    await start(tester, online: true);
    // The entry changed during the push, so the database kept the new
    // content and its fresh start instead of this retry time.
    when(
      () => mockLocal.recordFailure(
        any(),
        attempts: any(named: 'attempts'),
        error: any(named: 'error'),
        retryAt: any(named: 'retryAt'),
      ),
    ).thenAnswer((_) async => false);
    when(() => remote.updateUser(1, any())).thenThrow(const ServerFailure(503));

    entries.add(update1());
    queueWrites.add(null);
    await tester.pump();
    verify(() => remote.updateUser(1, any())).called(1);
    clearInteractions(mockLocal);

    await tester.pump(const Duration(minutes: 2));
    verifyNever(() => mockLocal.queueInOrder());
    await stop(tester);
  });

  testWidgets('nothing is written for a push answered after dispose', (
    tester,
  ) async {
    await start(tester, online: true);
    final answer = Completer<void>();
    when(() => remote.updateUser(1, any())).thenAnswer((_) => answer.future);

    entries.add(update1());
    queueWrites.add(null);
    await tester.pump();
    verify(() => remote.updateUser(1, any())).called(1);

    // As in the provider: dispose isn't awaited.
    unawaited(engine.dispose());
    answer.complete();
    await tester.pump();

    verifyNever(() => mockLocal.completeEntry(any()));
    expect(entries, hasLength(1));
  });
}
