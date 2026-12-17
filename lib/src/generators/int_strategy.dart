import 'dart:math' show Random;

import 'shrinkable.dart';
import 'strategy.dart';

class const IntStrategy({final int min = -1000, final int max = 1000})
    extends TestStrategy<int> {
  this : assert(min <= max, 'min should not be greater than max');

  @override
  Iterable<Shrinkable<int>> get edgeCases sync* {
    final candidates = [
      0,
      1,
      -1,
      min,
      max,
      if (min < max) min + 1,
      if (min < max) max - 1,
    ];
    final seen = <int>{};
    for (final value in candidates) {
      if (value >= min && value <= max && seen.add(value)) {
        yield Shrinkable.fromValue(value, shrink);
      }
    }
  }

  @override
  int generate(Random rand) {
    if (min == max) {
      return min;
    }

    final span = BigInt.from(max) - BigInt.from(min) + BigInt.one;
    final maxNextInt = BigInt.from(0x100000000);

    if (span <= maxNextInt) {
      return min + rand.nextInt(span.toInt());
    }

    final bitLength = span.bitLength;
    final minBig = BigInt.from(min);
    while (true) {
      var offset = BigInt.zero;
      var remainingBits = bitLength;
      while (remainingBits > 0) {
        final chunkBits = remainingBits > 32 ? 32 : remainingBits;
        final chunkMax = chunkBits == 32 ? 0x100000000 : (1 << chunkBits);
        offset = (offset << chunkBits) | BigInt.from(rand.nextInt(chunkMax));
        remainingBits -= chunkBits;
      }
      if (offset < span) {
        return (minBig + offset).toInt();
      }
    }
  }

  @override
  Iterable<int> shrink(int value) sync* {
    final target = min > 0 ? min : (max < 0 ? max : 0);
    if (value < min || value > max || value == target) {
      return;
    }

    var diff = value - target;
    while (diff != 0) {
      yield value - diff;
      diff ~/= 2;
    }
  }
}

TestStrategy<int> intStrategy({int min = -1000, int max = 1000}) {
  if (min > max) {
    throw ArgumentError('min should not be greater than max');
  }

  return IntStrategy(min: min, max: max);
}
