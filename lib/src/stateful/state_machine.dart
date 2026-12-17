import 'dart:async';
import 'dart:math' show Random, min;

import '../generators/shrinkable.dart';
import '../generators/strategy.dart';
import '../runners/for_all.dart';

/// A stateful command executed against a system under test [Sut] alongside an
/// abstract reference [Model].
///
/// Subclasses define:
/// - [description] for failure diagnostics and sequence formatting,
/// - [precondition] to restrict when the command is valid for a [Model] state,
/// - [updateModel] to compute the expected next [Model] state, and
/// - [execute] to perform the corresponding operation on [Sut].
abstract class const PropertyCommand<Sut, Model>() {
  /// Human-readable description of this command and its arguments.
  String get description;

  /// Returns `true` if this command is valid to execute in [model].
  bool precondition(Model model) => true;

  /// Computes the expected [Model] state after executing this command.
  Model updateModel(Model model);

  /// Executes this command on [sut], given the [updatedModel] returned by
  /// [updateModel].
  FutureOr<void> execute(Sut sut, Model updatedModel);

  @override
  String toString() => description;
}

/// A state-dependent factory returning a command strategy for [model], or
/// `null` if no command from this rule applies in the current [model] state.
typedef CommandRule<Sut, Model> =
    TestStrategy<PropertyCommand<Sut, Model>>? Function(Model model);

/// Exception wrapping a failure raised during a specific step of a command
/// sequence in [forAllCommands].
class CommandStepFailure implements Exception {
  /// Creates a [CommandStepFailure] for [stepIndex] (0-based) of [totalSteps].
  const CommandStepFailure({
    required this.stepIndex,
    required this.totalSteps,
    required this.commandDescription,
    required this.phase,
    required this.cause,
    required this.causeStackTrace,
  });

  /// Zero-based index of the failing command in the sequence.
  final int stepIndex;

  /// Total number of commands in the executed sequence.
  final int totalSteps;

  /// Description of the command running when the failure occurred.
  final String commandDescription;

  /// Execution phase that failed: `'execute'` or `'invariant'`.
  final String phase;

  /// Underlying error or exception thrown during [phase].
  final Object cause;

  /// Stack trace captured when [cause] was thrown.
  final StackTrace causeStackTrace;

  @override
  String toString() =>
      'CommandStepFailure at step ${stepIndex + 1}/$totalSteps '
      '($commandDescription) during $phase: $cause';
}

class _CommandListKey<Sut, Model> {
  const _CommandListKey(this.commands);

  final List<PropertyCommand<Sut, Model>> commands;

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) {
      return true;
    }
    if (other is! _CommandListKey<Sut, Model> ||
        other.commands.length != commands.length) {
      return false;
    }
    for (var i = 0; i < commands.length; i++) {
      if (other.commands[i] != commands[i]) {
        return false;
      }
    }
    return true;
  }

  @override
  int get hashCode => Object.hashAll(commands);
}

