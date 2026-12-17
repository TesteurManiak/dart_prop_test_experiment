import 'dart:math' show Random, min;

import 'shrinkable.dart';
import 'strategy.dart';

/// A [TestStrategy] that generates [Map]s with entry count in
/// `[minLength, maxLength]`, distinct keys from [keyStrategy], and values from
/// [valueStrategy].
///
/// Shrinking first reduces entry count toward [minLength], then shrinks keys
/// without introducing key collisions, and finally shrinks values.
class const MapStrategy<K, V>(
  final TestStrategy<K> keyStrategy,
  final TestStrategy<V> valueStrategy, {
  final int minLength = 0,
  final int maxLength = 20,
  final int maxKeyAttempts = 1000,
}) extends TestStrategy<Map<K, V>> {
  this
    : assert(minLength >= 0, 'minLength should not be negative'),
      assert(maxLength >= 0, 'maxLength should not be negative'),
      assert(
        minLength <= maxLength,
        'minLength should not be greater than maxLength',
      ),
      assert(maxKeyAttempts > 0, 'maxKeyAttempts must be positive');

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

  Shrinkable<Map<K, V>> _buildTree(
    List<(Shrinkable<K>, Shrinkable<V>)> entries,
  ) => Shrinkable<Map<K, V>>(
    {for (final (k, v) in entries) k.value: v.value},
    () sync* {
      if (entries.length > minLength) {
        yield _buildTree(entries.sublist(0, minLength));

        var chunk = (entries.length - minLength) ~/ 2;
        if (chunk == 0) {
          chunk = 1;
        }
        while (chunk > 0) {
          for (var i = 0; i + chunk <= entries.length; i++) {
            if (entries.length - chunk == minLength &&
                i + chunk == entries.length) {
              continue;
            }
            final next = <(Shrinkable<K>, Shrinkable<V>)>[
              ...entries.sublist(0, i),
              ...entries.sublist(i + chunk),
            ];
            yield _buildTree(next);
          }
          chunk ~/= 2;
        }
      }

      for (var i = 0; i < entries.length; i++) {
        final otherKeys = <K>{
          for (var j = 0; j < entries.length; j++)
            if (j != i) entries[j].$1.value,
        };
        for (final shrunkK in entries[i].$1.shrinks) {
          if (!otherKeys.contains(shrunkK.value)) {
            final next = List<(Shrinkable<K>, Shrinkable<V>)>.of(
              entries,
              growable: false,
            );
            next[i] = (shrunkK, entries[i].$2);
            yield _buildTree(next);
          }
        }
      }

      for (var i = 0; i < entries.length; i++) {
        for (final shrunkV in entries[i].$2.shrinks) {
          final next = List<(Shrinkable<K>, Shrinkable<V>)>.of(
            entries,
            growable: false,
          );
          next[i] = (entries[i].$1, shrunkV);
          yield _buildTree(next);
        }
      }
    },
  );

  @override
  Iterable<Shrinkable<Map<K, V>>> get edgeCases sync* {
    if (minLength == 0) {
      yield _buildTree(const []);
    }
  }

  @override
  Map<K, V> generate(Random rand) => generateShrinkable(rand).value;

  @override
  Shrinkable<Map<K, V>> generateShrinkable(Random rand) {
    final targetLen = _pickTargetLength(rand);
    final entries = <(Shrinkable<K>, Shrinkable<V>)>[];
    final usedKeys = <K>{};
    var attempts = 0;

    while (entries.length < targetLen && attempts < maxKeyAttempts) {
      final kNode = keyStrategy.generateShrinkable(rand);
      if (usedKeys.add(kNode.value)) {
        final vNode = valueStrategy.generateShrinkable(rand);
        entries.add((kNode, vNode));
      } else {
        attempts++;
      }
    }

    if (entries.length < minLength) {
      throw StateError(
        'Failed to generate $minLength distinct map keys after '
        '$maxKeyAttempts attempts.',
      );
    }

    return _buildTree(entries);
  }

  @override
  Iterable<Map<K, V>> shrink(Map<K, V> value) {
    if (value.length < minLength || value.length > maxLength) {
      return const [];
    }
    final entries = [
      for (final entry in value.entries)
        (
          Shrinkable<K>.fromValue(entry.key, keyStrategy.shrink),
          Shrinkable<V>.fromValue(entry.value, valueStrategy.shrink),
        ),
    ];
    return _buildTree(entries).shrinks.map((node) => node.value);
  }

  @override
  String describeValue(Map<K, V> value) =>
      '{${value.entries.map((e) => '${keyStrategy.describeValue(e.key)}: ${valueStrategy.describeValue(e.value)}').join(', ')}}';
}

/// Returns a strategy generating [Map]s with entry count in
/// `[minLength, maxLength]` using [keyStrategy] and [valueStrategy].
TestStrategy<Map<K, V>> mapStrategy<K, V>(
  TestStrategy<K> keyStrategy,
  TestStrategy<V> valueStrategy, {
  int minLength = 0,
  int maxLength = 20,
  int maxKeyAttempts = 1000,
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
  if (maxKeyAttempts <= 0) {
    throw ArgumentError.value(
      maxKeyAttempts,
      'maxKeyAttempts',
      'must be positive',
    );
  }

  return MapStrategy<K, V>(
    keyStrategy,
    valueStrategy,
    minLength: minLength,
    maxLength: maxLength,
    maxKeyAttempts: maxKeyAttempts,
  );
}
