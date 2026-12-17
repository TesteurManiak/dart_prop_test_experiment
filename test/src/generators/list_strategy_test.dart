import 'dart:math' show Random;

import 'package:dart_prop_test_experiment/dart_prop_test_experiment.dart';
import 'package:flutter_test/flutter_test.dart';

class _User {
  const _User({required this.name, required this.age});

  final String name;
  final int age;

  @override
  bool operator ==(Object other) =>
      other is _User && other.name == name && other.age == age;

  @override
  int get hashCode => Object.hash(name, age);

  @override
  String toString() => '_User($name, $age)';
}

class _NoEdgeCaseIntStrategy extends TestStrategy<int> {
  const _NoEdgeCaseIntStrategy();

  @override
  int generate(Random rand) => rand.nextInt(10);
}

void main() {
  group('ListStrategy', () {
    test('validates length bounds in factory and constructor', () {
      expect(
        () => listStrategy(intStrategy(), minLength: -1),
        throwsArgumentError,
      );
      expect(
        () => listStrategy(intStrategy(), maxLength: -1),
        throwsArgumentError,
      );
      expect(
        () => listStrategy(intStrategy(), minLength: 5, maxLength: 3),
        throwsArgumentError,
      );
      expect(
        () => ListStrategy(intStrategy(), minLength: 4, maxLength: 2),
        throwsAssertionError,
      );
    });

    test('generates growable lists within configured bounds', () {
      final strat = listStrategy(
        intStrategy(min: 10, max: 20),
        minLength: 2,
        maxLength: 5,
      );
      final rand = Random(42);

      for (var i = 0; i < 100; i++) {
        final list = strat.generate(rand);
        expect(list.length, inInclusiveRange(2, 5));
        for (final item in list) {
          expect(item, inInclusiveRange(10, 20));
        }
        list.add(99);
        expect(list.last, equals(99));
      }

      final fixed = listStrategy(intStrategy(), minLength: 3, maxLength: 3);
      for (var i = 0; i < 20; i++) {
        expect(fixed.generate(rand), hasLength(3));
      }
    });

    test('yields minimal-length edgeCases', () {
      final zeroMin = listStrategy(intStrategy(min: 5, max: 10));
      expect(zeroMin.edgeCases.map((n) => n.value).toList(), equals([<int>[]]));

      final nonZeroMin = listStrategy(
        intStrategy(min: 5, max: 10),
        minLength: 3,
        maxLength: 6,
      );
      final nonZeroEdges = nonZeroMin.edgeCases.toList();
      expect(nonZeroEdges, hasLength(1));
      // IntStrategy(5, 10).edgeCases starts with min (5).
      expect(nonZeroEdges.first.value, equals([5, 5, 5]));
      // Ensure shrinks exist on the elements of the edge case tree.
      expect(
        listStrategy(
          intStrategy(min: 0, max: 10),
          minLength: 2,
        ).edgeCases.first.value,
        equals([0, 0]),
      );

      final noElementEdges = listStrategy(
        const _NoEdgeCaseIntStrategy(),
        minLength: 2,
      );
      expect(noElementEdges.edgeCases, isEmpty);
    });

    test('shrinks both list length and mapped domain elements', () async {
      final userStrategy = combine2(
        stringStrategy(
          minLength: 1,
          maxLength: 10,
          includeWhitespace: false,
          includePunctuation: false,
          includeUnicode: false,
        ),
        intStrategy(min: 0, max: 100),
      ).map((pair) => _User(name: pair.$1, age: pair.$2));

      final usersStrategy = listStrategy(
        userStrategy,
        minLength: 1,
        maxLength: 12,
      );

      late PropertyFailure<List<_User>> caught;
      try {
        await forAll(
          usersStrategy,
          (users) {
            final totalAge = users.fold<int>(0, (sum, u) => sum + u.age);
            expect(totalAge, lessThan(20));
          },
          iterations: 150,
          seed: 7,
        );
        fail('Expected PropertyFailure to be thrown');
      } on PropertyFailure<List<_User>> catch (e) {
        caught = e;
      }

      expect(caught.shrunkValue, hasLength(1));
      expect(caught.shrunkValue.first, equals(const _User(name: 'a', age: 20)));
      expect(caught.shrinkSteps, greaterThan(0));
    });

    test(
      'shrinks list length down to minLength and avoids empty duplicates',
      () {
        final strat = listStrategy(
          intStrategy(min: 0, max: 100),
          minLength: 1,
          maxLength: 6,
        );
        final shrinks = strat.shrink([10, 20]).toList();

        // Minimal prefix [10], suffix [20], then element shrinks on [10, 20].
        expect(shrinks.first, equals([10]));
        expect(
          shrinks.where((l) => l.length == 1),
          equals([
            [10],
            [20],
          ]),
        );
        for (final candidate in shrinks) {
          expect(candidate.length, inInclusiveRange(1, 6));
        }

        expect(strat.shrink([]), isEmpty);
        expect(strat.shrink([1, 2, 3, 4, 5, 6, 7]), isEmpty);
      },
    );

    test('describeValue delegates to elementStrategy', () {
      final strat = listStrategy(stringStrategy());
      expect(strat.describeValue(['a', 'b\nc']), equals(r'["a", "b\nc"]'));
    });
  });
}
