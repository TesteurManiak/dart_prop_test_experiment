import 'dart:math' show Random, min;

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

  int _pickTargetLength(Random rand) {
    if (minLength == maxLength) {
      return minLength;
    }

    final roll = rand.nextInt(100);
    if (roll < 5) {
      return minLength;
    }
    if (roll < 10) {
      return maxLength;
    }
    if (roll < 25) {
      final smallSpan = min(8, maxLength - minLength);
      return minLength + rand.nextInt(smallSpan + 1);
    }
    return minLength + rand.nextInt(maxLength - minLength + 1);
  }

  Shrinkable<List<T>> _buildTree(List<Shrinkable<T>> nodes) =>
      Shrinkable<List<T>>(nodes.map((n) => n.value).toList(), () sync* {
        if (nodes.length > minLength) {
          yield _buildTree(nodes.sublist(0, minLength));

          var chunk = (nodes.length - minLength) ~/ 2;
          if (chunk == 0) {
            chunk = 1;
          }
          while (chunk > 0) {
            for (var i = 0; i + chunk <= nodes.length; i++) {
              if (nodes.length - chunk == minLength &&
                  i + chunk == nodes.length) {
                continue;
              }
              final next = <Shrinkable<T>>[
                ...nodes.sublist(0, i),
                ...nodes.sublist(i + chunk),
              ];
              yield _buildTree(next);
            }
            chunk ~/= 2;
          }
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
    final len = _pickTargetLength(rand);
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
  if (minLength < 0) {
    throw ArgumentError.value(minLength, 'minLength', 'must be non-negative');
  }
  if (maxLength < 0) {
    throw ArgumentError.value(maxLength, 'maxLength', 'must be non-negative');
  }
  if (minLength > maxLength) {
    throw ArgumentError('minLength should not be greater than maxLength');
  }

  return ListStrategy<T>(
    elementStrategy,
    minLength: minLength,
    maxLength: maxLength,
  );
}
