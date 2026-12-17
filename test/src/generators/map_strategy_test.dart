import 'dart:math' show Random;

import 'package:dart_prop_test_experiment/dart_prop_test_experiment.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('MapStrategy', () {
    test('validates bounds and maxKeyAttempts in factory and constructor', () {
      expect(
        () => mapStrategy(intStrategy(), intStrategy(), minLength: -1),
        throwsArgumentError,
      );
      expect(
        () => mapStrategy(intStrategy(), intStrategy(), maxLength: -1),
        throwsArgumentError,
      );
      expect(
        () => mapStrategy(
          intStrategy(),
          intStrategy(),
          minLength: 4,
          maxLength: 2,
        ),
        throwsArgumentError,
      );
      expect(
        () => mapStrategy(intStrategy(), intStrategy(), maxKeyAttempts: 0),
        throwsArgumentError,
      );
      expect(
        () => MapStrategy(
          intStrategy(),
          intStrategy(),
          minLength: 5,
          maxLength: 2,
        ),
        throwsAssertionError,
      );
      expect(
        () => MapStrategy(intStrategy(), intStrategy(), maxKeyAttempts: 0),
        throwsAssertionError,
      );
    });

    test(
      'generates maps with distinct keys within bounds and empty edgeCase',
      () {
        final strat = mapStrategy(
          intStrategy(min: 0, max: 50),
          intStrategy(min: -10, max: 10),
          minLength: 0,
          maxLength: 6,
        );
        expect(
          strat.edgeCases.map((n) => n.value).toList(),
          equals([<int, int>{}]),
        );

        final rand = Random(42);
        for (var i = 0; i < 80; i++) {
          final map = strat.generate(rand);
          expect(map.length, inInclusiveRange(0, 6));
          for (final entry in map.entries) {
            expect(entry.key, inInclusiveRange(0, 50));
            expect(entry.value, inInclusiveRange(-10, 10));
          }
        }

        final nonZero = mapStrategy(
          intStrategy(min: 0, max: 50),
          intStrategy(),
          minLength: 2,
          maxLength: 4,
        );
        expect(nonZero.edgeCases, isEmpty);
      },
    );

    test('throws StateError when minLength exceeds distinct key space', () {
      final impossible = mapStrategy(
        intStrategy(min: 0, max: 1),
        stringStrategy(),
        minLength: 3,
        maxLength: 5,
        maxKeyAttempts: 20,
      );

      expect(
        () => impossible.generate(Random(1)),
        throwsA(
          isA<StateError>().having(
            (e) => e.message,
            'message',
            contains(
              'Failed to generate 3 distinct map keys after 20 attempts',
            ),
          ),
        ),
      );
    });

    test('stops at available distinct keys when minLength is satisfied', () {
      final capped = mapStrategy(
        intStrategy(min: 0, max: 1),
        intStrategy(min: 0, max: 5),
        minLength: 1,
        maxLength: 5,
        maxKeyAttempts: 20,
      );

      final generated = capped.generate(Random(3));
      expect(generated.length, inInclusiveRange(1, 2));
    });

    test('shrinks entry count, keys without collisions, and values', () async {
      final strat = mapStrategy(
        intStrategy(min: 0, max: 50),
        intStrategy(min: 0, max: 50),
        minLength: 1,
        maxLength: 8,
      );

      late PropertyFailure<Map<int, int>> caught;
      try {
        await forAll(
          strat,
          (map) {
            final valueSum = map.values.fold<int>(0, (sum, v) => sum + v);
            expect(valueSum, lessThan(25));
          },
          iterations: 150,
          seed: 12,
        );
        fail('Expected PropertyFailure to be thrown');
      } on PropertyFailure<Map<int, int>> catch (e) {
        caught = e;
      }

      expect(caught.shrunkValue, equals({0: 25}));

      // Verify key shrinking never collides with existing keys and shrinks keys
      // down to smallest non-colliding keys.
      final directShrinks = strat.shrink({1: 5, 3: 6}).toList();
      for (final candidate in directShrinks) {
        expect(candidate.length, inInclusiveRange(1, 2));
      }
      // Key 3 can shrink to 0 or 2, never to 1 (which would collide and drop size).
      final twoEntryKeyShrinks = directShrinks
          .where((m) => m.length == 2 && m.containsKey(1) && m[3] == null)
          .toList();
      expect(twoEntryKeyShrinks.any((m) => m.containsKey(0)), isTrue);
      expect(twoEntryKeyShrinks.any((m) => m.containsKey(2)), isTrue);
      expect(twoEntryKeyShrinks.every((m) => m.length == 2), isTrue);
    });

    test('describeValue delegates to keyStrategy and valueStrategy', () {
      final strat = mapStrategy(stringStrategy(), intStrategy());
      expect(strat.describeValue({'a\nb': 42}), equals(r'{"a\nb": 42}'));
    });
  });
}
