import 'dart:math' show Random;

import 'package:dart_prop_test_experiment/dart_prop_test_experiment.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('DoubleStrategy', () {
    test('validates bounds in factory and constructor', () {
      expect(() => doubleStrategy(min: double.nan), throwsArgumentError);
      expect(() => doubleStrategy(max: double.nan), throwsArgumentError);
      expect(() => doubleStrategy(min: double.infinity), throwsArgumentError);
      expect(
        () => doubleStrategy(max: double.negativeInfinity),
        throwsArgumentError,
      );
      expect(() => doubleStrategy(min: 10.0, max: 5.0), throwsArgumentError);

      expect(() => DoubleStrategy(min: double.nan), throwsAssertionError);
      expect(() => DoubleStrategy(max: double.infinity), throwsAssertionError);
      expect(() => DoubleStrategy(min: 10.0, max: 5.0), throwsAssertionError);
    });

    test('generates finite values within bounds and is seed-deterministic', () {
      final strategy = doubleStrategy(min: -25.5, max: 42.25);
      final r1 = Random(77);
      final r2 = Random(77);
      final first = List.generate(100, (_) => strategy.generate(r1));
      final second = List.generate(100, (_) => strategy.generate(r2));

      expect(first, equals(second));
      for (final value in first) {
        expect(value.isFinite, isTrue);
        expect(value, inInclusiveRange(-25.5, 42.25));
      }

      final fixed = doubleStrategy(min: 3.5, max: 3.5);
      expect(fixed.generate(Random(1)), equals(3.5));
    });

    test('respects allowNan, allowInfinity, and includeNegativeZero flags', () {
      final nonNeg = doubleStrategy(min: 0.0, max: 1.0);
      final rand = Random(123);
      for (var i = 0; i < 300; i++) {
        final v = nonNeg.generate(rand);
        expect(identical(v, -0.0), isFalse);
        expect(v.isFinite, isTrue);
      }
      expect(nonNeg.edgeCases.any((n) => identical(n.value, -0.0)), isFalse);
      expect(nonNeg.edgeCases.any((n) => identical(n.value, 0.0)), isTrue);

      final negZeroLower = doubleStrategy(min: -0.0, max: 5.0);
      expect(
        negZeroLower.edgeCases.any((n) => identical(n.value, 0.0)),
        isTrue,
      );
      expect(
        negZeroLower.edgeCases.any((n) => identical(n.value, -0.0)),
        isTrue,
      );
      expect(identical(negZeroLower.shrink(-0.0).single, 0.0), isTrue);

      final noNegZero = doubleStrategy(
        min: -10.0,
        max: 10.0,
        includeNegativeZero: false,
      );
      for (var i = 0; i < 300; i++) {
        expect(identical(noNegZero.generate(rand), -0.0), isFalse);
      }
      expect(noNegZero.edgeCases.any((n) => identical(n.value, -0.0)), isFalse);

      const ieee = DoubleStrategy.ieee754();
      final ieeeRand = Random(9);
      final samples = List.generate(600, (_) => ieee.generate(ieeeRand));
      for (final s in samples) {
        if (s.isFinite) {
          expect(s >= -double.maxFinite && s <= double.maxFinite, isTrue);
        }
      }
      expect(samples.any((s) => s.isNaN), isTrue);
      expect(samples.any((s) => s == double.infinity), isTrue);
      expect(samples.any((s) => s == double.negativeInfinity), isTrue);
      expect(samples.any((s) => identical(s, -0.0)), isTrue);
    });

    test('deduplicates edgeCases while keeping +0.0 and -0.0 distinct', () {
      const ieee = DoubleStrategy.ieee754();
      final edges = ieee.edgeCases.map((n) => n.value).toList();

      expect(edges.where((v) => v.isNaN), hasLength(1));
      expect(edges.any((v) => identical(v, 0.0)), isTrue);
      expect(edges.any((v) => identical(v, -0.0)), isTrue);
      expect(
        edges,
        containsAll([
          1.0,
          -1.0,
          double.infinity,
          double.negativeInfinity,
          -double.maxFinite,
          double.maxFinite,
        ]),
      );
    });

    test('shrinks NaN, infinities, -0.0, and finite values safely within < 30 steps', () async {
      const ieee = DoubleStrategy.ieee754();

      final nanShrinks = ieee.shrink(double.nan).toList();
      expect(nanShrinks.first, equals(0.0));
      expect(nanShrinks.any((v) => v.isNaN), isFalse);

      final infShrinks = ieee.shrink(double.infinity).toList();
      expect(infShrinks.first, equals(0.0));
      expect(infShrinks, contains(double.maxFinite));
      expect(infShrinks.any((v) => v.isInfinite), isFalse);

      final negZeroShrinks = ieee.shrink(-0.0).toList();
      expect(negZeroShrinks, hasLength(1));
      expect(identical(negZeroShrinks.first, 0.0), isTrue);

      expect(ieee.shrink(0.0), isEmpty);

      late PropertyFailure<double> caught;
      try {
        await forAll(
          doubleStrategy(min: -1000.0, max: 1000.0),
          (v) {
            expect(v, lessThanOrEqualTo(10.0));
          },
          includeEdgeCases: false,
          seed: 42,
        );
        fail('Expected PropertyFailure');
      } on PropertyFailure<double> catch (e) {
        caught = e;
      }

      expect(caught.shrunkValue, greaterThan(10.0));
      expect(caught.shrunkValue, lessThan(11.0));
      expect(caught.shrinkSteps, lessThan(30));

      late PropertyFailure<double> ieeeCaught;
      try {
        await forAll(
          const DoubleStrategy.ieee754(),
          (v) {
            if (v.isFinite) {
              expect(v.abs(), lessThan(50.0));
            }
          },
          includeEdgeCases: false,
          seed: 11,
        );
        fail('Expected PropertyFailure');
      } on PropertyFailure<double> catch (e) {
        ieeeCaught = e;
      }

      expect(ieeeCaught.shrunkValue.abs(), greaterThanOrEqualTo(50.0));
      expect(ieeeCaught.shrunkValue.abs(), lessThan(101.0));
      expect(ieeeCaught.shrinkSteps, lessThan(30));
    });
  });
}