class const _CommandSequenceStrategy<Sut, Model>({
  required final Model Function() createModel,
  required final List<TestStrategy<PropertyCommand<Sut, Model>>> commands,
  required final List<CommandRule<Sut, Model>> rules,
  required final int minCommands,
  required final int maxCommands,
  required final int maxCommandAttempts,
}) extends TestStrategy<List<PropertyCommand<Sut, Model>>> {
  this
    : assert(minCommands >= 0, 'minCommands must be non-negative'),
      assert(maxCommands >= minCommands, 'maxCommands must be >= minCommands'),
      assert(maxCommandAttempts > 0, 'maxCommandAttempts must be positive');

  int _pickTargetLength(Random rand) {
    if (minCommands == maxCommands) {
      return minCommands;
    }

    final roll = rand.nextInt(100);
    if (roll < 5) {
      return minCommands;
    }
    if (roll < 10) {
      return maxCommands;
    }
    if (roll < 25) {
      final smallSpan = min(8, maxCommands - minCommands);
      return minCommands + rand.nextInt(smallSpan + 1);
    }
    return minCommands + rand.nextInt(maxCommands - minCommands + 1);
  }

  bool _isValidSequence(
    List<Shrinkable<PropertyCommand<Sut, Model>>> candidate,
  ) {
    if (candidate.length < minCommands || candidate.length > maxCommands) {
      return false;
    }
    var simModel = createModel();
    for (final node in candidate) {
      if (!node.value.precondition(simModel)) {
        return false;
      }
      simModel = node.value.updateModel(simModel);
    }
    return true;
  }

  Shrinkable<List<PropertyCommand<Sut, Model>>> _buildSequenceTree(
    List<Shrinkable<PropertyCommand<Sut, Model>>> nodes,
  ) {
    final currentCommands = nodes.map((n) => n.value).toList(growable: false);
    return Shrinkable<List<PropertyCommand<Sut, Model>>>(
      currentCommands,
      () sync* {
        final seenSequences = <_CommandListKey<Sut, Model>>{
          _CommandListKey<Sut, Model>(currentCommands),
        };

        bool registerIfNew(
          List<Shrinkable<PropertyCommand<Sut, Model>>> candidate,
        ) {
          final key = _CommandListKey<Sut, Model>(
            candidate.map((n) => n.value).toList(growable: false),
          );
          return seenSequences.add(key);
        }

        if (nodes.length > minCommands) {
          final minPrefix = nodes.sublist(0, minCommands);
          if (_isValidSequence(minPrefix) && registerIfNew(minPrefix)) {
            yield _buildSequenceTree(minPrefix);
          }

          var chunk = (nodes.length - minCommands) ~/ 2;
          if (chunk == 0) {
            chunk = 1;
          }
          while (chunk > 0) {
            for (var i = 0; i + chunk <= nodes.length; i++) {
              final sliced = <Shrinkable<PropertyCommand<Sut, Model>>>[
                ...nodes.sublist(0, i),
                ...nodes.sublist(i + chunk),
              ];
              if (sliced.length >= minCommands &&
                  _isValidSequence(sliced) &&
                  registerIfNew(sliced)) {
                yield _buildSequenceTree(sliced);
              }
            }
            chunk ~/= 2;
          }
        }

        for (var i = 0; i < nodes.length; i++) {
          for (final shrunkCmdNode in nodes[i].shrinks) {
            final replaced = <Shrinkable<PropertyCommand<Sut, Model>>>[
              ...nodes.sublist(0, i),
              shrunkCmdNode,
              ...nodes.sublist(i + 1),
            ];
            if (_isValidSequence(replaced) && registerIfNew(replaced)) {
              yield _buildSequenceTree(replaced);
            }
          }
        }
      },
    );
  }

  @override
  Iterable<Shrinkable<List<PropertyCommand<Sut, Model>>>> get edgeCases sync* {
    if (minCommands == 0) {
      yield _buildSequenceTree(const []);
    }
  }

  @override
  List<PropertyCommand<Sut, Model>> generate(Random rand) =>
      generateShrinkable(rand).value;

  @override
  Shrinkable<List<PropertyCommand<Sut, Model>>> generateShrinkable(
    Random rand,
  ) {
    final targetLength = _pickTargetLength(rand);
    var model = createModel();
    final nodes = <Shrinkable<PropertyCommand<Sut, Model>>>[];

    while (nodes.length < targetLength) {
      final activeStrategies = <TestStrategy<PropertyCommand<Sut, Model>>>[
        ...commands,
        for (final rule in rules) ?rule(model),
      ];

      if (activeStrategies.isEmpty) {
        if (nodes.length >= minCommands) {
          break;
        }
        throw StateError(
          'Failed to generate a valid command at step ${nodes.length + 1} '
          '(minCommands: $minCommands) after $maxCommandAttempts attempts.',
        );
      }

      Shrinkable<PropertyCommand<Sut, Model>>? chosenNode;
      for (var attempt = 0; attempt < maxCommandAttempts; attempt++) {
        final strategy =
            activeStrategies[rand.nextInt(activeStrategies.length)];
        final candidate = strategy.generateShrinkable(rand);
        if (candidate.value.precondition(model)) {
          chosenNode = candidate;
          break;
        }
      }

      if (chosenNode == null) {
        if (nodes.length >= minCommands) {
          break;
        }
        throw StateError(
          'Failed to generate a valid command at step ${nodes.length + 1} '
          '(minCommands: $minCommands) after $maxCommandAttempts attempts.',
        );
      }

      model = chosenNode.value.updateModel(model);
      nodes.add(chosenNode);
    }

    return _buildSequenceTree(nodes);
  }

  @override
  Iterable<List<PropertyCommand<Sut, Model>>> shrink(
    List<PropertyCommand<Sut, Model>> value,
  ) {
    final nodes = value
        .map(
          (cmd) => Shrinkable<PropertyCommand<Sut, Model>>.fromValue(
            cmd,
            (_) => const [],
          ),
        )
        .toList(growable: false);
    if (!_isValidSequence(nodes)) {
      return const [];
    }
    return _buildSequenceTree(nodes).shrinks.map((node) => node.value);
  }

  @override
  String describeValue(List<PropertyCommand<Sut, Model>> value) =>
      '[${value.map((c) => c.description).join(' -> ')}]';
}

