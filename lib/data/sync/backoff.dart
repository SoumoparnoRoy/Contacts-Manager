import 'dart:math' as math;

/// The wait before retry number [retry] (1 for the first): [base] doubled up
/// to [cap], so a failing server isn't hit in a tight loop, then a random
/// point in the upper half, so devices that failed together don't all retry
/// at the same instant and no retry comes almost at once.
Duration backoffDelay(
  int retry,
  math.Random random, {
  Duration base = const Duration(seconds: 2),
  Duration cap = const Duration(minutes: 1),
}) {
  // Only stops the shift overflowing; the cap won long before.
  final doubled = base * (1 << (math.min(retry, 17) - 1));
  final ceiling = doubled > cap ? cap : doubled;
  final half = ceiling.inMilliseconds ~/ 2;
  return Duration(milliseconds: half + random.nextInt(half + 1));
}
