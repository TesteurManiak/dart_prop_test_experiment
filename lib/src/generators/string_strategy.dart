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

  @override
  Iterable<String> shrink(String value) sync* {
    if (value.length < minLength || value.length > maxLength) {
      return;
    }

    final seen = <String>{value};

    if (value.length > minLength) {
      final minimalPrefix = value.substring(0, minLength);
      if (seen.add(minimalPrefix)) {
        yield minimalPrefix;
      }

      var chunk = (value.length - minLength) ~/ 2;
      if (chunk == 0) {
        chunk = 1;
      }
      while (chunk > 0) {
        if (value.length - chunk >= minLength) {
          for (var i = 0; i + chunk <= value.length; i++) {
            final candidate =
                value.substring(0, i) + value.substring(i + chunk);
            if (seen.add(candidate)) {
              yield candidate;
            }
          }
        }
        chunk ~/= 2;
      }
    }

    for (var i = 0; i < value.length; i++) {
      final charIndex = _chars.indexOf(value[i]);
      if (charIndex > 0) {
        var diff = charIndex;
        while (diff != 0) {
          final replacement = _chars[charIndex - diff];
          final candidate =
              value.substring(0, i) + replacement + value.substring(i + 1);
          if (seen.add(candidate)) {
            yield candidate;
          }
          diff ~/= 2;
        }
      }
    }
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
