import 'dart:async';
import 'dart:math' show Random;

import 'shrinkable.dart';

abstract class const TestStrategy<T>() {
  T generate(Random rand);

  /// Yields strictly simpler valid candidates for [value], ordered from most
  /// aggressive shrink (closest to the minimal target) to smallest step.
  ///
  /// Implementations must only yield values within the strategy's valid domain
  /// and must never yield [value] itself so shrinking always terminates.
  Iterable<T> shrink(T value) => const [];

  /// Generates a lazy [Shrinkable] rose tree for a single candidate value.
  Shrinkable<T> generateShrinkable(Random rand) =>
      Shrinkable.fromValue(generate(rand), shrink);

  /// Deterministic boundary [Shrinkable] trees tested before random generation
  /// when `includeEdgeCases` is enabled in `forAll` / `forAllWidgets`.
  Iterable<Shrinkable<T>> get edgeCases => const [];

  FutureOr<T> setUp(T value) => value;
  FutureOr<void> tearDown(T value) async {}

  String describeValue(T value) => value.toString();

  /// Returns a strategy that transforms generated values with [transform]
  /// while preserving the underlying shrink tree.
  TestStrategy<R> map<R>(R Function(T value) transform) =>
      _MappedStrategy<T, R>(this, transform);

  /// Returns a strategy that only yields values matching [predicate].
  ///
  /// Retries generation up to [maxAttempts] times before throwing a
  /// [StateError].
  TestStrategy<T> where(
    bool Function(T value) predicate, {
    int maxAttempts = 1000,
  }) {
    if (maxAttempts <= 0) {
      throw ArgumentError.value(maxAttempts, 'maxAttempts', 'must be positive');
    }
    return _FilteredStrategy<T>(this, predicate, maxAttempts: maxAttempts);
  }

  /// Returns a strategy that sequences a dependent inner strategy produced by
  /// [transform], shrinking outer values first and inner values second.
  TestStrategy<R> flatMap<R>(TestStrategy<R> Function(T value) transform) =>
      _FlatMappedStrategy<T, R>(this, transform);
}

class _MappedStrategy<T, R>(
  final TestStrategy<T> _source,
  final R Function(T value) _transform,
) extends TestStrategy<R> {
  @override
  R generate(Random rand) => _transform(_source.generate(rand));

  @override
  Shrinkable<R> generateShrinkable(Random rand) =>
      _source.generateShrinkable(rand).map(_transform);

  @override
  Iterable<Shrinkable<R>> get edgeCases =>
      _source.edgeCases.map((node) => node.map(_transform));
}

class _FilteredStrategy<T>(
  final TestStrategy<T> _source,
  final bool Function(T value) _predicate, {
  required final int maxAttempts,
}) extends TestStrategy<T> {
  final int _maxAttempts = maxAttempts;

  @override
  T generate(Random rand) => generateShrinkable(rand).value;

  @override
  Iterable<T> shrink(T value) {
    if (!_predicate(value)) {
      return const [];
    }
    final filtered = Shrinkable.fromValue(
      value,
      _source.shrink,
    ).filter(_predicate);
    return filtered == null
        ? const []
        : filtered.shrinks.map((node) => node.value);
  }

  @override
  Shrinkable<T> generateShrinkable(Random rand) {
    for (var attempt = 0; attempt < _maxAttempts; attempt++) {
      final candidate = _source.generateShrinkable(rand).filter(_predicate);
      if (candidate != null) {
        return candidate;
      }
    }
    throw StateError(
      'Failed to generate a value matching predicate after '
      '$_maxAttempts attempts.',
    );
  }

  @override
  Iterable<Shrinkable<T>> get edgeCases sync* {
    for (final node in _source.edgeCases) {
      final filtered = node.filter(_predicate);
      if (filtered != null) {
        yield filtered;
      }
    }
  }

  @override
  FutureOr<T> setUp(T value) => _source.setUp(value);

  @override
  FutureOr<void> tearDown(T value) => _source.tearDown(value);

  @override
  String describeValue(T value) => _source.describeValue(value);
}

class _FlatMappedStrategy<T, R>(
  final TestStrategy<T> _source,
  final TestStrategy<R> Function(T value) _transform,
) extends TestStrategy<R> {
  @override
  R generate(Random rand) => generateShrinkable(rand).value;

  @override
  Shrinkable<R> generateShrinkable(Random rand) {
    final outerNode = _source.generateShrinkable(rand);
    final innerSeed = rand.nextInt(0x7fffffff);
    return _bind(outerNode, innerSeed);
  }

  @override
  Iterable<Shrinkable<R>> get edgeCases =>
      _source.edgeCases.take(4).map((outerEdge) => _bind(outerEdge, 0));

  Shrinkable<R> _bind(Shrinkable<T> outer, int innerSeed) {
    final innerTree = _transform(outer.value)
        .generateShrinkable(Random(innerSeed));
    return Shrinkable<R>(
      innerTree.value,
      () => outer.shrinks
          .map((shrunkOuter) => _bind(shrunkOuter, innerSeed))
          .followedBy(innerTree.shrinks),
    );
  }
}
