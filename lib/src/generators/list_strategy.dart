import 'dart:math' show Random;

import 'collection_utils.dart'
    show pickBiasedLength, shrinkChunks, validateLengthBounds;
import 'shrinkable.dart';
import 'strategy.dart';

/// A [TestStrategy] that generates growable [List]s of length in
/// `[minLength, maxLength]` with elements drawn from [elementStrategy].
///
/// Shrinking first reduces list length toward [minLength] (direct truncation
/// followed by binary-halving chunk deletion) and then shrinks individual
/// elements via their [Shrinkable] rose trees.
class const ListStrategy<T>(
  final TestStrategy<T> elementStrategy, {
  final int minLength = 0,
  final int maxLength = 20,
}) extends TestStrategy<List<T>> {
  this
    : assert(minLength >= 0, 'minLength should not be negative'),
      assert(maxLength >= 0, 'maxLength should not be negative'),
      assert(
        minLength <= maxLength,
        'minLength should not be greater than maxLength',
      );

  Shrinkable<List<T>> _buildTree(List<Shrinkable<T>> nodes) =>
      Shrinkable<List<T>>(nodes.map((n) => n.value).toList(), () sync* {
        for (final shrunkNodes in shrinkChunks(nodes, minLength)) {
          yield _buildTree(shrunkNodes);
        }

        for (var i = 0; i < nodes.length; i++) {
          for (final shrunkNode in nodes[i].shrinks) {
            final next = List<Shrinkable<T>>.of(nodes, growable: false);
            next[i] = shrunkNode;
            yield _buildTree(next);
          }
        }
      });

  @override
  Iterable<Shrinkable<List<T>>> get edgeCases sync* {
    if (minLength == 0) {
      yield _buildTree(const []);
      return;
    }

    final elementEdgeIt = elementStrategy.edgeCases.iterator;
    if (elementEdgeIt.moveNext()) {
      yield _buildTree(
        List<Shrinkable<T>>.filled(minLength, elementEdgeIt.current),
      );
    }
  }

  @override
  List<T> generate(Random rand) => generateShrinkable(rand).value;

  @override
  Shrinkable<List<T>> generateShrinkable(Random rand) {
    final len = pickBiasedLength(rand, minLength, maxLength);
    final nodes = List<Shrinkable<T>>.generate(
      len,
      (_) => elementStrategy.generateShrinkable(rand),
      growable: false,
    );
    return _buildTree(nodes);
  }

  @override
  Iterable<List<T>> shrink(List<T> value) {
    if (value.length < minLength || value.length > maxLength) {
      return const [];
    }
    final nodes = value
        .map((e) => Shrinkable<T>.fromValue(e, elementStrategy.shrink))
        .toList(growable: false);
    return _buildTree(nodes).shrinks.map((node) => node.value);
  }

  @override
  String describeValue(List<T> value) =>
      '[${value.map(elementStrategy.describeValue).join(', ')}]';
}

/// Returns a strategy generating [List]s of length in `[minLength, maxLength]`
/// with elements from [elementStrategy].
TestStrategy<List<T>> listStrategy<T>(
  TestStrategy<T> elementStrategy, {
  int minLength = 0,
  int maxLength = 20,
}) {
  validateLengthBounds(minLength, maxLength);

  return ListStrategy<T>(
    elementStrategy,
    minLength: minLength,
    maxLength: maxLength,
  );
}
