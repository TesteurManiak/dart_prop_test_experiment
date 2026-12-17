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

    test('throws ArgumentError when both rand and seed are provided', () async {
      await expectLater(
        () => forAll(intStrategy(), (_) {}, rand: Random(1), seed: 1),
        throwsArgumentError,
      );
    });

    test(
      'auto-generates a reproducible seed on failure when seed is omitted',
      () async {
        late PropertyFailure<int> firstFailure;
        try {
          await forAll(intStrategy(min: 0, max: 1000), (value) {
            expect(value, lessThan(42));
          }, iterations: 100);
          fail('Expected PropertyFailure to be thrown');
        } on PropertyFailure<int> catch (e) {
          firstFailure = e;
        }

        expect(firstFailure.seed, isNotNull);
        expect(
          firstFailure.toString(),
          contains('(seed: ${firstFailure.seed})'),
        );

        late PropertyFailure<int> replayedFailure;
        try {
          await forAll(
            intStrategy(min: 0, max: 1000),
            (value) {
              expect(value, lessThan(42));
            },
            iterations: 100,
            seed: firstFailure.seed,
          );
          fail('Expected PropertyFailure to be thrown');
        } on PropertyFailure<int> catch (e) {
          replayedFailure = e;
        }

        expect(
          replayedFailure.originalValue,
          equals(firstFailure.originalValue),
        );
        expect(replayedFailure.shrunkValue, equals(firstFailure.shrunkValue));
        expect(replayedFailure.iteration, equals(firstFailure.iteration));
        expect(replayedFailure.shrinkSteps, equals(firstFailure.shrinkSteps));
      },
    );

    test(
      'omits seed on PropertyFailure when custom rand is provided',
      () async {
        late PropertyFailure<int> caught;
        try {
          await forAll(
            intStrategy(min: 100, max: 1000),
            (value) {
              expect(value, lessThan(50));
            },
            iterations: 10,
            rand: Random(7),
          );
          fail('Expected PropertyFailure to be thrown');
        } on PropertyFailure<int> catch (e) {
          caught = e;
        }

        expect(caught.seed, isNull);
        expect(caught.toString(), isNot(contains('(seed:')));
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

    group('edge case injection', () {
      test(
        'injects up to iterations ~/ 2 edgeCases before random generation',
        () async {
          final seen = <int>[];
          await forAll(
            intStrategy(min: -1000000, max: 1000000),
            (value) {
              seen.add(value);
            },
            iterations: 10,
            seed: 42,
          );

          expect(seen, hasLength(10));
          expect(seen.take(5), equals([0, 1, -1, -1000000, 1000000]));
        },
      );

      test('respects includeEdgeCases: false', () async {
        final seen = <int>[];
        await forAll(
          intStrategy(min: -1000000, max: 1000000),
          (value) {
            seen.add(value);
          },
          iterations: 6,
          includeEdgeCases: false,
          seed: 42,
        );

        expect(seen, hasLength(6));
        expect(seen, isNot(contains(0)));
        expect(seen, isNot(contains(-1000000)));
        expect(seen, isNot(contains(1000000)));
      });
    });

    group('shrink budgets and PropertyFailure formatting', () {
      test('validates maxShrinkEvaluations and shrinkTimeout', () async {
        await expectLater(
          () => forAll(intStrategy(), (_) {}, maxShrinkEvaluations: -1),
          throwsArgumentError,
        );
        await expectLater(
          () => forAll(
            intStrategy(),
            (_) {},
            shrinkTimeout: const Duration(milliseconds: -1),
          ),
          throwsArgumentError,
        );
      });

      test('stops shrinking at maxShrinkEvaluations and sets shrinkBudgetExhausted', () async {
        late PropertyFailure<int> caught;
        try {
          await forAll(
            intStrategy(min: 0, max: 1000),
            (value) {
              expect(value, lessThan(42));
            },
            iterations: 20,
            maxShrinkEvaluations: 3,
            seed: 42,
          );
          fail('Expected PropertyFailure to be thrown');
        } on PropertyFailure<int> catch (e) {
          caught = e;
        }

        expect(caught.shrinkEvaluations, equals(3));
        expect(caught.shrinkBudgetExhausted, isTrue);
        expect(caught.shrunkValue, greaterThan(42));
      });

      test('sets shrinkBudgetExhausted when maxShrinks stops shrinking with remaining candidates', () async {
        late PropertyFailure<int> capped;
        try {
          await forAll(
            intStrategy(min: 0, max: 1000),
            (value) => expect(value, lessThan(42)),
            iterations: 20,
            maxShrinks: 1,
            seed: 42,
          );
          fail('Expected PropertyFailure to be thrown');
        } on PropertyFailure<int> catch (e) {
          capped = e;
        }
        expect(capped.shrinkSteps, equals(1));
        expect(capped.shrinkBudgetExhausted, isTrue);

        late PropertyFailure<int> alreadyMinimal;
        try {
          await forAll(
            intStrategy(min: 0, max: 100),
            (value) => expect(value, lessThan(0)),
            iterations: 10,
            maxShrinks: 0,
            seed: 42,
          );
          fail('Expected PropertyFailure to be thrown');
        } on PropertyFailure<int> catch (e) {
          alreadyMinimal = e;
        }
        expect(alreadyMinimal.shrunkValue, equals(0));
        expect(alreadyMinimal.shrinkSteps, equals(0));
        expect(alreadyMinimal.shrinkBudgetExhausted, isFalse);
      });

      test(
        'sets shrinkBudgetExhausted to false when shrunk to a leaf',
        () async {
          late PropertyFailure<int> caught;
          try {
            await forAll(
              intStrategy(min: 0, max: 1000),
              (value) {
                expect(value, lessThan(42));
              },
              iterations: 20,
              maxShrinkEvaluations: 500,
              seed: 42,
            );
            fail('Expected PropertyFailure to be thrown');
          } on PropertyFailure<int> catch (e) {
            caught = e;
          }

          expect(caught.shrunkValue, equals(42));
          expect(caught.shrinkEvaluations, greaterThan(0));
          expect(caught.shrinkBudgetExhausted, isFalse);
        },
      );

      test(
        'stops shrinking when shrinkTimeout elapses with remaining candidates',
        () async {
          late PropertyFailure<int> caught;
          try {
            await forAll(
              intStrategy(min: 0, max: 1000),
              (value) async {
                if (value >= 42) {
                  await Future<void>.delayed(const Duration(milliseconds: 12));
                  fail('too big');
                }
              },
              iterations: 20,
              shrinkTimeout: const Duration(milliseconds: 20),
              seed: 42,
            );
            fail('Expected PropertyFailure to be thrown');
          } on PropertyFailure<int> catch (e) {
            caught = e;
          }

          expect(caught.shrinkBudgetExhausted, isTrue);
          expect(caught.shrinkEvaluations, lessThan(50));
        },
      );

      test('formats LLM-friendly PropertyFailure report with and without seed', () async {
        late PropertyFailure<int> withSeed;
        try {
          await forAll(
            intStrategy(min: 0, max: 1000),
            (value) => expect(value, lessThan(42)),
            iterations: 20,
            seed: 42,
          );
          fail('Expected PropertyFailure to be thrown');
        } on PropertyFailure<int> catch (e) {
          withSeed = e;
        }

        final reportWithSeed = withSeed.toString();
        expect(
          reportWithSeed,
          contains(
            'PropertyFailure after ${withSeed.iteration + 1} iteration(s) (seed: 42):',
          ),
        );
        expect(reportWithSeed, contains('  Minimal counterexample: 42'));
        expect(
          reportWithSeed,
          contains('  Original failing value: ${withSeed.originalDescription}'),
        );
        expect(
          reportWithSeed,
          contains(
            '  Shrinking: ${withSeed.shrinkSteps} step(s) across '
            '${withSeed.shrinkEvaluations} evaluation(s) '
            '(budget exhausted: false)',
          ),
        );
        expect(
          reportWithSeed,
          contains('  Replay: pass `seed: 42` to forAll / forAllWidgets'),
        );
        expect(reportWithSeed, contains('  Cause: '));

        late PropertyFailure<int> withoutSeed;
        try {
          await forAll(
            intStrategy(min: 0, max: 1000),
            (value) => expect(value, lessThan(42)),
            iterations: 20,
            rand: Random(42),
          );
          fail('Expected PropertyFailure to be thrown');
        } on PropertyFailure<int> catch (e) {
          withoutSeed = e;
        }

        final reportWithoutSeed = withoutSeed.toString();
        expect(reportWithoutSeed, isNot(contains('(seed:')));
        expect(reportWithoutSeed, isNot(contains('Replay:')));
        expect(reportWithoutSeed, contains('  Minimal counterexample: 42'));
      });
    });
  });
}
