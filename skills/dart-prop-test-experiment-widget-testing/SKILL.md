---
name: dart-prop-test-experiment-widget-testing
description: >-
  Write property-based Flutter widget tests using `forAllWidgets` and
  `WidgetPumpStrategy` from package:dart_prop_test_experiment. Use when fuzzing
  or verifying Flutter UI components, text inputs, responsive layouts, or
  `RenderFlex` overflow resistance across generated inputs inside `testWidgets`.
---

# Property-Based Flutter Widget Testing (`forAllWidgets`)

Use `forAllWidgets` and `WidgetPumpStrategy` from `package:dart_prop_test_experiment/dart_prop_test_experiment.dart` to run property-based tests inside Flutter's `testWidgets`, automatically isolating widget state between candidates and shrinking layout/framework errors (such as `RenderFlex overflowed`) to minimal counterexamples.

For composing complex input strategies (`combine2`, `stringStrategy`, `intStrategy`, `.map`), see `dart-prop-test-experiment-property-testing`.

## Core Workflow

1. Wrap the property inside `testWidgets(...)` and `await forAllWidgets(tester, strategy, (tester, value) async { ... })`.
2. Mount the widget under test inside the `forAllWidgets` callback (`await tester.pumpWidget(...)`) using the generated `value`.
3. Configure `postCandidatePump` and `cleanupPump` with `WidgetPumpStrategy` to match your widget's animation behavior.

```dart
import 'package:dart_prop_test_experiment/dart_prop_test_experiment.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('profile header never overflows across usernames and widths', (
    tester,
  ) async {
    final inputStrategy = combine2(
      stringStrategy(maxLength: 120),
      intStrategy(min: 240, max: 800),
    );

    await forAllWidgets(
      tester,
      inputStrategy,
      (tester, input) async {
        final (username, width) = input;
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: SizedBox(
                width: width.toDouble(),
                child: ProfileHeader(username: username),
              ),
            ),
          ),
        );
        expect(find.byType(ProfileHeader), findsOneWidget);
      },
      iterations: 50,
      postCandidatePump: const WidgetPumpStrategy.singleFrame(),
    );
  });
}
```

## Choosing the Right `WidgetPumpStrategy`

`forAllWidgets` pumps frames at two lifecycle points:
- **`postCandidatePump`** (default: `const WidgetPumpStrategy.none()`): runs right after your callback finishes before checking assertions/errors.
- **`cleanupPump`** (default: `const WidgetPumpStrategy.singleFrame()`): runs after unmounting the widget tree when `resetWidgetTree` is `true`.

| Strategy | When to Use |
| :--- | :--- |
| `const WidgetPumpStrategy.none()` | Your callback already calls `tester.pumpWidget` / `tester.pump` explicitly and needs no extra trailing frame. |
| `const WidgetPumpStrategy.singleFrame([duration])` | **Recommended default for animated or indeterminate UIs** (e.g. `CircularProgressIndicator`, repeating `AnimationController`). Safe against infinite animation timeouts. |
| `const WidgetPumpStrategy.settle({step, timeout})` | Finite transitions (dialogs, navigation, button ink ripples) that must finish settling before teardown or layout verification. Always set a tight `timeout` (e.g. `Duration(seconds: 1)`). |

## Critical Rules & Pitfalls

- **Never use `forAll` directly with `WidgetTester`**: Standard `forAll` does not intercept `FlutterError.onError`, call `tester.takeException()`, or unmount the widget tree between candidates. Multiple failing shrink evaluations in plain `forAll` will trip `TestWidgetsFlutterBinding`'s post-test unhandled exception check instead of reporting the shrunk counterexample.
- **Avoid `WidgetPumpStrategy.settle` (and `tester.pumpAndSettle`) on infinite animations**: Repeating animations will hit the settle timeout on *every* iteration and shrink candidate, drastically slowing down or failing the test. Use `WidgetPumpStrategy.singleFrame(...)` instead.
- **Keep `resetWidgetTree: true` (default) for stateful widgets**: Unmounting between candidates (`SizedBox.shrink(key: UniqueKey())` + `cleanupPump`) guarantees `TextEditingController`, `FocusNode`, `ScrollController`, and internal `State` fields do not leak from one candidate into the next or trigger duplicate `GlobalKey` collisions during shrinking.
- **Keep `failOnFlutterError: true` (default) to catch layout overflows**: When enabled, `RenderFlex` overflows and build/paint `FlutterError`s automatically fail the candidate and drive the shrinker toward the shortest string or smallest constraint that still overflows, while restoring `FlutterError.onError` cleanly afterward.
- **Bound iteration and shrink budgets for heavy widget trees**: `forAllWidgets` defaults to `iterations: 50` and `maxShrinkEvaluations: 300`. For complex screens, lower `iterations` (e.g. `25`–`40`) or set `shrinkTimeout: const Duration(seconds: 5)` to keep widget test suites fast.
