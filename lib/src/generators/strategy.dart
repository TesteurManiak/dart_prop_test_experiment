import 'dart:async';
import 'dart:math' show Random;

abstract class const TestStrategy<T>() {
  T generate(Random rand);

  /// Yields strictly simpler valid candidates for [value], ordered from most
  /// aggressive shrink (closest to the minimal target) to smallest step.
  ///
  /// Implementations must only yield values within the strategy's valid domain
  /// and must never yield [value] itself so shrinking always terminates.
  Iterable<T> shrink(T value) => const [];

  FutureOr<T> setUp(T value) => value;
  FutureOr<void> tearDown(T value) async {}

  String describeValue(T value) => value.toString().replaceFirst('$T', '');
}
