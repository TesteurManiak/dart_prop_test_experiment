import 'dart:math' show Random;

import 'collection_utils.dart'
    show
        generateDistinctNodes,
        pickBiasedLength,
        shrinkChunks,
        shrinkDistinctNodes,
        validateLengthBounds;
import 'shrinkable.dart';
import 'strategy.dart';

/// A [TestStrategy] that generates [Set]s with cardinality in
/// `[minLength, maxLength]` and distinct elements drawn from [elementStrategy].
///
/// Shrinking first reduces set size toward [minLength] and then shrinks
/// individual elements without introducing collisions.
class const SetStrategy<T>(
  final TestStrategy<T> elementStrategy, {
  final int minLength = 0,
  final int maxLength = 20,
  final int maxElementAttempts = 1000,
}) extends TestStrategy<Set<T>> {
  this
    : assert(minLength >= 0, 'minLength should not be negative'),
      assert(maxLength >= 0, 'maxLength should not be negative'),
      assert(
        minLength <= maxLength,
        'minLength should not be greater than maxLength',
      ),
      assert(maxElementAttempts > 0, 'maxElementAttempts must be positive');

  Shrinkable<Set<T>> _buildTree(List<Shrinkable<T>> nodes) =>
      Shrinkable<Set<T>>({for (final node in nodes) node.value}, () sync* {
        for (final shrunkNodes in shrinkChunks(nodes, minLength)) {
          yield _buildTree(shrunkNodes);
        }
        for (final shrunkNodes in shrinkDistinctNodes(nodes)) {
          yield _buildTree(shrunkNodes);
        }
      });

  @override
  Iterable<Shrinkable<Set<T>>> get edgeCases sync* {
    if (minLength == 0) {
      yield _buildTree(const []);
      return;
    }

    final nodes = <Shrinkable<T>>[];
    final seen = <T>{};
    for (final edge in elementStrategy.edgeCases) {
      if (seen.add(edge.value)) {
        nodes.add(edge);
        if (nodes.length == minLength) {
          yield _buildTree(nodes);
          return;
        }
      }
    }
  }

  @override
  Set<T> generate(Random rand) => generateShrinkable(rand).value;

  @override
  Shrinkable<Set<T>> generateShrinkable(Random rand) {
    final targetLength = pickBiasedLength(rand, minLength, maxLength);
    final nodes = generateDistinctNodes(
      rand,
      elementStrategy,
      minLength: minLength,
      targetLength: targetLength,
      maxAttempts: maxElementAttempts,
      collectionName: 'set elements',
    );
    return _buildTree(nodes);
  }

  @override
  Iterable<Set<T>> shrink(Set<T> value) {
    if (value.length < minLength || value.length > maxLength) {
      return const [];
    }
    final nodes = value
        .map((e) => Shrinkable<T>.fromValue(e, elementStrategy.shrink))
        .toList(growable: false);
    return _buildTree(nodes).shrinks.map((node) => node.value);
  }

  @override
  String describeValue(Set<T> value) =>
      '{${value.map(elementStrategy.describeValue).join(', ')}}';
}

/// Returns a strategy generating [Set]s with cardinality in
/// `[minLength, maxLength]` using [elementStrategy].
///
/// Throws an [ArgumentError] if length bounds are invalid or
/// [maxElementAttempts] is not positive.
TestStrategy<Set<T>> setStrategy<T>(
  TestStrategy<T> elementStrategy, {
  int minLength = 0,
  int maxLength = 20,
  int maxElementAttempts = 1000,
}) {
  validateLengthBounds(minLength, maxLength);
  if (maxElementAttempts <= 0) {
    throw ArgumentError.value(
      maxElementAttempts,
      'maxElementAttempts',
      'must be positive',
    );
  }

  return SetStrategy<T>(
    elementStrategy,
    minLength: minLength,
    maxLength: maxLength,
    maxElementAttempts: maxElementAttempts,
  );
}
