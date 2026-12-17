# dart_prop_test_experiment

Exploring a Hypothesis-inspired property-based testing API (`forAll`, test strategies, `WidgetTester` integration, and stateful command testing) in Dart and Flutter.

## Features

- **`TestStrategy<T>` & `Shrinkable<T>` rose-tree combinators**: `.map()`, `.where()` (with deduplicated shrink passes), and `.flatMap()`, plus `setUp`, `tearDown`, and `describeValue` hooks.
- **Primitive strategies**: `intStrategy` / `IntStrategy` (arbitrary `[min, max]` ranges including 64-bit extremes) and `stringStrategy` / `StringStrategy` (whitespace, punctuation, multi-byte/emoji Unicode, and custom charsets).
- **Structured & choice generators**: `listStrategy` / `ListStrategy`, `mapStrategy` / `MapStrategy`, record combinators (`combine2`, `combine3`, `combine4`), `oneOf`, and `elementOf`.
- **Deterministic edge-case injection & shrink budgets**: `includeEdgeCases` tests boundary cases before random generation, while `maxShrinks`, `maxShrinkEvaluations`, and `shrinkTimeout` bound shrinking time and produce LLM/CI-friendly `PropertyFailure` diagnostics with reproducible `seed` replay.
- **Flutter widget property runner (`forAllWidgets`)**: captures `FlutterError` / layout overflows, unmounts the widget tree between candidates, and provides `WidgetPumpStrategy` (`none`, `singleFrame`, `settle`).
- **Stateful command-based testing (`forAllCommands`)**: models and tests stateful systems via `PropertyCommand<Sut, Model>`, state-dependent `CommandRule`s, and `commandSequenceStrategy` with precondition-aware subsequence and argument shrinking plus `CommandStepFailure` diagnostics.

## Getting started

Add the package to your `dev_dependencies` in `pubspec.yaml`:

```yaml
dev_dependencies:
  dart_prop_test_experiment:
    git:
      url: https://github.com/TesteurManiak/dart_prop_test_experiment.git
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
