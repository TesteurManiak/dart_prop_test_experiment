import 'dart:async';
import 'dart:math' show Random;

import 'package:dart_prop_test_experiment/dart_prop_test_experiment.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../test_utils/widgets/comment_editor.dart';

class _TrackingIntStrategy extends TestStrategy<int> {
  _TrackingIntStrategy(this._inner);

  final TestStrategy<int> _inner;
  final List<int> setUpValues = [];
  final List<int> tearDownValues = [];

  @override
  int generate(Random rand) => _inner.generate(rand);

  @override
  Iterable<int> shrink(int value) => _inner.shrink(value);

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

    test(
      'calls setUp and tearDown for initial and shrunk candidates',
      () async {
        final strategy = _TrackingIntStrategy(intStrategy(min: 1, max: 20));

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
          throwsA(
            isA<PropertyFailure<int>>()
                .having((f) => f.cause, 'cause', isA<StateError>())
                .having((f) => f.shrunkValue, 'shrunkValue', equals(1)),
          ),
        );

        expect(strategy.setUpValues.length, greaterThanOrEqualTo(1));
        expect(
          strategy.tearDownValues,
          equals(strategy.setUpValues.map((v) => v * 2).toList()),
        );
      },
    );

    test(
      'shrinks failing intStrategy counterexample to exact boundary',
      () async {
        late PropertyFailure<int> caught;
        try {
          await forAll(
            intStrategy(min: 0, max: 1000),
            (value) {
              expect(value, lessThan(42));
            },
            iterations: 100,
            seed: 42,
          );
          fail('Expected PropertyFailure to be thrown');
        } on PropertyFailure<int> catch (e) {
          caught = e;
        }

        expect(caught.originalValue, greaterThanOrEqualTo(42));
        expect(caught.shrunkValue, equals(42));
        expect(caught.shrinkSteps, greaterThan(0));
        expect(caught.seed, equals(42));
        expect(caught.toString(), contains('Minimal counterexample: 42'));
      },
    );

    test(
      'shrinks failing stringStrategy counterexample to minimal string',
      () async {
        late PropertyFailure<String> caught;
        try {
          await forAll(
            stringStrategy(minLength: 1, maxLength: 30),
            (value) {
              // Fails whenever the string has at least 3 characters.
              expect(value.length, lessThan(3));
            },
            iterations: 50,
            seed: 7,
          );
          fail('Expected PropertyFailure to be thrown');
        } on PropertyFailure<String> catch (e) {
          caught = e;
        }

        expect(caught.shrunkValue, equals('aaa'));
        expect(caught.shrinkSteps, greaterThan(0));
      },
    );

    test('disables shrinking when maxShrinks is 0', () async {
      late PropertyFailure<int> caught;
      try {
        await forAll(
          intStrategy(min: 100, max: 1000),
          (value) {
            expect(value, lessThan(50));
          },
          iterations: 10,
          maxShrinks: 0,
          seed: 42,
        );
        fail('Expected PropertyFailure to be thrown');
      } on PropertyFailure<int> catch (e) {
        caught = e;
      }

      expect(caught.shrunkValue, equals(caught.originalValue));
      expect(caught.shrinkSteps, equals(0));
    });

    test(
      'throws ArgumentError when iterations or maxShrinks is negative',
      () async {
        await expectLater(
          () => forAll(intStrategy(), (_) {}, iterations: -1),
          throwsArgumentError,
        );
        await expectLater(
          () => forAll(intStrategy(), (_) {}, maxShrinks: -1),
          throwsArgumentError,
        );
      },
    );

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

    testWidgets(
      'supports README CommentEditor widget test with stringStrategy',
      (tester) async {
        const maxCommentLength = 280;

        String findStoredComment() => tester
            .state<CommentEditorState>(find.byType(CommentEditor))
            .storedComment;

        await forAll(
          stringStrategy(maxLength: 1000),
          (value) async {
            await tester.pumpWidget(
              CommentEditor(key: UniqueKey(), maxLength: maxCommentLength),
            );
            await tester.enterText(find.byType(EditableText), value);
            await tester.tap(find.text('Submit'));
            await tester.pumpAndSettle();

            final stored = findStoredComment();
            expect(stored.length <= maxCommentLength, isTrue);
            expect(!stored.startsWith(' ') && !stored.endsWith(' '), isTrue);
          },
          iterations: 30,
          seed: 42,
        );

        // Verify that omitting whitespace trimming is caught and shrunk.
        late PropertyFailure<String> caught;
        try {
          await forAll(
            stringStrategy(maxLength: 200),
            (value) async {
              await tester.pumpWidget(
                CommentEditor(
                  key: UniqueKey(),
                  maxLength: maxCommentLength,
                  trimOnSubmit: false,
                ),
              );
              await tester.enterText(find.byType(EditableText), value);
              await tester.tap(find.text('Submit'));
              await tester.pumpAndSettle();

              final stored = findStoredComment();
              expect(!stored.startsWith(' ') && !stored.endsWith(' '), isTrue);
            },
            iterations: 30,
            seed: 42,
          );
          fail('Expected untrimmed comment submission to fail');
        } on PropertyFailure<String> catch (e) {
          caught = e;
        }

        expect(caught.shrunkValue, equals(' '));
      },
    );
  });
}
