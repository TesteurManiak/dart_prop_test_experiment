import 'dart:async';
import 'dart:math' show Random;

import '../generators/shrinkable.dart';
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
    this.shrinkEvaluations = 0,
    this.shrinkBudgetExhausted = false,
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
  final int shrinkEvaluations;
  final bool shrinkBudgetExhausted;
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
    buffer.writeln('  Original failing value: $originalDescription');
    buffer.writeln(
      '  Shrinking: $shrinkSteps step(s) across $shrinkEvaluations '
      'evaluation(s) (budget exhausted: $shrinkBudgetExhausted)',
    );
    if (seed != null) {
      buffer.writeln('  Replay: pass `seed: $seed` to forAll / forAllWidgets');
    }
    buffer.write('  Cause: $cause');
    return buffer.toString();
  }
}

/// Runs a property-based test for the given [strategy] and [cb] callback.
///
/// The test will be executed [iterations] times, starting with up to half of
/// [iterations] deterministic [TestStrategy.edgeCases] when [includeEdgeCases]
/// is `true`, then generating values using [strategy]. When an iteration fails,
/// the generated [Shrinkable] rose tree is searched greedily up to [maxShrinks]
/// steps, [maxShrinkEvaluations] candidate evaluations, and optional
/// [shrinkTimeout] duration before throwing a [PropertyFailure].
///
/// Unless a custom [rand] is provided, an explicit [seed] (or an auto-generated
/// 31-bit seed when omitted) is used and recorded on any thrown
/// [PropertyFailure] for deterministic replay.
Future<void> forAll<T>(
  TestStrategy<T> strategy,
  FutureOr<void> Function(T value) cb, {
  int iterations = 100,
  int maxShrinks = 100,
  int maxShrinkEvaluations = 1000,
  Duration? shrinkTimeout,
  bool includeEdgeCases = true,
  Random? rand,
  int? seed,
}) async {
  if (iterations < 0) {
    throw ArgumentError.value(iterations, 'iterations', 'must be non-negative');
  }
  if (maxShrinks < 0) {
    throw ArgumentError.value(maxShrinks, 'maxShrinks', 'must be non-negative');
  }
  if (maxShrinkEvaluations < 0) {
    throw ArgumentError.value(
      maxShrinkEvaluations,
      'maxShrinkEvaluations',
      'must be non-negative',
    );
  }
  if (shrinkTimeout != null && shrinkTimeout.isNegative) {
    throw ArgumentError.value(
      shrinkTimeout,
      'shrinkTimeout',
      'must not be negative',
    );
  }
  if (rand != null && seed != null) {
    throw ArgumentError('Cannot provide both rand and seed.');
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

  final int? effectiveSeed = rand != null
      ? null
      : (seed ?? Random().nextInt(0x7fffffff));
  final effectiveRand = rand ?? Random(effectiveSeed);

  final List<Shrinkable<T>> edgeCaseNodes = includeEdgeCases && iterations > 0
      ? strategy.edgeCases.take(iterations ~/ 2).toList(growable: false)
      : const [];

  for (var i = 0; i < iterations; i++) {
    final rootNode = i < edgeCaseNodes.length
        ? edgeCaseNodes[i]
        : strategy.generateShrinkable(effectiveRand);
    final initialFailure = await runCandidate(rootNode.value);
    if (initialFailure == null) {
      continue;
    }

    var currentNode = rootNode;
    var lastFailure = initialFailure;
    var shrinkSteps = 0;
    var shrinkEvaluations = 0;
    var shrinkBudgetExhausted = false;
    final shrinkStopwatch = shrinkTimeout != null
        ? (Stopwatch()..start())
        : null;

    bool isShrinkBudgetExhausted() =>
        shrinkSteps >= maxShrinks ||
        shrinkEvaluations >= maxShrinkEvaluations ||
        (shrinkStopwatch != null && shrinkStopwatch.elapsed >= shrinkTimeout!);

    while (true) {
      final iterator = currentNode.shrinks.iterator;
      if (!iterator.moveNext()) {
        break;
      }
      if (isShrinkBudgetExhausted()) {
        shrinkBudgetExhausted = true;
        break;
      }

      var shrunk = false;
      while (true) {
        final candidateNode = iterator.current;
        shrinkEvaluations++;
        final candidateFailure = await runCandidate(candidateNode.value);
        if (candidateFailure != null) {
          currentNode = candidateNode;
          lastFailure = candidateFailure;
          shrinkSteps++;
          shrunk = true;
          break;
        }
        if (!iterator.moveNext()) {
          break;
        }
        if (isShrinkBudgetExhausted()) {
          shrinkBudgetExhausted = true;
          break;
        }
      }

      if (!shrunk || shrinkBudgetExhausted) {
        break;
      }
    }

    Error.throwWithStackTrace(
      PropertyFailure<T>(
        originalValue: rootNode.value,
        shrunkValue: currentNode.value,
        originalDescription: strategy.describeValue(rootNode.value),
        shrunkDescription: strategy.describeValue(currentNode.value),
        iteration: i,
        shrinkSteps: shrinkSteps,
        shrinkEvaluations: shrinkEvaluations,
        shrinkBudgetExhausted: shrinkBudgetExhausted,
        seed: effectiveSeed,
        cause: lastFailure.error,
        causeStackTrace: lastFailure.stackTrace,
      ),
      lastFailure.stackTrace,
    );
  }
}
