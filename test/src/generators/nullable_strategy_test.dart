import 'dart:async';
import 'dart:math' show Random;

import 'package:dart_prop_test_experiment/dart_prop_test_experiment.dart';
import 'package:flutter_test/flutter_test.dart';

class _TrackingStrategy extends TestStrategy<int> {
  _TrackingStrategy(this._inner);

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

  @override
  String describeValue(int value) => 'tracked:$value';
}

void main() {
  group('NullableStrategy', () {
    test('validates nullProbability bounds in factory and constructor', () {
      expect(
        () => intStrategy().nullable(nullProbability: -0.1),
        throwsArgumentError,
      );
      expect(
        () => intStrategy().nullable(nullProbability: 1.1),
        throwsArgumentError,
      );
      expect(
        () => nullableStrategy(intStrategy(), nullProbability: double.nan),
        throwsArgumentError,
      );
      expect(
        () => NullableStrategy(intStrategy(), nullProbability: 1.5),
        throwsAssertionError,
      );
    });

    test('respects nullProbability 0.0, 1.0, and intermediate values deterministically', () {
      final alwaysNull = intStrategy().nullable(nullProbability: 1.0);
      final neverNull = intStrategy(
        min: 1,
        max: 10,
      ).nullable(nullProbability: 0.0);
      final mixed = intStrategy(
        min: 1,
        max: 10,
      ).nullable(nullProbability: 0.25);

      final rand = Random(42);
      for (var i = 0; i < 50; i++) {
        expect(alwaysNull.generate(rand), isNull);
        expect(neverNull.generate(rand), isNotNull);
      }

      final r1 = Random(9);
      final r2 = Random(9);
      final first = List.generate(100, (_) => mixed.generate(r1));
      final second = List.generate(100, (_) => mixed.generate(r2));
      expect(first, equals(second));
      expect(first.where((v) => v == null), isNotEmpty);
      expect(first.where((v) => v != null), isNotEmpty);
    });

    test('places null first in edgeCases when nullProbability > 0', () {
      final defaultNullable = intStrategy(min: 1, max: 5).nullable();
      final edges = defaultNullable.edgeCases.map((n) => n.value).toList();
      expect(edges.first, isNull);
      expect(edges, containsAll([null, 1, 5]));

      final neverNull = intStrategy(
        min: 1,
        max: 5,
      ).nullable(nullProbability: 0.0);
      expect(
        neverNull.edgeCases.map((n) => n.value).toList(),
        isNot(contains(null)),
      );

      final alwaysNull = intStrategy(
        min: 1,
        max: 5,
      ).nullable(nullProbability: 1.0);
      expect(alwaysNull.edgeCases.map((n) => n.value).toList(), equals([null]));
    });

    test(
      'shrinks non-null values to null first, then via source rose tree',
      () async {
        final strat = intStrategy(min: 0, max: 100).nullable();
        expect(strat.shrink(null), isEmpty);
        expect(strat.shrink(50).first, isNull);
        expect(strat.shrink(50), contains(0));

        final neverNull = intStrategy(
          min: 0,
          max: 100,
        ).nullable(nullProbability: 0.0);
        expect(neverNull.shrink(50), isNot(contains(null)));

        late PropertyFailure<int?> nullFailure;
        try {
          await forAll(
            strat,
            (_) => fail('Always fails'),
            includeEdgeCases: false,
            seed: 42,
          );
          fail('Expected PropertyFailure');
        } on PropertyFailure<int?> catch (e) {
          nullFailure = e;
        }
        expect(nullFailure.shrunkValue, isNull);

        late PropertyFailure<int?> nonNullFailure;
        try {
          await forAll(
            strat,
            (value) {
              if (value != null) {
                expect(value, lessThan(20));
              }
            },
            iterations: 100,
            seed: 42,
          );
          fail('Expected PropertyFailure');
        } on PropertyFailure<int?> catch (e) {
          nonNullFailure = e;
        }
        expect(nonNullFailure.shrunkValue, equals(20));
      },
    );

    test('forwards describeValue, setUp, and tearDown cleanly', () async {
      final tracking = _TrackingStrategy(intStrategy(min: 1, max: 10));
      final nullable = tracking.nullable(nullProbability: 0.5);

      expect(nullable.describeValue(null), equals('null'));
      expect(nullable.describeValue(7), equals('tracked:7'));

      var nullCount = 0;
      await forAll(
        nullable,
        (value) {
          if (value == null) {
            nullCount++;
          }
        },
        iterations: 20,
        seed: 5,
      );

      expect(nullCount, greaterThan(0));
      expect(tracking.setUpCalls, hasLength(20 - nullCount));
      expect(tracking.tearDownCalls, equals(tracking.setUpCalls));
    });
  });
}
