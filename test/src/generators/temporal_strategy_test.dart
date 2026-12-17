import 'dart:math' show Random;

import 'package:dart_prop_test_experiment/dart_prop_test_experiment.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('DurationStrategy', () {
    test('validates bounds in factory and constructor', () {
      expect(
        () => durationStrategy(
          min: const Duration(seconds: 10),
          max: const Duration(seconds: 5),
        ),
        throwsArgumentError,
      );
      expect(
        () => DurationStrategy(
          min: const Duration(seconds: 10),
          max: const Duration(seconds: 5),
        ),
        throwsAssertionError,
      );
    });

    test('generates durations within bounds deterministically and yields edgeCases', () {
      final strat = durationStrategy(
        min: const Duration(milliseconds: -500),
        max: const Duration(milliseconds: 500),
      );
      final r1 = Random(17);
      final r2 = Random(17);
      final first = List.generate(50, (_) => strat.generate(r1));
      final second = List.generate(50, (_) => strat.generate(r2));

      expect(first, equals(second));
      for (final d in first) {
        expect(d >= const Duration(milliseconds: -500), isTrue);
        expect(d <= const Duration(milliseconds: 500), isTrue);
      }

      final edges = strat.edgeCases.map((n) => n.value).toList();
      expect(
        edges,
        containsAll([
          Duration.zero,
          const Duration(microseconds: 1),
          const Duration(microseconds: -1),
          const Duration(milliseconds: -500),
          const Duration(milliseconds: 500),
        ]),
      );
    });

    test('shrinks toward Duration.zero or nearest bound', () async {
      late PropertyFailure<Duration> caught;
      try {
        await forAll(
          durationStrategy(
            min: Duration.zero,
            max: const Duration(seconds: 10),
          ),
          (d) {
            expect(d, lessThan(const Duration(seconds: 2)));
          },
          includeEdgeCases: false,
          seed: 42,
        );
        fail('Expected PropertyFailure');
      } on PropertyFailure<Duration> catch (e) {
        caught = e;
      }

      expect(caught.shrunkValue, equals(const Duration(seconds: 2)));

      final outOfRange = durationStrategy(
        min: const Duration(seconds: 1),
        max: const Duration(seconds: 5),
      ).shrink(Duration.zero);
      expect(outOfRange, isEmpty);
    });
  });

  group('DateTimeStrategy', () {
    test('validates bounds in factory and constructor', () {
      expect(
        () => dateTimeStrategy(
          min: DateTime.utc(2025, 1, 2),
          max: DateTime.utc(2025, 1, 1),
        ),
        throwsArgumentError,
      );
      expect(
        () => DateTimeStrategy(
          minMicrosecondsSinceEpoch: 100,
          maxMicrosecondsSinceEpoch: 50,
        ),
        throwsAssertionError,
      );
    });

    test(
      'generates DateTimes within bounds, respects isUtc, and formats ISO-8601',
      () {
        final minDt = DateTime.utc(2020, 1, 1);
        final maxDt = DateTime.utc(2025, 12, 31);
        final utcStrat = dateTimeStrategy(min: minDt, max: maxDt, isUtc: true);

        final r1 = Random(99);
        final r2 = Random(99);
        final first = List.generate(50, (_) => utcStrat.generate(r1));
        final second = List.generate(50, (_) => utcStrat.generate(r2));
        expect(first, equals(second));
        for (final dt in first) {
          expect(dt.isUtc, isTrue);
          expect(!dt.isBefore(minDt) && !dt.isAfter(maxDt), isTrue);
        }

        final localStrat = dateTimeStrategy(
          min: minDt,
          max: maxDt,
          isUtc: false,
        );
        expect(localStrat.generate(Random(1)).isUtc, isFalse);

        expect(
          utcStrat.describeValue(DateTime.utc(2024, 6, 1, 12, 30)),
          equals('2024-06-01T12:30:00.000Z'),
        );
      },
    );

    test('shrinks toward Unix epoch or nearest bound', () async {
      final minDt = DateTime.utc(2020, 1, 1);
      final threshold = DateTime.utc(2022, 6, 1);
      final maxDt = DateTime.utc(2026, 1, 1);

      late PropertyFailure<DateTime> caught;
      try {
        await forAll(
          dateTimeStrategy(min: minDt, max: maxDt),
          (dt) {
            expect(dt.isBefore(threshold), isTrue);
          },
          includeEdgeCases: false,
          seed: 42,
        );
        fail('Expected PropertyFailure');
      } on PropertyFailure<DateTime> catch (e) {
        caught = e;
      }

      expect(caught.shrunkValue, equals(threshold));

      final defaultStrat = dateTimeStrategy();
      expect(
        defaultStrat.edgeCases.first.value,
        equals(DateTime.fromMicrosecondsSinceEpoch(0, isUtc: true)),
      );
    });
  });
}
