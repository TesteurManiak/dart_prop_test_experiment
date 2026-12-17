import 'dart:async';
import 'dart:math' show Random;

import '../generators/strategy.dart';

/// Runs a property-based test for the given [strategy] and [cb] callback.
///
/// The test will be executed [iterations] times, generating values using the
/// provided [strategy]. An optional [rand] or [seed] can be used to control
/// the randomness of the generated values.
Future<void> forAll<T>(
  TestStrategy<T> strategy,
  FutureOr<void> Function(T value) cb, {
  int iterations = 100,
  Random? rand,
  int? seed,
}) async {
  if (iterations < 0) {
    throw ArgumentError.value(iterations, 'iterations', 'must be non-negative');
  }

  final effectiveRand = rand ?? Random(seed);

  for (var i = 0; i < iterations; i++) {
    final value = strategy.generate(effectiveRand);
    final prepared = await strategy.setUp(value);
    try {
      await cb(prepared);
    } finally {
      await strategy.tearDown(prepared);
    }
  }
}
