import 'dart:math' show Random;

import 'package:dart_prop_test_experiment/dart_prop_test_experiment.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final alphanumeric = RegExp(r'^[a-zA-Z0-9]*$');

  group('stringStrategy', () {
    test('uses default bounds of 0 to 100 and alphanumeric characters', () {
      final strategy = stringStrategy();
      final rand = Random(42);
      final values = List.generate(200, (_) => strategy.generate(rand));

      expect(values, hasLength(200));
      for (final value in values) {
        expect(value.length, inInclusiveRange(0, 100));
        expect(alphanumeric.hasMatch(value), isTrue);
      }
    });

    test('generates strings within custom minLength and maxLength inclusive', () {
      final strategy = stringStrategy(minLength: 5, maxLength: 10);
      final rand = Random(123);
      final values = List.generate(200, (_) => strategy.generate(rand));

      for (final value in values) {
        expect(value.length, inInclusiveRange(5, 10));
        expect(alphanumeric.hasMatch(value), isTrue);
      }
      expect(values.map((s) => s.length).toSet().length, greaterThan(1));
      expect(values.toSet().length, greaterThan(1));
    });

    test('handles minLength == maxLength', () {
      final strategy = stringStrategy(minLength: 8, maxLength: 8);
      final rand = Random(0);
      final values = List.generate(20, (_) => strategy.generate(rand));

      for (final value in values) {
        expect(value, hasLength(8));
        expect(alphanumeric.hasMatch(value), isTrue);
      }
    });

    test('handles minLength == 0 and maxLength == 0 by returning empty strings', () {
      final strategy = stringStrategy(minLength: 0, maxLength: 0);
      final rand = Random(0);
      final values = List.generate(10, (_) => strategy.generate(rand));

      expect(values, everyElement(isEmpty));
    });

    test('throws ArgumentError for invalid length bounds', () {
      expect(
        () => stringStrategy(minLength: 10, maxLength: 5),
        throwsArgumentError,
      );
      expect(
        () => stringStrategy(minLength: -1, maxLength: 5),
        throwsArgumentError,
      );
      expect(
        () => stringStrategy(minLength: -2, maxLength: -1),
        throwsArgumentError,
      );
    });

    test('is deterministic for a given Random seed', () {
      final strategy = stringStrategy(minLength: 3, maxLength: 12);
      final firstRand = Random(999);
      final secondRand = Random(999);
      final first = List.generate(50, (_) => strategy.generate(firstRand));
      final second = List.generate(50, (_) => strategy.generate(secondRand));

      expect(first, equals(second));
    });

    test('works with forAll', () async {
      await forAll(
        stringStrategy(minLength: 1, maxLength: 20),
        (value) {
          expect(value, isNotEmpty);
          expect(value.length, lessThanOrEqualTo(20));
        },
        iterations: 50,
        seed: 7,
      );
    });

    group('shrink', () {
      test('shrinks toward empty string and simplifies characters toward a', () {
        final strategy = stringStrategy(minLength: 0, maxLength: 10);
        final candidates = strategy.shrink('b9').toList();

        expect(candidates.first, isEmpty);
        expect(candidates, containsAll(['9', 'b', 'a9', 'ba']));
        expect(candidates, isNot(contains('b9')));
      });

      test('never shrinks below minLength', () {
        final strategy = stringStrategy(minLength: 3, maxLength: 10);
        final candidates = strategy.shrink('Z9kQ1').toList();

        expect(candidates, isNotEmpty);
        for (final candidate in candidates) {
          expect(candidate.length, inInclusiveRange(3, 5));
        }
      });

      test('returns empty iterable for already-minimal string', () {
        expect(stringStrategy(minLength: 0, maxLength: 5).shrink(''), isEmpty);
        expect(
          stringStrategy(minLength: 3, maxLength: 5).shrink('aaa'),
          isEmpty,
        );
      });
    });
  });
}
