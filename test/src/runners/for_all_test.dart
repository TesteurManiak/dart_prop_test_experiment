import 'dart:async';
import 'dart:math' show Random;

import 'package:dart_prop_test_experiment/dart_prop_test_experiment.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

class _TrackingIntStrategy extends TestStrategy<int> {
  _TrackingIntStrategy(this._inner);

  final TestStrategy<int> _inner;
  final List<int> setUpValues = [];
  final List<int> tearDownValues = [];

  @override
  int generate(Random rand) => _inner.generate(rand);

  @override
  FutureOr<int> setUp(int value) {
    setUpValues.add(value);
    return value * 2;
  }

  @override
  FutureOr<void> tearDown(int value) {
    tearDownValues.add(value);
  }
}

void main() {
  group('forAll', () {
    test('runs the callback for the requested number of iterations', () async {
      final seen = <int>[];

      await forAll(
        intStrategy(min: -100, max: 100),
        (value) {
          seen.add(value);
          expect(value + 0, equals(value));
        },
        iterations: 20,
        seed: 42,
      );

      expect(seen, hasLength(20));
    });

    test('calls setUp and tearDown even when callback throws', () async {
      final strategy = _TrackingIntStrategy(intStrategy(min: 1, max: 5));

      await expectLater(
        () => forAll(
          strategy,
          (value) {
            expect(value.isEven, isTrue);
            throw StateError('boom');
          },
          iterations: 5,
          seed: 1,
        ),
        throwsStateError,
      );

      expect(strategy.setUpValues, hasLength(1));
      expect(
        strategy.tearDownValues,
        equals([strategy.setUpValues.single * 2]),
      );
    });

    test('throws ArgumentError when iterations is negative', () async {
      await expectLater(
        () => forAll(intStrategy(), (_) {}, iterations: -1),
        throwsArgumentError,
      );
    });

    testWidgets('works inside testWidgets using captured WidgetTester', (
      tester,
    ) async {
      await forAll(
        intStrategy(min: -100, max: 100),
        (value) async {
          await tester.pumpWidget(
            Directionality(
              key: UniqueKey(),
              textDirection: TextDirection.ltr,
              child: Text('$value'),
            ),
          );
          expect(find.text('$value'), findsOneWidget);
          expect(tester.takeException(), isNull);
        },
        iterations: 15,
        seed: 7,
      );
    });
  });
}
