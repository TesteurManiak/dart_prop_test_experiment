import 'dart:async';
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
  String toString() => '_User(name: $name, age: $age)';
}

class _EchoStringStrategy extends TestStrategy<String> {
  const _EchoStringStrategy(this.value);

  final String value;

  @override
  String generate(Random rand) => value;
}

class _UserStrategy extends TestStrategy<_User> {
  const _UserStrategy();

  @override
  _User generate(Random rand) => const _User(name: '_User', age: 1);
}

class _TrackingLifecycleIntStrategy extends TestStrategy<int> {
  _TrackingLifecycleIntStrategy(this._inner);

  final TestStrategy<int> _inner;
  final List<int> setUpCalls = [];
  final List<int> tearDownCalls = [];

  @override
  int generate(Random rand) => _inner.generate(rand);

  @override
  Iterable<int> shrink(int value) => _inner.shrink(value);

  @override
  FutureOr<int> setUp(int value) {
    setUpCalls.add(value);
    return value;
  }

  @override
  FutureOr<void> tearDown(int value) {
    tearDownCalls.add(value);
  }
}

void main() {
  group('TestStrategy.describeValue', () {
    test('does not strip type-name substrings from toString()', () {
      const stringStrat = _EchoStringStrategy('StringPrefixAndString');
      expect(
        stringStrat.describeValue('StringPrefixAndString'),
        equals('StringPrefixAndString'),
      );

      const userStrat = _UserStrategy();
      expect(
        userStrat.describeValue(const _User(name: '_User', age: 1)),
        equals('_User(name: _User, age: 1)'),
      );
    });
  });

  group('Shrinkable', () {
    test('wraps value-based shrink functions lazily', () {
      final tree = Shrinkable.fromValue(10, (v) => v > 0 ? [0, v - 1] : []);

      expect(tree.value, equals(10));
      expect(tree.shrinks.map((s) => s.value), equals([0, 9]));
      expect(tree.shrinks.last.shrinks.map((s) => s.value), equals([0, 8]));
    });

    test('filter returns null if root fails and validates maxSkipDepth', () {
      final tree = Shrinkable.fromValue(3, intStrategy(min: 1, max: 10).shrink);

      expect(tree.filter((n) => n.isEven), isNull);
      expect(
        () => tree.filter((n) => n.isOdd, maxSkipDepth: 0),
        throwsArgumentError,
      );
    });

    test('filter bridges over invalid intermediate shrink nodes', () {
      // intStrategy(min: 1, max: 20).shrink(4) yields [1, 3];
      // 3 shrinks to [1, 2], so filtering for even numbers yields 2.
      final tree = Shrinkable.fromValue(4, intStrategy(min: 1, max: 20).shrink);
      final evenTree = tree.filter((n) => n.isEven);

      expect(evenTree, isNotNull);
      expect(evenTree!.value, equals(4));
      expect(evenTree.shrinks.map((n) => n.value).toList(), equals([2]));
    });

    test('filter deduplicates diamond shrink paths across skipped levels', () {
      // 8 -> [5, 7], where both 5 -> [4] and 7 -> [4], plus 8 -> [8] (self).
      final tree = Shrinkable<int>(
        8,
        () => [
          Shrinkable<int>(8),
          Shrinkable<int>(5, () => [Shrinkable<int>(4), Shrinkable<int>(3)]),
          Shrinkable<int>(7, () => [Shrinkable<int>(4), Shrinkable<int>(2)]),
        ],
      );

      final evenTree = tree.filter((n) => n.isEven, maxSkipDepth: 2)!;
      expect(evenTree.shrinks.map((n) => n.value).toList(), equals([4, 2]));
    });
  });

  group('TestStrategy combinators', () {
    group('map', () {
      test(
        'shrinks mapped custom domain objects to minimal underlying values',
        () async {
          final userStrategy = intStrategy(
            min: 0,
            max: 100,
          ).map((age) => _User(name: 'user-$age', age: age));

          late PropertyFailure<_User> caught;
          try {
            await forAll(
              userStrategy,
              (user) {
                expect(user.age, lessThan(18));
              },
              iterations: 100,
              seed: 42,
            );
            fail('Expected PropertyFailure to be thrown');
          } on PropertyFailure<_User> catch (e) {
            caught = e;
          }

          expect(caught.originalValue.age, greaterThanOrEqualTo(18));
          expect(
            caught.shrunkValue,
            equals(const _User(name: 'user-18', age: 18)),
          );
          expect(caught.shrinkSteps, greaterThan(0));
        },
      );

      test('supports chained map transformations', () async {
        final strategy = stringStrategy(
          minLength: 1,
          maxLength: 20,
          includeWhitespace: false,
          includePunctuation: false,
          includeUnicode: false,
        ).map((s) => s.toUpperCase()).map((s) => (text: s, length: s.length));

        late PropertyFailure<({String text, int length})> caught;
        try {
          await forAll(
            strategy,
            (record) {
              expect(record.length, lessThan(3));
            },
            iterations: 50,
            seed: 7,
          );
          fail('Expected PropertyFailure to be thrown');
        } on PropertyFailure<({String text, int length})> catch (e) {
          caught = e;
        }

        expect(caught.shrunkValue, equals((text: 'AAA', length: 3)));
      });

      test('propagates edgeCases through map transformations', () {
        final mapped = intStrategy(min: -5, max: 5).map((n) => n * 2);
        expect(
          mapped.edgeCases.map((node) => node.value).toList(),
          equals([0, 2, -2, -10, 10, -8, 8]),
        );
      });
    });

    group('where', () {
      test(
        'filters generated values and shrinks across skipped steps',
        () async {
          final evenStrategy = intStrategy(
            min: 1,
            max: 20,
          ).where((n) => n.isEven);
          final rand = Random(42);
          for (var i = 0; i < 50; i++) {
            final value = evenStrategy.generate(rand);
            expect(value.isEven, isTrue);
            expect(value, inInclusiveRange(1, 20));
          }

          late PropertyFailure<int> caught;
          try {
            await forAll(
              evenStrategy,
              (n) {
                expect(n.isEven, isTrue);
                expect(n, lessThan(2));
              },
              iterations: 50,
              seed: 42,
            );
            fail('Expected PropertyFailure to be thrown');
          } on PropertyFailure<int> catch (e) {
            caught = e;
          }

          expect(caught.shrunkValue, equals(2));
        },
      );

      test('preserves source describeValue and lifecycle hooks', () async {
        final quotedFiltered = stringStrategy().where((s) => s.length >= 2);
        expect(quotedFiltered.describeValue('a\nb'), equals(r'"a\nb"'));

        final tracking = _TrackingLifecycleIntStrategy(
          intStrategy(min: 1, max: 10),
        );
        final filtered = tracking.where((n) => n.isEven);
        await forAll(
          filtered,
          (n) => expect(n.isEven, isTrue),
          iterations: 5,
          seed: 3,
        );

        expect(tracking.setUpCalls, hasLength(5));
        expect(tracking.tearDownCalls, equals(tracking.setUpCalls));
      });

      test('throws StateError when maxAttempts is exhausted and ArgumentError for invalid maxAttempts', () {
        expect(
          () => intStrategy().where((_) => true, maxAttempts: 0),
          throwsArgumentError,
        );
        expect(
          () => intStrategy().where((_) => true, maxAttempts: -5),
          throwsArgumentError,
        );

        final impossible = intStrategy(
          min: 1,
          max: 10,
        ).where((n) => n > 100, maxAttempts: 5);
        expect(() => impossible.generate(Random(1)), throwsStateError);
      });

      test('filtered edgeCases never violate predicate', () {
        final positiveEven = intStrategy(
          min: -10,
          max: 10,
        ).where((n) => n > 0 && n.isEven);

        final edges = positiveEven.edgeCases.toList();
        expect(edges, isNotEmpty);
        for (final node in edges) {
          expect(node.value > 0 && node.value.isEven, isTrue);
          for (final child in node.shrinks) {
            expect(child.value > 0 && child.value.isEven, isTrue);
          }
        }
      });
    });

    group('flatMap', () {
      test('shrinks both outer and dependent inner strategies', () async {
        final pairStrategy = intStrategy(min: 0, max: 50).flatMap(
          (low) => intStrategy(
            min: low,
            max: 100,
          ).map((high) => (low: low, high: high)),
        );

        final rand = Random(123);
        for (var i = 0; i < 50; i++) {
          final pair = pairStrategy.generate(rand);
          expect(pair.low, inInclusiveRange(0, 50));
          expect(pair.high, inInclusiveRange(pair.low, 100));
        }

        late PropertyFailure<({int low, int high})> caught;
        try {
          await forAll(
            pairStrategy,
            (pair) {
              expect(pair.high - pair.low, lessThan(10));
            },
            iterations: 100,
            seed: 42,
          );
          fail('Expected PropertyFailure to be thrown');
        } on PropertyFailure<({int low, int high})> catch (e) {
          caught = e;
        }

        expect(
          caught.shrunkValue.high - caught.shrunkValue.low,
          greaterThanOrEqualTo(10),
        );
        expect(caught.shrunkValue, equals((low: 0, high: 10)));
        expect(caught.shrinkSteps, greaterThan(0));
      });

      test('preserves where preconditions across flatMap during generation and shrinking', () async {
        final whereThenFlatMap = intStrategy(min: 1, max: 20)
            .where((n) => n.isEven)
            .flatMap((even) {
              expect(even.isEven, isTrue);
              return intStrategy(
                min: even,
                max: 40,
              ).map((v) => (even: even, total: v));
            });

        final seenWhereThenFlatMap = <({int even, int total})>[];
        late PropertyFailure<({int even, int total})> caught1;
        try {
          await forAll(
            whereThenFlatMap,
            (pair) {
              seenWhereThenFlatMap.add(pair);
              expect(pair.even.isEven, isTrue);
              expect(pair.total, greaterThanOrEqualTo(pair.even));
              expect(pair.total, lessThan(10));
            },
            iterations: 50,
            seed: 17,
          );
          fail('Expected PropertyFailure to be thrown');
        } on PropertyFailure<({int even, int total})> catch (e) {
          caught1 = e;
        }
        expect(seenWhereThenFlatMap, isNotEmpty);
        expect(caught1.shrunkValue.even.isEven, isTrue);
        expect(caught1.shrunkValue.total, equals(10));

        final flatMapThenWhere = intStrategy(min: 0, max: 15)
            .flatMap(
              (a) => intStrategy(min: 0, max: 15).map((b) => (a: a, b: b)),
            )
            .where((pair) => (pair.a + pair.b).isEven && pair.a <= pair.b);

        final seenFlatMapThenWhere = <({int a, int b})>[];
        late PropertyFailure<({int a, int b})> caught2;
        try {
          await forAll(
            flatMapThenWhere,
            (pair) {
              seenFlatMapThenWhere.add(pair);
              expect((pair.a + pair.b).isEven, isTrue);
              expect(pair.a, lessThanOrEqualTo(pair.b));
              expect(pair.b, lessThan(6));
            },
            iterations: 50,
            seed: 19,
          );
          fail('Expected PropertyFailure to be thrown');
        } on PropertyFailure<({int a, int b})> catch (e) {
          caught2 = e;
        }
        expect(seenFlatMapThenWhere, isNotEmpty);
        expect((caught2.shrunkValue.a + caught2.shrunkValue.b).isEven, isTrue);
        expect(caught2.shrunkValue.a, lessThanOrEqualTo(caught2.shrunkValue.b));
        expect(caught2.shrunkValue.b, greaterThanOrEqualTo(6));
      });

      test('edgeCases binds at most the first 4 outer edge cases deterministically', () {
        final strat = intStrategy(min: -10, max: 10).flatMap(
          (outer) => intStrategy(
            min: 0,
            max: 5,
          ).map((inner) => (outer: outer, inner: inner)),
        );

        final first = strat.edgeCases.map((n) => n.value).toList();
        final second = strat.edgeCases.map((n) => n.value).toList();

        expect(first, hasLength(4));
        expect(first, equals(second));
        expect(first.map((e) => e.outer), equals([0, 1, -1, -10]));
      });
    });
  });
}