/// Returns a [TestStrategy] generating valid sequences of [PropertyCommand]s
/// simulated against an initial model returned by [createModel].
///
/// At each step, commands are drawn from [commands] and any non-`null`
/// strategies returned by [rules] for the current simulated model. Only
/// commands satisfying [PropertyCommand.precondition] are accepted.
///
/// Shrinking reduces sequence length first (binary-halving chunk deletion) and
/// shrinks individual command arguments second, pruning any candidate sequence
/// that violates preconditions during model simulation before touching a [Sut].
TestStrategy<List<PropertyCommand<Sut, Model>>>
commandSequenceStrategy<Sut, Model>({
  required Model Function() createModel,
  List<TestStrategy<PropertyCommand<Sut, Model>>> commands = const [],
  List<CommandRule<Sut, Model>> rules = const [],
  int minCommands = 1,
  int maxCommands = 20,
  int maxCommandAttempts = 100,
}) {
  if (minCommands < 0) {
    throw ArgumentError.value(
      minCommands,
      'minCommands',
      'must be non-negative',
    );
  }
  if (maxCommands < minCommands) {
    throw ArgumentError(
      'maxCommands must be greater than or equal to minCommands',
    );
  }
  if (maxCommandAttempts <= 0) {
    throw ArgumentError.value(
      maxCommandAttempts,
      'maxCommandAttempts',
      'must be positive',
    );
  }
  if (commands.isEmpty && rules.isEmpty) {
    throw ArgumentError('At least one of commands or rules must be non-empty.');
  }

  return _CommandSequenceStrategy<Sut, Model>(
    createModel: createModel,
    commands: List<TestStrategy<PropertyCommand<Sut, Model>>>.unmodifiable(
      commands,
    ),
    rules: List<CommandRule<Sut, Model>>.unmodifiable(rules),
    minCommands: minCommands,
    maxCommands: maxCommands,
    maxCommandAttempts: maxCommandAttempts,
  );
}

/// Runs a stateful, command-based property test comparing a [Sut] created by
/// [createSut] against a reference [Model] created by [createModel].
///
/// Generates and shrinks valid command sequences using
/// [commandSequenceStrategy] and executes them via [forAll]. For each
/// candidate sequence, [createSut] and [createModel] are invoked freshly, an
/// optional initial [checkInvariant] is verified, each command updates the
/// model and executes on the SUT followed by [checkInvariant], and [tearDownSut]
/// is always run in a `finally` block.
///
/// Step failures are wrapped in [CommandStepFailure] inside the resulting
/// [PropertyFailure.cause] with step index, command description, and failing
/// phase (`'execute'` or `'invariant'`).
Future<void> forAllCommands<Sut, Model>({
  required FutureOr<Sut> Function() createSut,
  required Model Function() createModel,
  List<TestStrategy<PropertyCommand<Sut, Model>>> commands = const [],
  List<CommandRule<Sut, Model>> rules = const [],
  FutureOr<void> Function(Sut sut, Model model)? checkInvariant,
  FutureOr<void> Function(Sut sut)? tearDownSut,
  int minCommands = 1,
  int maxCommands = 20,
  int maxCommandAttempts = 100,
  int iterations = 100,
  int maxShrinks = 100,
  int maxShrinkEvaluations = 1000,
  Duration? shrinkTimeout,
  bool includeEdgeCases = true,
  Random? rand,
  int? seed,
}) {
  final seqStrategy = commandSequenceStrategy<Sut, Model>(
    createModel: createModel,
    commands: commands,
    rules: rules,
    minCommands: minCommands,
    maxCommands: maxCommands,
    maxCommandAttempts: maxCommandAttempts,
  );

  return forAll<List<PropertyCommand<Sut, Model>>>(
    seqStrategy,
    (sequence) async {
      final sut = await createSut();
      var model = createModel();
      try {
        if (checkInvariant != null) {
          await checkInvariant(sut, model);
        }
        for (var i = 0; i < sequence.length; i++) {
          final cmd = sequence[i];
          model = cmd.updateModel(model);
          try {
            await cmd.execute(sut, model);
          } catch (error, stackTrace) {
            Error.throwWithStackTrace(
              CommandStepFailure(
                stepIndex: i,
                totalSteps: sequence.length,
                commandDescription: cmd.description,
                phase: 'execute',
                cause: error,
                causeStackTrace: stackTrace,
              ),
              stackTrace,
            );
          }
          if (checkInvariant != null) {
            try {
              await checkInvariant(sut, model);
            } catch (error, stackTrace) {
              Error.throwWithStackTrace(
                CommandStepFailure(
                  stepIndex: i,
                  totalSteps: sequence.length,
                  commandDescription: cmd.description,
                  phase: 'invariant',
                  cause: error,
                  causeStackTrace: stackTrace,
                ),
                stackTrace,
              );
            }
          }
        }
      } finally {
        if (tearDownSut != null) {
          await tearDownSut(sut);
        }
      }
    },
    iterations: iterations,
    maxShrinks: maxShrinks,
    maxShrinkEvaluations: maxShrinkEvaluations,
    shrinkTimeout: shrinkTimeout,
    includeEdgeCases: includeEdgeCases,
    rand: rand,
    seed: seed,
  );
}
