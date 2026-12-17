# dart_prop_test_experiment

Exploring a Hypothesis-inspired property-based testing API (`forAll`, test strategies, and `WidgetTester` integration) in Dart and Flutter.

## Features

- `TestStrategy<T>` abstraction with `generate`, `setUp`, `tearDown`, and `describeValue` hooks.
- `intStrategy` / `IntStrategy` for generating integers across arbitrary inclusive `[min, max]` ranges (including ranges larger than `2^32` and 64-bit integer extremes).
- `forAll` async property runner that works inside both `test(...)` and `testWidgets(...)` (capturing `WidgetTester` via closure).

## Getting started

Add the package to your `dev_dependencies` in `pubspec.yaml`:

```yaml
dev_dependencies:
  dart_prop_test_experiment:
    git:
      url: https://github.com/TesteurManiak/dart_prop_test_experiment.git
```

## Usage

### Pure Dart / Unit Tests

```dart
import 'package:dart_prop_test_experiment/dart_prop_test_experiment.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('addition with zero is an identity', () async {
    await forAll(
      intStrategy(min: -1000, max: 1000),
      (x) {
        expect(x + 0, equals(x));
      },
      iterations: 100,
      seed: 42,
    );
  });
}
```

### Flutter Widget Tests

```dart
import 'package:dart_prop_test_experiment/dart_prop_test_experiment.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('renders generated integer values', (tester) async {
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
      iterations: 50,
    );
  });
}
```

## Additional information

Based on the pseudo-code concepts from [Property-Based Testing in Flutter with Hypothesis-Like Libraries](https://vibe-studio.ai/insights/property-based-testing-in-flutter-with-hypothesis-like-libraries).
