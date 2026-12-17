import 'dart:math' show Random, min;

import 'shrinkable.dart';
import 'strategy.dart';

/// Validates that [minLength] and [maxLength] are non-negative and ordered.
///
/// Throws an [ArgumentError] if either bound is negative or if [minLength]
/// exceeds [maxLength].
void validateLengthBounds(int minLength, int maxLength) {
  if (minLength < 0) {
    throw ArgumentError.value(minLength, 'minLength', 'must be non-negative');
  }
  if (maxLength < 0) {
    throw ArgumentError.value(maxLength, 'maxLength', 'must be non-negative');
  }
  if (minLength > maxLength) {
    throw ArgumentError('minLength should not be greater than maxLength');
  }
}

/// Picks a length in `[minLength, maxLength]` biased toward boundary and short
/// lengths (5% [minLength], 5% [maxLength], 15% short span, 75% uniform).
int pickBiasedLength(Random rand, int minLength, int maxLength) {
  if (minLength >= maxLength) {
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

/// Yields shorter slices of [items] down to [minLength] via direct truncation
/// followed by binary-halving chunk deletions without duplicating the prefix.
Iterable<List<E>> shrinkChunks<E>(List<E> items, int minLength) sync* {
  if (items.length <= minLength) {
    return;
  }

  yield items.sublist(0, minLength);

  var chunk = (items.length - minLength) ~/ 2;
  if (chunk == 0) {
    chunk = 1;
  }
  while (chunk > 0) {
    for (var i = 0; i + chunk <= items.length; i++) {
      if (items.length - chunk == minLength && i + chunk == items.length) {
        continue;
      }
      yield <E>[...items.sublist(0, i), ...items.sublist(i + chunk)];
    }
    chunk ~/= 2;
  }
}

/// Samples up to [targetLength] distinct [Shrinkable] nodes from [strategy].
///
/// Retries duplicate values up to [maxAttempts] times and throws a [StateError]
/// describing [collectionName] if fewer than [minLength] distinct elements are
/// produced.
List<Shrinkable<T>> generateDistinctNodes<T>(
  Random rand,
  TestStrategy<T> strategy, {
  required int minLength,
  required int targetLength,
  required int maxAttempts,
  required String collectionName,
}) {
  final nodes = <Shrinkable<T>>[];
  final used = <T>{};
  var attempts = 0;

  while (nodes.length < targetLength && attempts < maxAttempts) {
    final node = strategy.generateShrinkable(rand);
    if (used.add(node.value)) {
      nodes.add(node);
    } else {
      attempts++;
    }
  }

  if (nodes.length < minLength) {
    throw StateError(
      'Failed to generate $minLength distinct $collectionName after '
      '$maxAttempts attempts.',
    );
  }

  return nodes;
}

/// Yields single-element shrinks of [nodes] that do not collide with any other
/// element currently in [nodes].
Iterable<List<Shrinkable<T>>> shrinkDistinctNodes<T>(
  List<Shrinkable<T>> nodes,
) sync* {
  for (var i = 0; i < nodes.length; i++) {
    final others = <T>{
      for (var j = 0; j < nodes.length; j++)
        if (j != i) nodes[j].value,
    };
    for (final shrunkNode in nodes[i].shrinks) {
      if (!others.contains(shrunkNode.value)) {
        final next = List<Shrinkable<T>>.of(nodes, growable: false);
        next[i] = shrunkNode;
        yield next;
      }
    }
  }
}
