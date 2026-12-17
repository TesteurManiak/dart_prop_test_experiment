# dart_prop_test_experiment

Exploring a Hypothesis-inspired property-based testing API (`forAll`, test strategies, and `WidgetTester` integration) in Dart and Flutter.

## Features

- `TestStrategy<T>` abstraction with `generate`, `shrink`, `setUp`, `tearDown`, and `describeValue` hooks.
- `intStrategy` / `IntStrategy` for generating and shrinking integers across arbitrary inclusive `[min, max]` ranges (including ranges larger than `2^32` and 64-bit integer extremes).
- `stringStrategy` / `StringStrategy` for generating and shrinking strings with configurable whitespace, punctuation, multi-byte/emoji Unicode, and custom character sets.
- `forAll` async property runner with counterexample shrinking that works inside both `test(...)` and `testWidgets(...)` (capturing `WidgetTester` via closure).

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
test('addition with zero is an identity', () async {
  await forAll(
    intStrategy(min: -1000, max: 1000),
    (x) => expect(x + 0, equals(x)),
  );
});
```

### Flutter Widget Tests

```dart
testWidgets('trims and bounds submitted comments', (tester) async {
  const maxCommentLength = 280;

  await forAll(
    stringStrategy(maxLength: 1000),
    (value) async {
      await tester.pumpWidget(
        CommentEditor(key: UniqueKey(), maxLength: maxCommentLength),
      );
      await tester.enterText(find.byType(TextField), value);
      await tester.tap(find.text('Submit'));
      await tester.pumpAndSettle();
      final stored = findStoredComment();
      expect(stored.length <= maxCommentLength, isTrue);
      expect(!stored.startsWith(' ') && !stored.endsWith(' '), isTrue);
    },
  );
});
```

## Additional information

Based on the pseudo-code concepts from [Property-Based Testing in Flutter with Hypothesis-Like Libraries](https://vibe-studio.ai/insights/property-based-testing-in-flutter-with-hypothesis-like-libraries).
