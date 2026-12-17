import 'dart:math' show Random;

import 'package:dart_prop_test_experiment/dart_prop_test_experiment.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('intStrategy', () {
    test('uses default bounds of -1000 to 1000', () {
      final strategy = intStrategy();
      final rand = Random(42);
      final values = List.generate(200, (_) => strategy.generate(rand));
      expect(values, hasLength(200));
      for (final value in values) {
        expect(value, inInclusiveRange(-1000, 1000));
      }
    });

    test('generates values within custom min and max inclusive', () {
      final strategy = intStrategy(min: 5, max: 10);
      final rand = Random(123);
      final values = List.generate(200, (_) => strategy.generate(rand));

      for (final value in values) {
        expect(value, inInclusiveRange(5, 10));
      }
      expect(values.toSet().length, greaterThan(1));
    });

    test('handles min == max by returning that value', () {
      final strategy = intStrategy(min: 42, max: 42);
      final rand = Random(0);
      final values = List.generate(10, (_) => strategy.generate(rand));

      expect(values, everyElement(equals(42)));
    });

    test('throws ArgumentError when min > max', () {
      expect(() => intStrategy(min: 10, max: 5), throwsArgumentError);
    });

    test('is deterministic for a given Random seed', () {
      final strategy = intStrategy(min: -50, max: 50);
      final firstRand = Random(999);
      final secondRand = Random(999);
      final first = List.generate(50, (_) => strategy.generate(firstRand));
      final second = List.generate(50, (_) => strategy.generate(secondRand));

      expect(first, equals(second));
    });

    test('handles ranges larger than 2^32 without overflow or RangeError', () {
      const min = -10000000000;
      const max = 10000000000;
      final strategy = intStrategy(min: min, max: max);
      final rand = Random(7);
      final values = List.generate(100, (_) => strategy.generate(rand));

      expect(values, hasLength(100));
      for (final value in values) {
        expect(value, inInclusiveRange(min, max));
      }
    });

    test('handles 64-bit integer extremes without overflow', () {
      const min = -9223372036854775808;
      const max = 9223372036854775807;
      final strategy = intStrategy(min: min, max: max);
      final rand = Random(11);
      final values = List.generate(100, (_) => strategy.generate(rand));

      expect(values, hasLength(100));
      for (final value in values) {
        expect(value, greaterThanOrEqualTo(min));
        expect(value, lessThanOrEqualTo(max));
      }
    });

    group('shrink', () {
      test(
        'shrinks positive and negative values toward 0 when 0 is in range',
        () {
          final strategy = intStrategy(min: -100, max: 100);

          expect(strategy.shrink(15).toList(), equals([0, 8, 12, 14]));
          expect(strategy.shrink(-15).toList(), equals([0, -8, -12, -14]));
          expect(strategy.shrink(0), isEmpty);
        },
      );

      test('shrinks toward min when min > 0 and toward max when max < 0', () {
        final positiveOnly = intStrategy(min: 10, max: 50);
        expect(positiveOnly.shrink(18).toList(), equals([10, 14, 16, 17]));
        expect(positiveOnly.shrink(10), isEmpty);

        final negativeOnly = intStrategy(min: -50, max: -10);
        expect(negativeOnly.shrink(-18).toList(), equals([-10, -14, -16, -17]));
        expect(negativeOnly.shrink(-10), isEmpty);
      });

      test('handles 64-bit integer extremes without overflow', () {
        const min = -9223372036854775808;
        const max = 9223372036854775807;
        final strategy = intStrategy(min: min, max: max);

        final shrunkMin = strategy.shrink(min).toList();
        expect(shrunkMin.first, equals(0));
        expect(shrunkMin.last, equals(min + 1));

        final shrunkMax = strategy.shrink(max).toList();
        expect(shrunkMax.first, equals(0));
        expect(shrunkMax.last, equals(max - 1));
      });
    });

    group('edgeCases', () {
      test('yields deduplicated boundary values within [min, max]', () {
        expect(
          intStrategy(
            min: -100,
            max: 100,
          ).edgeCases.map((n) => n.value).toList(),
          equals([0, 1, -1, -100, 100, -99, 99]),
        );
        expect(
          intStrategy(min: 5, max: 10).edgeCases.map((n) => n.value).toList(),
          equals([5, 10, 6, 9]),
        );
        expect(
          intStrategy(min: 5, max: 5).edgeCases.map((n) => n.value).toList(),
          equals([5]),
        );
      });

      test('handles 64-bit extremes without overflow', () {
        const min = -9223372036854775808;
        const max = 9223372036854775807;

        expect(
          intStrategy(
            min: min,
            max: max,
          ).edgeCases.map((n) => n.value).toList(),
          equals([0, 1, -1, min, max, min + 1, max - 1]),
        );
        expect(
          intStrategy(
            min: max,
            max: max,
          ).edgeCases.map((n) => n.value).toList(),
          equals([max]),
        );
        expect(
          intStrategy(
            min: min,
            max: min,
          ).edgeCases.map((n) => n.value).toList(),
          equals([min]),
        );
      });
    });
  });
}
