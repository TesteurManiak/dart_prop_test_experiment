# flutter_prop_testing

![GitHub License](https://img.shields.io/github/license/TesteurManiak/dart_prop_test_experiment)

Exploring a Hypothesis-inspired property-based testing API (`forAll`, test strategies, `WidgetTester` integration, and stateful command testing) in Dart and Flutter.

## Features

- **`TestStrategy<T>` & `Shrinkable<T>` rose-tree combinators**: `.map()`, `.where()` (with deduplicated shrink passes), `.flatMap()`, and `.nullable()` (`NullableStrategy` / `nullableStrategy`), plus `setUp`, `tearDown`, and `describeValue` hooks.
- **Primitive & temporal strategies**: `boolStrategy` / `BoolStrategy`, `intStrategy` / `IntStrategy` (arbitrary `[min, max]` ranges including 64-bit extremes), `doubleStrategy` / `DoubleStrategy` (with `DoubleStrategy.ieee754()` for `NaN`, infinities, and `-0.0`), `stringStrategy` / `StringStrategy` (whitespace, punctuation, multi-byte/emoji Unicode, and custom charsets), `durationStrategy` / `DurationStrategy`, `dateTimeStrategy` / `DateTimeStrategy`, `emailStrategy` / `EmailStrategy`, and `uriStrategy` / `UriStrategy`.
- **Structured & choice generators**: `listStrategy` / `ListStrategy`, `setStrategy` / `SetStrategy`, `mapStrategy` / `MapStrategy`, record combinators (`combine2`, `combine3`, `combine4`), `oneOf`, and `elementOf`.
- **Deterministic edge-case injection & shrink budgets**: `includeEdgeCases` tests boundary cases before random generation, while `maxShrinks`, `maxShrinkEvaluations`, and `shrinkTimeout` bound shrinking time and produce LLM/CI-friendly `PropertyFailure` diagnostics with reproducible `seed` replay.
- **Flutter widget property runner (`forAllWidgets`)**: captures `FlutterError` / layout overflows, unmounts the widget tree between candidates, and provides `WidgetPumpStrategy` (`none`, `singleFrame`, `settle`).
- **Stateful command-based testing (`forAllCommands`)**: models and tests stateful systems via `PropertyCommand<Sut, Model>`, state-dependent `CommandRule`s, and `commandSequenceStrategy` with precondition-aware subsequence and argument shrinking plus `CommandStepFailure` diagnostics.

## Getting started

Add the package to your `dev_dependencies` in `pubspec.yaml`:

```yaml
dev_dependencies:
  flutter_prop_testing:
    git:
      url: https://github.com/TesteurManiak/flutter_prop_testing.git
```

### AI Agent Skills

This package bundles dedicated [Agent Skills](https://dart.dev/tools/agent-skills) under `skills/` so AI coding assistants can author idiomatic property, widget, and stateful tests:

- `flutter-prop-testing-property-testing`: Pure Dart property tests (`forAll`), built-in strategies, combinators, shrink budgets, and custom `TestStrategy` rules.
- `flutter-prop-testing-widget-testing`: Flutter widget property tests (`forAllWidgets`, `WidgetPumpStrategy`, overflow shrinking, and tree isolation).
- `flutter-prop-testing-stateful-testing`: Model-based stateful tests (`forAllCommands`, `PropertyCommand`, `CommandRule`, and precondition-aware sequence shrinking).

Consumer projects can install them with [`package:skills`](https://pub.dev/packages/skills):

```bash
dart run skills@ get
```

## Usage

### Pure Dart / Unit Tests & Combinators

```dart
test('sorted list preserves elements and length', () async {
  final pairStrategy = combine2(
    listStrategy(intStrategy(min: -100, max: 100), maxLength: 30),
    intStrategy(min: 0, max: 10).map((n) => n * 2),
  );

  await forAll(
    pairStrategy,
    (pair) {
      final (items, offset) = pair;
      final shifted = items.map((x) => x + offset).toList()..sort();
      expect(shifted, hasLength(items.length));
    },
    maxShrinkEvaluations: 500,
    shrinkTimeout: const Duration(seconds: 2),
  );
});
```

### Flutter Widget Tests

```dart
testWidgets('trims and bounds submitted comments', (tester) async {
  const maxCommentLength = 280;

  await forAllWidgets(
    tester,
    stringStrategy(maxLength: 1000),
    (tester, value) async {
      await tester.pumpWidget(CommentEditor(maxLength: maxCommentLength));
      await tester.enterText(find.byType(EditableText), value);
      await tester.tap(find.text('Submit'));
    },
    postCandidatePump: const WidgetPumpStrategy.settle(
      timeout: Duration(seconds: 1),
    ),
    cleanupPump: const WidgetPumpStrategy.singleFrame(),
  );
});
```

### Stateful / Command-Based Testing

```dart
class const IncrementCommand(final int delta)
    extends PropertyCommand<CounterSut, int> {
  @override
  String get description => 'Increment($delta)';

  @override
  int updateModel(int model) => model + delta;

  @override
  void execute(CounterSut sut, int updatedModel) => sut.add(delta);
}

test('counter matches reference model across command sequences', () async {
  await forAllCommands<CounterSut, int>(
    createSut: CounterSut.new,
    createModel: () => 0,
    commands: [
      intStrategy(min: 1, max: 10).map(IncrementCommand.new),
    ],
    rules: [
      (model) => model > 0 ? resetCommandStrategy : null,
    ],
    checkInvariant: (sut, model) => expect(sut.value, equals(model)),
    tearDownSut: (sut) => sut.dispose(),
  );
});
```

## Additional information

Based on the pseudo-code concepts from [Property-Based Testing in Flutter with Hypothesis-Like Libraries](https://vibe-studio.ai/insights/property-based-testing-in-flutter-with-hypothesis-like-libraries).
