import 'dart:math' show Random;

import 'package:dart_prop_test_experiment/dart_prop_test_experiment.dart';
import 'package:flutter_test/flutter_test.dart';

class _NoEdgeCaseIntStrategy extends TestStrategy<int> {
  const _NoEdgeCaseIntStrategy();

  @override
  int generate(Random rand) => rand.nextInt(10);
}

void main() {
  group('SetStrategy', () {
    test(
      'validates bounds and maxElementAttempts in factory and constructor',
      () {
        expect(
          () => setStrategy(intStrategy(), minLength: -1),
          throwsArgumentError,
        );
        expect(
          () => setStrategy(intStrategy(), maxLength: -1),
          throwsArgumentError,
        );
        expect(
          () => setStrategy(intStrategy(), minLength: 5, maxLength: 3),
          throwsArgumentError,
        );
        expect(
          () => setStrategy(intStrategy(), maxElementAttempts: 0),
          throwsArgumentError,
        );
        expect(
          () => SetStrategy(intStrategy(), minLength: 4, maxLength: 2),
          throwsAssertionError,
        );
        expect(
          () => SetStrategy(intStrategy(), maxElementAttempts: 0),
          throwsAssertionError,
        );
      },
    );

    test('generates distinct sets within bounds and is seed-deterministic', () {
      final strat = setStrategy(
        intStrategy(min: 0, max: 50),
        minLength: 2,
        maxLength: 6,
      );

      final r1 = Random(42);
      final r2 = Random(42);
      final first = List.generate(40, (_) => strat.generate(r1));
      final second = List.generate(40, (_) => strat.generate(r2));
      expect(first, equals(second));

      for (final s in first) {
        expect(s.length, inInclusiveRange(2, 6));
        for (final item in s) {
          expect(item, inInclusiveRange(0, 50));
        }
      }
    });

    test('throws StateError when minLength exceeds distinct element space', () {
      final impossible = setStrategy(
        intStrategy(min: 0, max: 1),
        minLength: 3,
        maxLength: 5,
        maxElementAttempts: 20,
      );

      expect(
        () => impossible.generate(Random(1)),
        throwsA(
          isA<StateError>().having(
            (e) => e.message,
            'message',
            contains(
              'Failed to generate 3 distinct set elements after 20 attempts',
            ),
          ),
        ),
      );
    });

    test('yields minimal edgeCases respecting minLength', () {
      final emptyAllowed = setStrategy(intStrategy(min: 1, max: 10));
      expect(
        emptyAllowed.edgeCases.map((n) => n.value).toList(),
        equals([<int>{}]),
      );

      final nonZero = setStrategy(
        intStrategy(min: 1, max: 10),
        minLength: 2,
        maxLength: 5,
      );
      final edges = nonZero.edgeCases.map((n) => n.value).toList();
      expect(edges, hasLength(1));
      expect(edges.first, hasLength(2));

      final impossibleEdges = setStrategy(
        const _NoEdgeCaseIntStrategy(),
        minLength: 2,
      );
      expect(impossibleEdges.edgeCases, isEmpty);
    });

    test('shrinks cardinality and elements without collisions', () async {
      final strat = setStrategy(
        intStrategy(min: 0, max: 50),
        minLength: 1,
        maxLength: 8,
      );

      late PropertyFailure<Set<int>> caught;
      try {
        await forAll(
          strat,
          (set) {
            expect(set.fold<int>(0, (sum, v) => sum + v), lessThan(20));
          },
          iterations: 150,
          seed: 42,
        );
        fail('Expected PropertyFailure');
      } on PropertyFailure<Set<int>> catch (e) {
        caught = e;
      }

      expect(caught.shrunkValue, equals({20}));

      final directShrinks = strat.shrink({1, 3}).toList();
      for (final candidate in directShrinks) {
        expect(candidate.length, inInclusiveRange(1, 2));
      }
      final twoElementShrinks = directShrinks
          .where((s) => s.length == 2)
          .toList();
      expect(
        twoElementShrinks,
        containsAll([
          {0, 3},
          {1, 0},
          {1, 2},
        ]),
      );
      expect(strat.describeValue({1, 2}), equals('{1, 2}'));
    });
  });
}
