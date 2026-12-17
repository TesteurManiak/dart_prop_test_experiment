---
name: dart-prop-test-experiment-property-testing
description: >-
  Write and debug Hypothesis-style property-based unit tests in Dart using
  package:dart_prop_test_experiment (`forAll`, `TestStrategy`, `boolStrategy`,
  `intStrategy`, `doubleStrategy`, `stringStrategy`, `durationStrategy`,
  `dateTimeStrategy`, `emailStrategy`, `uriStrategy`, `listStrategy`,
  `setStrategy`, `mapStrategy`, `combine2`/`3`/`4`, `oneOf`, `elementOf`, and
  `.map`/`.where`/`.flatMap`/`.nullable` combinators). Use when testing
  invariants, parsers, serializers, collections, or pure domain logic across
  generated inputs with automatic shrinking and deterministic seed replay.
---

# Property-Based Unit Testing (`forAll` & Strategies)

Use `package:dart_prop_test_experiment/dart_prop_test_experiment.dart` to test pure Dart functions, codecs, collections, and domain models against generated inputs with automatic rose-tree shrinking.

For Flutter `WidgetTester` flows, use `dart-prop-test-experiment-widget-testing` (`forAllWidgets`). For stateful systems or state machines, use `dart-prop-test-experiment-stateful-testing` (`forAllCommands`).

## Core Workflow

1. Import the single barrel library alongside `package:flutter_test/flutter_test.dart` (or `package:test/test.dart`):
   ```dart
   import 'package:dart_prop_test_experiment/dart_prop_test_experiment.dart';
   import 'package:flutter_test/flutter_test.dart';
   ```
2. Build a `TestStrategy<T>` from built-in factories and combinators.
3. Always `await forAll(...)` inside `test(...)` — `forAll` is asynchronous (`Future<void>`).
4. Assert invariants inside the callback (`expect(...)`). Any thrown failure triggers greedy shrinking and rethrows a `PropertyFailure<T>` containing the minimal counterexample and replay `seed`.

```dart
test('round-trip codec preserves arbitrary payloads', () async {
  final payloadStrategy = combine2(
    stringStrategy(minLength: 1, maxLength: 64),
    listStrategy(intStrategy(min: -1000, max: 1000), maxLength: 20),
  );

  await forAll(
    payloadStrategy,
    (pair) {
      final (label, numbers) = pair;
      final decoded = Payload.fromJson(Payload(label, numbers).toJson());
      expect(decoded.label, equals(label));
      expect(decoded.numbers, equals(numbers));
    },
    iterations: 100,
  );
});
```

## Strategy Selection Reference

