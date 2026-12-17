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

  int _pickTargetLength(Random rand) =>
      pickBiasedLength(rand, minLength, maxLength);

  Shrinkable<Map<K, V>> _buildTree(
    List<(Shrinkable<K>, Shrinkable<V>)> entries,
  ) => Shrinkable<Map<K, V>>(
    {for (final (k, v) in entries) k.value: v.value},
    () sync* {
      for (final shrunkEntries in shrinkChunks(entries, minLength)) {
        yield _buildTree(shrunkEntries);
      }

      final keyNodes = [for (final (k, _) in entries) k];
      for (final shrunkKeys in shrinkDistinctNodes(keyNodes)) {
        yield _buildTree([
          for (var i = 0; i < entries.length; i++)
            (shrunkKeys[i], entries[i].$2),
        ]);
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
    final keyNodes = generateDistinctNodes(
      rand,
      keyStrategy,
      minLength: minLength,
      targetLength: targetLen,
      maxAttempts: maxKeyAttempts,
      collectionName: 'map keys',
    );
    final entries = [
      for (final kNode in keyNodes)
        (kNode, valueStrategy.generateShrinkable(rand)),
    ];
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
  validateLengthBounds(minLength, maxLength);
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
