---
name: dart-prop-test-experiment-stateful-testing
description: >-
  Write model-based stateful and state-machine property tests in Dart using
  `forAllCommands`, `PropertyCommand`, `CommandRule`, and
  `commandSequenceStrategy` from package:dart_prop_test_experiment. Use when
  testing caches, stores, queues, offline sync engines, controllers, or state
  machines against an abstract reference model across shrunk command sequences.
---

# Stateful & Command-Based Testing (`forAllCommands`)

Use `forAllCommands`, `PropertyCommand<Sut, Model>`, `CommandRule<Sut, Model>`, and `commandSequenceStrategy` from `package:dart_prop_test_experiment/dart_prop_test_experiment.dart` to verify stateful systems against a pure reference `Model`. When an operation or invariant fails, the sequence shrinker deletes redundant steps and shrinks command arguments while preserving all command preconditions.

## Core Workflow

1. **Choose an immutable `Model`**: Represent expected state as an immutable value (e.g. `int`, unmodifiable `Map`/`List`, or value-equal record/class).
2. **Define `PropertyCommand<Sut, Model>` subclasses**:
   - `description`: human-readable trace entry (e.g. `'Put("$key", "$value")'`).
   - `precondition(Model model)`: returns `true` only when the command is valid in `model` (defaults to `true`).
   - `updateModel(Model model)`: returns a **new** `Model` without mutating `model`.
   - `execute(Sut sut, Model updatedModel)`: applies the operation to `sut` (`FutureOr<void>`).
   - Override `operator ==` and `hashCode` on parameterized commands (or use `const` zero-arg commands).
3. **Run `await forAllCommands<Sut, Model>(...)`** with `createSut`, `createModel`, `commands` / `rules`, `checkInvariant`, and optional `tearDownSut`.

```dart
import 'package:dart_prop_test_experiment/dart_prop_test_experiment.dart';
import 'package:flutter_test/flutter_test.dart';

class PutCommand extends PropertyCommand<KeyValueCache, Map<String, int>> {
  const PutCommand(this.key, this.value);

  final String key;
  final int value;

  @override
  String get description => 'Put("$key", $value)';

  @override
  Map<String, int> updateModel(Map<String, int> model) =>
      Map<String, int>.unmodifiable({...model, key: value});

  @override
  void execute(KeyValueCache sut, Map<String, int> updatedModel) {
    sut.put(key, value);
  }

  @override
  bool operator ==(Object other) =>
      other is PutCommand && other.key == key && other.value == value;

  @override
  int get hashCode => Object.hash(PutCommand, key, value);
}

class RemoveCommand extends PropertyCommand<KeyValueCache, Map<String, int>> {
  const RemoveCommand(this.key);

  final String key;

  @override
  String get description => 'Remove("$key")';

  @override
  bool precondition(Map<String, int> model) => model.containsKey(key);

  @override
  Map<String, int> updateModel(Map<String, int> model) =>
      Map<String, int>.unmodifiable({...model}..remove(key));

  @override
  void execute(KeyValueCache sut, Map<String, int> updatedModel) {
    sut.remove(key);
  }

  @override
  bool operator ==(Object other) => other is RemoveCommand && other.key == key;

  @override
  int get hashCode => Object.hash(RemoveCommand, key);
}

void main() {
  test('cache stays consistent with reference map across operations', () async {
    final keyStrategy = elementOf(['a', 'b', 'c']);

    await forAllCommands<KeyValueCache, Map<String, int>>(
      createSut: KeyValueCache.new,
      createModel: () => const <String, int>{},
      commands: [
        combine2(keyStrategy, intStrategy(min: 0, max: 100))
            .map((pair) => PutCommand(pair.$1, pair.$2)),
      ],
      rules: [
        // State-dependent rule: only generate RemoveCommand for existing keys.
        (model) => model.isEmpty
            ? null
            : elementOf(model.keys.toList(growable: false))
                .map(RemoveCommand.new),
      ],
      checkInvariant: (sut, model) {
        expect(sut.toMap(), equals(model));
      },
      tearDownSut: (sut) => sut.dispose(),
    );
  });
}
```

## Critical Rules & Pitfalls

- **Never mutate `model` in place inside `updateModel`**: `commandSequenceStrategy` simulates `updateModel` across many candidate shrink branches starting from `createModel()`. Mutating a shared list/map corrupts precondition checks across branches. Always return a fresh immutable copy.
- **Always implement `operator ==` and `hashCode` on `PropertyCommand` classes**: The sequence shrinker deduplicates candidate sequences by command list equality. Without value equality on parameterized commands, identical shrunk sequences cannot be deduplicated and waste `maxShrinkEvaluations`.
- **Duplicate state guards in `precondition(model)` even when using `rules`**: A `CommandRule` only sees `model` at initial generation time. During shrinking, earlier commands may be deleted (e.g. deleting `Put("a", 1)` before `Remove("a")`). `RemoveCommand.precondition(model)` ensures invalid subsequences are pruned purely via model simulation before touching `Sut`.
- **Use a small key pool (e.g. `elementOf(['a', 'b', 'c'])`) for key-collision bugs**: Random 100-char strings rarely collide across a 20-step sequence. Drawing keys/IDs from a small `elementOf` pool maximizes overwrites, deletes, and race/reorder interactions.
- **Provide fresh instances in `createSut` and clean up in `tearDownSut`**: `forAllCommands` calls `createSut()` and `tearDownSut(sut)` (in a `finally` block) on every initial iteration and every shrink evaluation. Never share mutable SUT state across runs.
- **Diagnosing `PropertyFailure` & `CommandStepFailure`**: On failure, `PropertyFailure.shrunkDescription` prints the minimal sequence (`[Cmd1 -> Cmd2]`), and `PropertyFailure.cause` is a `CommandStepFailure` reporting `stepIndex`, `totalSteps`, `commandDescription`, `phase` (`'execute'` if `cmd.execute` threw, or `'invariant'` if `checkInvariant` failed), and the underlying `cause`.
