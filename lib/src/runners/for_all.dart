import 'dart:async';
import 'dart:math' show Random;

import '../generators/strategy.dart';

/// Exception thrown when a property-based test fails in [forAll].
///
/// Captures both the [originalValue] that triggered the failure and the
/// minimal [shrunkValue] found after [shrinkSteps] successful shrink steps.
class PropertyFailure<T> implements Exception {
  const PropertyFailure({
    required this.originalValue,
    required this.shrunkValue,
    required this.originalDescription,
    required this.shrunkDescription,
    required this.iteration,
    required this.shrinkSteps,
    required this.cause,
    required this.causeStackTrace,
    this.seed,
  });

  final T originalValue;
  final T shrunkValue;
  final String originalDescription;
  final String shrunkDescription;
  final int iteration;
  final int shrinkSteps;
  final int? seed;
  final Object cause;
  final StackTrace causeStackTrace;

  @override
  String toString() {
    final buffer = StringBuffer(
      'PropertyFailure after ${iteration + 1} iteration(s)',
    );
    if (seed != null) {
      buffer.write(' (seed: $seed)');
    }
    buffer.writeln(':');
    buffer.writeln('  Minimal counterexample: $shrunkDescription');
    if (shrinkSteps > 0) {
      buffer.writeln(
        '  Original failing value: $originalDescription '
        '(shrunk in $shrinkSteps step(s))',
      );
    }
    buffer.write('  Cause: $cause');
    return buffer.toString();
  }
}

/// Runs a property-based test for the given [strategy] and [cb] callback.
///
/// The test will be executed [iterations] times, generating values using the
/// provided [strategy]. When an iteration fails, [strategy.shrink] is searched
/// greedily up to [maxShrinks] steps to minimize the failing input before
/// throwing a [PropertyFailure].
Future<void> forAll<T>(
  TestStrategy<T> strategy,
  FutureOr<void> Function(T value) cb, {
  int iterations = 100,
  int maxShrinks = 100,
  Random? rand,
  int? seed,
}) async {
  if (iterations < 0) {
    throw ArgumentError.value(iterations, 'iterations', 'must be non-negative');
  }
  if (maxShrinks < 0) {
    throw ArgumentError.value(maxShrinks, 'maxShrinks', 'must be non-negative');
  }

  Future<({Object error, StackTrace stackTrace})?> runCandidate(
    T rawValue,
  ) async {
    final prepared = await strategy.setUp(rawValue);
    try {
      await cb(prepared);
      return null;
    } catch (error, stackTrace) {
      return (error: error, stackTrace: stackTrace);
    } finally {
      await strategy.tearDown(prepared);
    }
  }

  final effectiveRand = rand ?? Random(seed);

  for (var i = 0; i < iterations; i++) {
    final initialValue = strategy.generate(effectiveRand);
    final initialFailure = await runCandidate(initialValue);
    if (initialFailure == null) {
      continue;
    }

    var smallestValue = initialValue;
    var lastFailure = initialFailure;
    var shrinkSteps = 0;

    while (shrinkSteps < maxShrinks) {
      var shrunk = false;
      for (final candidate in strategy.shrink(smallestValue)) {
        final candidateFailure = await runCandidate(candidate);
        if (candidateFailure != null) {
          smallestValue = candidate;
          lastFailure = candidateFailure;
          shrinkSteps++;
          shrunk = true;
          break;
        }
      }
      if (!shrunk) {
        break;
      }
    }

    Error.throwWithStackTrace(
      PropertyFailure<T>(
        originalValue: initialValue,
        shrunkValue: smallestValue,
        originalDescription: strategy.describeValue(initialValue),
        shrunkDescription: strategy.describeValue(smallestValue),
        iteration: i,
        shrinkSteps: shrinkSteps,
        seed: seed,
        cause: lastFailure.error,
        causeStackTrace: lastFailure.stackTrace,
      ),
      lastFailure.stackTrace,
    );
  }
}
