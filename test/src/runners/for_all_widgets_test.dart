import 'dart:math' show Random;

import 'package:dart_prop_test_experiment/dart_prop_test_experiment.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../test_utils/widgets/comment_editor.dart';

class _StatefulCounterProbe extends StatefulWidget {
  const _StatefulCounterProbe({required this.label});

  final String label;

  @override
  State<_StatefulCounterProbe> createState() => _StatefulCounterProbeState();
}

class _StatefulCounterProbeState extends State<_StatefulCounterProbe> {
  int tapCount = 0;

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.ltr,
      child: GestureDetector(
        onTap: () => setState(() => tapCount++),
        child: Text('${widget.label}:$tapCount'),
      ),
    );
  }
}

class _InfiniteAnimationProbe extends StatefulWidget {
  const _InfiniteAnimationProbe({required this.label});

  final String label;

  @override
  State<_InfiniteAnimationProbe> createState() =>
      _InfiniteAnimationProbeState();
}

class _InfiniteAnimationProbeState extends State<_InfiniteAnimationProbe>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 200),
    )..repeat();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.ltr,
      child: AnimatedBuilder(
        animation: _controller,
        builder: (context, _) => Text('${widget.label}:${_controller.value}'),
      ),
    );
  }
}

void main() {
  group('forAllWidgets', () {
    testWidgets(
      'catches RenderFlex overflow errors and shrinks to minimal overflowing text',
      (tester) async {
        final previousOnError = FlutterError.onError;

        late PropertyFailure<String> caught;
        try {
          await forAllWidgets(
            tester,
            stringStrategy(
              minLength: 1,
              maxLength: 30,
              includeWhitespace: false,
              includePunctuation: false,
              includeUnicode: false,
            ),
            (tester, value) async {
              await tester.pumpWidget(
                Directionality(
                  textDirection: TextDirection.ltr,
                  child: Align(
                    alignment: Alignment.topLeft,
                    child: SizedBox(
                      width: 40,
                      child: Row(
                        children: [
                          Text(value, style: const TextStyle(fontSize: 20)),
                        ],
                      ),
                    ),
                  ),
                ),
              );
            },
            iterations: 50,
            seed: 42,
          );
          fail('Expected PropertyFailure to be thrown');
        } on PropertyFailure<String> catch (e) {
          caught = e;
        }

        expect(FlutterError.onError, equals(previousOnError));
        expect(caught.cause, isA<FlutterError>());
        expect(caught.cause.toString(), contains('RenderFlex overflowed'));
        expect(caught.shrunkValue, equals('aaa'));
        expect(caught.shrinkSteps, greaterThan(0));
        expect(caught.seed, equals(42));
      },
    );

    testWidgets(
      'resets StatefulWidget state between iterations without UniqueKey',
      (tester) async {
        await forAllWidgets(
          tester,
          intStrategy(min: 1, max: 50),
          (tester, value) async {
            await tester.pumpWidget(_StatefulCounterProbe(label: '$value'));
            expect(find.text('$value:0'), findsOneWidget);

            await tester.tap(find.byType(GestureDetector));
            await tester.pump();
            expect(find.text('$value:1'), findsOneWidget);
          },
          iterations: 15,
          seed: 9,
        );
      },
    );

    testWidgets(
      'resets CommentEditor state without UniqueKey and shrinks untrimmed failure',
      (tester) async {
        const maxCommentLength = 280;

        String findStoredComment() => tester
            .state<CommentEditorState>(find.byType(CommentEditor))
            .storedComment;

        await forAllWidgets(
          tester,
          stringStrategy(maxLength: 1000),
          (tester, value) async {
            await tester.pumpWidget(
              const CommentEditor(maxLength: maxCommentLength),
            );
            expect(findStoredComment(), isEmpty);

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

        late PropertyFailure<String> caught;
        try {
          await forAllWidgets(
            tester,
            stringStrategy(maxLength: 200),
            (tester, value) async {
              await tester.pumpWidget(
                const CommentEditor(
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

    testWidgets(
      'supports failOnFlutterError: false when callback inspects takeException',
      (tester) async {
        await forAllWidgets(
          tester,
          stringStrategy(
            minLength: 10,
            maxLength: 20,
            includeWhitespace: false,
            includePunctuation: false,
            includeUnicode: false,
          ),
          (tester, value) async {
            await tester.pumpWidget(
              Directionality(
                textDirection: TextDirection.ltr,
                child: Align(
                  alignment: Alignment.topLeft,
                  child: SizedBox(
                    width: 40,
                    child: Row(
                      children: [
                        Text(value, style: const TextStyle(fontSize: 20)),
                      ],
                    ),
                  ),
                ),
              ),
            );
            expect(tester.takeException(), isA<FlutterError>());
          },
          iterations: 5,
          seed: 1,
          failOnFlutterError: false,
        );
      },
    );

    testWidgets('throws ArgumentError when both rand and seed are provided', (
      tester,
    ) async {
      await expectLater(
        () => forAllWidgets(
          tester,
          intStrategy(),
          (_, _) {},
          rand: Random(1),
          seed: 1,
        ),
        throwsArgumentError,
      );
    });

    testWidgets(
      'WidgetPumpStrategy.singleFrame works cleanly with infinite animations',
      (tester) async {
        await forAllWidgets(
          tester,
          intStrategy(min: 1, max: 50),
          (tester, value) async {
            await tester.pumpWidget(_InfiniteAnimationProbe(label: '$value'));
            expect(find.textContaining('$value:'), findsOneWidget);
          },
          iterations: 10,
          seed: 7,
          postCandidatePump: const WidgetPumpStrategy.singleFrame(
            Duration(milliseconds: 50),
          ),
          cleanupPump: const WidgetPumpStrategy.singleFrame(),
        );
      },
    );

    testWidgets(
      'WidgetPumpStrategy.settle times out fast on infinite animations instead of hanging',
      (tester) async {
        late PropertyFailure<int> caught;
        try {
          await forAllWidgets(
            tester,
            intStrategy(min: 1, max: 20),
            (tester, value) async {
              await tester.pumpWidget(_InfiniteAnimationProbe(label: '$value'));
            },
            iterations: 5,
            maxShrinks: 0,
            seed: 7,
            postCandidatePump: const WidgetPumpStrategy.settle(
              step: Duration(milliseconds: 50),
              timeout: Duration(milliseconds: 300),
            ),
          );
          fail('Expected PropertyFailure due to pumpAndSettle timeout');
        } on PropertyFailure<int> catch (e) {
          caught = e;
        }

        expect(caught.cause, isA<FlutterError>());
        expect(caught.cause.toString(), contains('pumpAndSettle timed out'));
      },
    );

    testWidgets('forwards shrink budgets and includeEdgeCases to forAll', (
      tester,
    ) async {
      late PropertyFailure<int> caught;
      try {
        await forAllWidgets(
          tester,
          intStrategy(min: 0, max: 1000),
          (tester, value) async {
            await tester.pumpWidget(
              Directionality(
                textDirection: TextDirection.ltr,
                child: Text('$value'),
              ),
            );
            expect(value, lessThan(42));
          },
          iterations: 10,
          maxShrinkEvaluations: 1,
          seed: 42,
        );
        fail('Expected PropertyFailure to be thrown');
      } on PropertyFailure<int> catch (e) {
        caught = e;
      }

      expect(caught.shrinkEvaluations, equals(1));
      expect(caught.shrinkBudgetExhausted, isTrue);
    });
  });
}
