import 'dart:math' as math;

import 'package:contacts_manager/data/sync/backoff.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/sync_fakes.dart';

/// Always picks the bottom of the jitter range.
class _BottomRandom implements math.Random {
  @override
  int nextInt(int max) => 0;

  @override
  double nextDouble() => throw UnimplementedError();

  @override
  bool nextBool() => throw UnimplementedError();
}

void main() {
  test('doubles from two seconds up to the one-minute cap', () {
    final delays = [
      for (var retry = 1; retry <= 7; retry++) backoffDelay(retry, TopRandom()),
    ];
    expect(delays.map((d) => d.inSeconds), [2, 4, 8, 16, 32, 60, 60]);
  });

  test('jitter stays in the upper half of each step', () {
    expect(backoffDelay(3, _BottomRandom()), const Duration(seconds: 4));
    expect(backoffDelay(3, TopRandom()), const Duration(seconds: 8));

    final random = math.Random(7);
    for (var i = 0; i < 200; i++) {
      final delay = backoffDelay(4, random);
      expect(delay, greaterThanOrEqualTo(const Duration(seconds: 8)));
      expect(delay, lessThanOrEqualTo(const Duration(seconds: 16)));
    }
  });

  test('a very high retry count stays at the cap', () {
    expect(backoffDelay(1000, TopRandom()), const Duration(minutes: 1));
  });
}
