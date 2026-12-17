import 'dart:async';
import 'dart:math' show Random;

abstract class const TestStrategy<T>() {
  T generate(Random rand);

  FutureOr<T> setUp(T value) => value;
  FutureOr<void> tearDown(T value) async {}

  String describeValue(T value) => value.toString().replaceFirst('$T', '');
}

class IntStrategy extends TestStrategy<int> {
  const IntStrategy({this.min = -1000, this.max = 1000}) : assert(min <= max);

  final int min;
  final int max;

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
}

IntStrategy intStrategy({int min = -1000, int max = 1000}) {
  if (min > max) {
    throw ArgumentError('min should not be greater than max');
  }

  return IntStrategy(min: min, max: max);
}
