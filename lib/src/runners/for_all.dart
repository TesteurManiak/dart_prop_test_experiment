import 'dart:async';
import 'dart:math' show Random;

import '../generators/strategy.dart';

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