| Goal | Strategy / Combinator | Key Notes |
| :--- | :--- | :--- |
| Booleans | `boolStrategy()` | Yields `false` then `true` in edge cases; shrinks `true` toward `false`. |
| Bounded integers | `intStrategy(min: -1000, max: 1000)` | Supports arbitrary 64-bit ranges; shrinks toward `0` (or nearest bound). |
| Floating-point numbers | `doubleStrategy(min: -1000.0, max: 1000.0)` / `const DoubleStrategy.ieee754()` | Overflow-safe sampling across `[min, max]`; opt in to `allowNan`, `allowInfinity`, and `includeNegativeZero`. Shrinks `NaN`/`±Infinity` to finite bounds and `-0.0` to `+0.0`. |
| Text / Unicode | `stringStrategy(minLength: 0, maxLength: 100)` | Includes ASCII, whitespace, punctuation, and BMP/emoji Unicode by default. Lengths are **UTF-16 code units** (`String.length`). |
| Restricted strings | `const StringStrategy.alphanumeric(...)`, `const StringStrategy.ascii(...)`, or `stringStrategy(charset: '...')` | Never pass unpaired UTF-16 surrogates in `charset`. If `charset` only has 2-unit runes (e.g. emojis), `[minLength, maxLength]` must include at least one even length. |
| Email addresses | `emailStrategy(maxLength: 254)` | Generates RFC 5321/5322/DNS-valid emails; configurable `allowSubAddressing`, `allowUppercase`, `includeRfcSpecials`, and `allowSingleLabelDomain`. |
| URIs | `uriStrategy(schemes: ['http', 'https'])` | Generates RFC 3986 `Uri` values with valid hostnames, non-default ports, path segments, query parameters, and fragments; shrinks toward `<firstScheme>://a.aa`. |
| Durations | `durationStrategy(min: ..., max: ...)` | Microsecond-precision `Duration` values shrinking toward `Duration.zero` (or nearest bound). |
| Timestamps | `dateTimeStrategy(min: ..., max: ..., isUtc: true)` | Microsecond-precision `DateTime` values (defaults to `1970-01-01`..`2100-01-01` UTC) shrinking toward Unix epoch (or nearest bound). |
| Lists | `listStrategy(elemStrategy, minLength: 0, maxLength: 20)` | Shrinks list length first (halving chunks), then shrinks individual elements. |
| Sets | `setStrategy(elemStrategy, minLength: 0, maxLength: 20)` | Enforces distinct elements (`maxElementAttempts: 1000`); shrinks size first, then collision-free elements. |
| Maps | `mapStrategy(keyStrategy, valStrategy, minLength: 0, maxLength: 20)` | Enforces distinct keys (`maxKeyAttempts: 1000`); shrinks entry count, then collision-free keys, then values. |
| Nullable values | `strategy.nullable(nullProbability: 0.2)` / `nullableStrategy(strategy)` | Injects `null` first in `edgeCases` and shrinks non-null values to `null` first before delegating to `strategy`. |
| Fixed tuples / records | `combine2(s1, s2)`, `combine3(...)`, `combine4(...)` | Yields Dart records `(A, B)` with independent per-field shrinking. Prefer over `.flatMap` when fields are independent. |
| Constant pick | `elementOf(['a', 'b', 'c'])` | Shrinks toward earlier elements in the list (place simplest element at index `0`). |
| Union / sum types | `oneOf([strategyA, strategyB])` | Shrinks toward earlier strategies in the list, as well as within the chosen strategy. |
| Domain objects | `strategy.map(MyModel.new)` | Preserves full underlying shrink tree without requiring an inverse function. |
| Dependent values | `outerStrategy.flatMap((x) => innerStrategy(x))` | Use only when inner bounds depend on `x` (e.g. valid index into a generated list). |
| Filtered domain | `strategy.where(predicate, maxAttempts: 1000)` | Only use for high-acceptance predicates; throws `StateError` if `maxAttempts` is exhausted. |

## Critical Rules & Pitfalls

- **Construct valid values instead of heavy filtering**: Avoid `.where((x) => x > 0)` or rare predicates; constrain bounds directly (`intStrategy(min: 1, max: 1000)`) or construct values via `.map(...)` and `combine2(...)`.
- **Prefer `combine2`/`3`/`4` over `.flatMap` for independent fields**: `combineN` shrinks all fields independently, whereas `.flatMap` must re-sample the inner strategy from a derived seed whenever the outer value shrinks.
- **Order `elementOf` and `oneOf` from simplest to most complex**: Both combinators shrink toward index `0`. Put the base/minimal case first (e.g. `oneOf([leafStrategy, branchStrategy])`).
- **Bound expensive properties with shrink budgets**: When testing slow operations, pass `maxShrinks`, `maxShrinkEvaluations`, and `shrinkTimeout` to `forAll` so CI runs never hang during shrinking:
  ```dart
  await forAll(
    strategy,
    (value) async => verifyExpensiveOperation(value),
    iterations: 50,
    maxShrinks: 50,
    maxShrinkEvaluations: 250,
    shrinkTimeout: const Duration(seconds: 2),
  );
  ```
- **Reproduce CI failures deterministically with `seed`**: When `PropertyFailure` reports `Replay: pass seed: 123456 to forAll / forAllWidgets`, pass `seed: 123456` to `forAll` while debugging (do not pass both `rand` and `seed`, which throws `ArgumentError`). Remove the hardcoded `seed` or keep a separate regression `test` once fixed.

## Custom `TestStrategy<T>` Authoring

Only subclass `TestStrategy<T>` directly when combinators (`combineN` + `.map`) cannot express your generator or per-candidate lifecycle (`setUp` / `tearDown`):

- **`shrink(T value)` termination contract**: Must *only* yield values strictly simpler than `value` within the valid domain, ordered from most aggressive shrink (closest to minimal target) to smallest step, and **must never yield `value` itself** (which would loop until shrink budget exhaustion).
- **Per-candidate resource lifecycle**: Override `setUp(T value)` and `tearDown(T value)` if each generated candidate needs fresh mutable state or disposal; `forAll` calls both for every initial *and* shrunk candidate evaluation.
- **Readable diagnostics**: Override `describeValue(T value)` if `T.toString()` does not produce unambiguous failure output.
