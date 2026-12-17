import 'dart:math';

import 'strategy.dart';

class const StringStrategy({final int minLength = 0, final int maxLength = 100})
    extends TestStrategy<String> {
  this
    : assert(
        minLength <= maxLength,
        'minLength should not be greater than maxLength',
      ),
      assert(minLength >= 0, 'minLength should not be negative'),
      assert(maxLength >= 0, 'maxLength should not be negative');

  static const _chars =
      'abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789';

  @override
  String generate(Random rand) {
    final length = minLength + rand.nextInt(maxLength - minLength + 1);
    final value = String.fromCharCodes(
      List.generate(
        length,
        (_) => _chars.codeUnitAt(rand.nextInt(_chars.length)),
      ),
    );
    return value;
  }
}

TestStrategy<String> stringStrategy({int minLength = 0, int maxLength = 100}) {
  if (minLength > maxLength) {
    throw ArgumentError('minLength should not be greater than maxLength');
  }
  if (minLength < 0) {
    throw ArgumentError('minLength should not be negative');
  }
  if (maxLength < 0) {
    throw ArgumentError('maxLength should not be negative');
  }

  return StringStrategy(minLength: minLength, maxLength: maxLength);
}
