import 'dart:math' show Random;

import 'package:dart_prop_test_experiment/dart_prop_test_experiment.dart';
import 'package:flutter_test/flutter_test.dart';

class _OfflineSyncStore {
  _OfflineSyncStore({this.buggySync = false});

  final bool buggySync;
  bool online = true;
  bool tornDown = false;
  final Map<String, String> _remote = {};
  final Map<String, String> _local = {};
  final List<({String type, String key, String? value})> _queue = [];
  final Map<String, String> _buggyPendingPuts = {};
  final Set<String> _buggyPendingDeletes = {};

  Map<String, String> snapshot() => Map<String, String>.unmodifiable(_local);

  void goOffline() {
    online = false;
  }

  void goOnline() {
    online = true;
    sync();
  }

  void put(String key, String value) {
    _local[key] = value;
    if (online) {
      _remote[key] = value;
    } else if (buggySync) {
      // Bug: records pending put without removing any pending delete for `key`.
      _buggyPendingPuts[key] = value;
    } else {
      _queue.add((type: 'put', key: key, value: value));
    }
  }

  void delete(String key) {
    _local.remove(key);
    if (online) {
      _remote.remove(key);
    } else if (buggySync) {
      _buggyPendingPuts.remove(key);
      _buggyPendingDeletes.add(key);
    } else {
      _queue.add((type: 'delete', key: key, value: null));
    }
  }

  void sync() {
    if (buggySync) {
      // Bug: replays all queued puts before all queued deletes, so a delete
      // followed by a put while offline loses the newly written value.
      for (final entry in _buggyPendingPuts.entries) {
        _remote[entry.key] = entry.value;
      }
      for (final key in _buggyPendingDeletes) {
        _remote.remove(key);
      }
      _buggyPendingPuts.clear();
      _buggyPendingDeletes.clear();
    } else {
      for (final op in _queue) {
        if (op.type == 'put') {
          _remote[op.key] = op.value!;
        } else {
          _remote.remove(op.key);
        }
      }
      _queue.clear();
    }
    _local
      ..clear()
      ..addAll(_remote);
  }
}

typedef _SyncModel = Map<String, String>;

class const _GoOfflineCommand()
    extends PropertyCommand<_OfflineSyncStore, _SyncModel> {
  @override
  String get description => 'GoOffline()';

  @override
  _SyncModel updateModel(_SyncModel model) => model;

  @override
  void execute(_OfflineSyncStore sut, _SyncModel updatedModel) {
    sut.goOffline();
  }
}

class const _GoOnlineCommand()
    extends PropertyCommand<_OfflineSyncStore, _SyncModel> {
  @override
  String get description => 'GoOnline()';

  @override
  _SyncModel updateModel(_SyncModel model) => model;

  @override
  void execute(_OfflineSyncStore sut, _SyncModel updatedModel) {
    sut.goOnline();
  }
}

class const _SyncCommand()
    extends PropertyCommand<_OfflineSyncStore, _SyncModel> {
  @override
  String get description => 'Sync()';

  @override
  _SyncModel updateModel(_SyncModel model) => model;

  @override
  void execute(_OfflineSyncStore sut, _SyncModel updatedModel) {
    sut.sync();
  }
}

class const _PutCommand(final String key, final String value)
    extends PropertyCommand<_OfflineSyncStore, _SyncModel> {
  @override
  String get description => 'Put("$key", "$value")';

  @override
  _SyncModel updateModel(_SyncModel model) =>
      Map<String, String>.unmodifiable({...model, key: value});

  @override
  void execute(_OfflineSyncStore sut, _SyncModel updatedModel) {
    sut.put(key, value);
  }

  @override
  bool operator ==(Object other) =>
      other is _PutCommand && other.key == key && other.value == value;

  @override
  int get hashCode => Object.hash(key, value);
}

class const _DeleteCommand(final String key)
    extends PropertyCommand<_OfflineSyncStore, _SyncModel> {
  @override
  String get description => 'Delete("$key")';

  @override
  bool precondition(_SyncModel model) => model.containsKey(key);

  @override
  _SyncModel updateModel(_SyncModel model) {
    final next = Map<String, String>.of(model)..remove(key);
    return Map<String, String>.unmodifiable(next);
  }

  @override
  void execute(_OfflineSyncStore sut, _SyncModel updatedModel) {
    sut.delete(key);
  }

  @override
  bool operator ==(Object other) => other is _DeleteCommand && other.key == key;

  @override
  int get hashCode => key.hashCode;
}

class const _NeverValidCommand() extends PropertyCommand<List<int>, int> {
  @override
  String get description => 'NeverValid()';

  @override
  bool precondition(int model) => false;

  @override
  int updateModel(int model) => model;

  @override
  void execute(List<int> sut, int updatedModel) {}
}

class const _IncrementOnceCommand() extends PropertyCommand<List<int>, int> {
  @override
  String get description => 'IncrementOnce()';

  @override
  bool precondition(int model) => model < 2;

  @override
  int updateModel(int model) => model + 1;

  @override
  void execute(List<int> sut, int updatedModel) {
    sut.add(updatedModel);
  }
}

class const _AlwaysFailExecuteCommand(final int value)
    extends PropertyCommand<List<int>, int> {
  @override
  String get description => 'FailExecute($value)';

  @override
  int updateModel(int model) => model + value;

  @override
  void execute(List<int> sut, int updatedModel) {
    if (value >= 10) {
      throw StateError('bad value $value');
    }
    sut.add(value);
  }
}

class const _SingleCommandStrategy<Sut, Model>(
  final PropertyCommand<Sut, Model> command,
) extends TestStrategy<PropertyCommand<Sut, Model>> {
  @override
  PropertyCommand<Sut, Model> generate(Random rand) => command;
}

List<TestStrategy<PropertyCommand<_OfflineSyncStore, _SyncModel>>>
_buildOfflineStoreCommands() => [
  const _SingleCommandStrategy(_GoOfflineCommand()),
  const _SingleCommandStrategy(_GoOnlineCommand()),
  const _SingleCommandStrategy(_SyncCommand()),
  combine2(
    elementOf(['a', 'b']),
    stringStrategy(
      minLength: 0,
      maxLength: 5,
      includeWhitespace: false,
      includePunctuation: false,
    ),
  ).map((pair) => _PutCommand(pair.$1, pair.$2)),
];

List<CommandRule<_OfflineSyncStore, _SyncModel>> _buildOfflineStoreRules() => [
  (model) {
    if (model.isEmpty) {
      return null;
    }
    final sortedKeys = model.keys.toList()..sort();
    return elementOf(sortedKeys).map((key) => _DeleteCommand(key));
  },
];

void main() {
  group('commandSequenceStrategy and forAllCommands', () {
    test(
      'validates arguments in commandSequenceStrategy and forAllCommands',
      () async {
        expect(
          () => commandSequenceStrategy<List<int>, int>(createModel: () => 0),
          throwsArgumentError,
        );
        expect(
          () => commandSequenceStrategy<List<int>, int>(
            createModel: () => 0,
            commands: [const _SingleCommandStrategy(_IncrementOnceCommand())],
            minCommands: -1,
          ),
          throwsArgumentError,
        );
        expect(
          () => commandSequenceStrategy<List<int>, int>(
            createModel: () => 0,
            commands: [const _SingleCommandStrategy(_IncrementOnceCommand())],
            minCommands: 5,
            maxCommands: 3,
          ),
          throwsArgumentError,
        );
        expect(
          () => commandSequenceStrategy<List<int>, int>(
            createModel: () => 0,
            commands: [const _SingleCommandStrategy(_IncrementOnceCommand())],
            maxCommandAttempts: 0,
          ),
          throwsArgumentError,
        );

        await expectLater(
          () => forAllCommands<List<int>, int>(
            createSut: () => <int>[],
            createModel: () => 0,
          ),
          throwsArgumentError,
        );
      },
    );

    test('throws StateError when minCommands cannot be satisfied', () {
      final strat = commandSequenceStrategy<List<int>, int>(
        createModel: () => 0,
        commands: [const _SingleCommandStrategy(_NeverValidCommand())],
        minCommands: 1,
        maxCommands: 5,
        maxCommandAttempts: 10,
      );

      expect(() => strat.generateShrinkable(Random(1)), throwsStateError);

      final emptyRulesStrat = commandSequenceStrategy<List<int>, int>(
        createModel: () => 0,
        rules: [(_) => null],
        minCommands: 1,
        maxCommands: 5,
      );

      expect(
        () => emptyRulesStrat.generateShrinkable(Random(1)),
        throwsStateError,
      );
    });

    test(
      'stops early when minCommands is met and no more preconditions hold',
      () async {
        final observedLengths = <int>[];
        await forAllCommands<List<int>, int>(
          createSut: () => <int>[],
          createModel: () => 0,
          commands: [const _SingleCommandStrategy(_IncrementOnceCommand())],
          minCommands: 1,
          maxCommands: 10,
          maxCommandAttempts: 10,
          iterations: 15,
          seed: 7,
          checkInvariant: (sut, model) {
            observedLengths.add(sut.length);
            expect(sut.length, equals(model));
            expect(sut.length, lessThanOrEqualTo(2));
          },
        );

        expect(observedLengths, isNotEmpty);
      },
    );

    test('formats describeValue and supports minCommands: 0 edge case', () {
      final strat = commandSequenceStrategy<List<int>, int>(
        createModel: () => 0,
        commands: [const _SingleCommandStrategy(_IncrementOnceCommand())],
        minCommands: 0,
        maxCommands: 3,
      );

      final edges = strat.edgeCases.map((e) => e.value).toList();
      expect(edges, hasLength(1));
      expect(edges.first, isEmpty);
      expect(
        strat.describeValue([
          const _IncrementOnceCommand(),
          const _IncrementOnceCommand(),
        ]),
        equals('[IncrementOnce() -> IncrementOnce()]'),
      );
    });

    test('passes all iterations for a correct OfflineSyncStore', () async {
      var tearDownCount = 0;

      await forAllCommands<_OfflineSyncStore, _SyncModel>(
        createSut: () => _OfflineSyncStore(buggySync: false),
        createModel: () => const <String, String>{},
        commands: _buildOfflineStoreCommands(),
        rules: _buildOfflineStoreRules(),
        minCommands: 1,
        maxCommands: 15,
        iterations: 50,
        seed: 123,
        checkInvariant: (sut, model) {
          expect(sut.snapshot(), equals(model));
        },
        tearDownSut: (sut) {
          sut.tornDown = true;
          tearDownCount++;
        },
      );

      expect(tearDownCount, equals(50));
    });

    test(
      'catches buggy OfflineSyncStore divergence, shrinks to minimal sequence, '
      'reports CommandStepFailure, and tears down every candidate',
      () async {
        final createdStores = <_OfflineSyncStore>[];
        final tornDownStores = <_OfflineSyncStore>[];

        late PropertyFailure<
          List<PropertyCommand<_OfflineSyncStore, _SyncModel>>
        >
        caught;

        try {
          await forAllCommands<_OfflineSyncStore, _SyncModel>(
            createSut: () {
              final store = _OfflineSyncStore(buggySync: true);
              createdStores.add(store);
              return store;
            },
            createModel: () => const <String, String>{},
            commands: _buildOfflineStoreCommands(),
            rules: _buildOfflineStoreRules(),
            minCommands: 10,
            maxCommands: 20,
            iterations: 100,
            seed: 42,
            checkInvariant: (sut, model) {
              expect(sut.snapshot(), equals(model));
            },
            tearDownSut: (sut) {
              sut.tornDown = true;
              tornDownStores.add(sut);
            },
          );
          fail('Expected PropertyFailure to be thrown');
        } on PropertyFailure<
          List<PropertyCommand<_OfflineSyncStore, _SyncModel>>
        > catch (e) {
          caught = e;
        }

        expect(caught.originalValue.length, greaterThanOrEqualTo(10));
        expect(caught.shrunkValue.length, equals(10));
        final shrunkDescriptions = caught.shrunkValue
            .map((c) => c.description)
            .toList();
        expect(shrunkDescriptions, contains('GoOffline()'));
        expect(shrunkDescriptions, anyElement(startsWith('Delete(')));
        expect(shrunkDescriptions, anyElement(matches(r'^Put\("[ab]", ""\)$')));
        expect(caught.seed, equals(42));
        expect(caught.cause, isA<CommandStepFailure>());

        final stepFailure = caught.cause as CommandStepFailure;
        expect(stepFailure.phase, equals('invariant'));
        expect(
          stepFailure.stepIndex,
          inInclusiveRange(0, caught.shrunkValue.length - 1),
        );
        expect(
          stepFailure.commandDescription,
          equals(shrunkDescriptions[stepFailure.stepIndex]),
        );
        expect(
          stepFailure.commandDescription,
          anyOf(equals('Sync()'), equals('GoOnline()')),
        );
        expect(stepFailure.totalSteps, equals(caught.shrunkValue.length));
        expect(
          stepFailure.toString(),
          contains(
            'CommandStepFailure at step '
            '${stepFailure.stepIndex + 1}/${stepFailure.totalSteps} '
            '(${stepFailure.commandDescription}) during invariant:',
          ),
        );

        expect(tornDownStores, equals(createdStores));
        expect(createdStores.every((s) => s.tornDown), isTrue);
      },
    );

    test('shrinks below 10 commands down to exact minimal 5-command sequence '
        'when minCommands is 1', () async {
      late PropertyFailure<List<PropertyCommand<_OfflineSyncStore, _SyncModel>>>
      caught;

      try {
        await forAllCommands<_OfflineSyncStore, _SyncModel>(
          createSut: () => _OfflineSyncStore(buggySync: true),
          createModel: () => const <String, String>{},
          commands: _buildOfflineStoreCommands(),
          rules: _buildOfflineStoreRules(),
          minCommands: 1,
          maxCommands: 20,
          iterations: 200,
          seed: 42,
          checkInvariant: (sut, model) {
            expect(sut.snapshot(), equals(model));
          },
        );
        fail('Expected PropertyFailure to be thrown');
      } on PropertyFailure<
        List<PropertyCommand<_OfflineSyncStore, _SyncModel>>
      > catch (e) {
        caught = e;
      }

      final shrunkDescriptions = caught.shrunkValue
          .map((c) => c.description)
          .toList();
      expect(shrunkDescriptions, hasLength(5));
      expect(shrunkDescriptions[0], equals('GoOffline()'));
      expect(shrunkDescriptions[1], matches(r'^Put\("[ab]", ""\)$'));
      expect(shrunkDescriptions[2], matches(r'^Delete\("[ab]"\)$'));
      expect(shrunkDescriptions[3], matches(r'^Put\("[ab]", ""\)$'));
      expect(
        shrunkDescriptions[4],
        anyOf(equals('Sync()'), equals('GoOnline()')),
      );
      expect(caught.originalValue.length, greaterThan(5));
      expect(caught.shrinkSteps, greaterThan(0));
      final stepFailure = caught.cause as CommandStepFailure;
      expect(stepFailure.stepIndex, equals(4));
      expect(stepFailure.totalSteps, equals(5));
      expect(stepFailure.phase, equals('invariant'));
    });

    test(
      'wraps execute phase errors in CommandStepFailure and shrinks args',
      () async {
        var tearDownCalls = 0;
        late PropertyFailure<List<PropertyCommand<List<int>, int>>> caught;

        try {
          await forAllCommands<List<int>, int>(
            createSut: () => <int>[],
            createModel: () => 0,
            commands: [
              intStrategy(
                min: 0,
                max: 50,
              ).map((v) => _AlwaysFailExecuteCommand(v)),
            ],
            minCommands: 1,
            maxCommands: 8,
            iterations: 50,
            seed: 9,
            tearDownSut: (_) {
              tearDownCalls++;
            },
          );
          fail('Expected PropertyFailure to be thrown');
        } on PropertyFailure<List<PropertyCommand<List<int>, int>>> catch (e) {
          caught = e;
        }

        expect(caught.shrunkDescription, equals('[FailExecute(10)]'));
        final stepFailure = caught.cause as CommandStepFailure;
        expect(stepFailure.phase, equals('execute'));
        expect(stepFailure.stepIndex, equals(0));
        expect(stepFailure.totalSteps, equals(1));
        expect(stepFailure.commandDescription, equals('FailExecute(10)'));
        expect(stepFailure.cause, isA<StateError>());
        expect(tearDownCalls, greaterThan(1));
      },
    );

    test(
      'replays exact failure deterministically using generated seed',
      () async {
        late PropertyFailure<
          List<PropertyCommand<_OfflineSyncStore, _SyncModel>>
        >
        first;

        try {
          await forAllCommands<_OfflineSyncStore, _SyncModel>(
            createSut: () => _OfflineSyncStore(buggySync: true),
            createModel: () => const <String, String>{},
            commands: _buildOfflineStoreCommands(),
            rules: _buildOfflineStoreRules(),
            minCommands: 1,
            maxCommands: 20,
            iterations: 200,
            checkInvariant: (sut, model) {
              expect(sut.snapshot(), equals(model));
            },
          );
          fail('Expected PropertyFailure to be thrown');
        } on PropertyFailure<
          List<PropertyCommand<_OfflineSyncStore, _SyncModel>>
        > catch (e) {
          first = e;
        }

        expect(first.seed, isNotNull);

        late PropertyFailure<
          List<PropertyCommand<_OfflineSyncStore, _SyncModel>>
        >
        replayed;

        try {
          await forAllCommands<_OfflineSyncStore, _SyncModel>(
            createSut: () => _OfflineSyncStore(buggySync: true),
            createModel: () => const <String, String>{},
            commands: _buildOfflineStoreCommands(),
            rules: _buildOfflineStoreRules(),
            minCommands: 1,
            maxCommands: 20,
            iterations: 200,
            seed: first.seed,
            checkInvariant: (sut, model) {
              expect(sut.snapshot(), equals(model));
            },
          );
          fail('Expected PropertyFailure to be thrown');
        } on PropertyFailure<
          List<PropertyCommand<_OfflineSyncStore, _SyncModel>>
        > catch (e) {
          replayed = e;
        }

        expect(replayed.iteration, equals(first.iteration));
        expect(replayed.originalDescription, equals(first.originalDescription));
        expect(replayed.shrunkDescription, equals(first.shrunkDescription));
        expect(replayed.shrinkSteps, equals(first.shrinkSteps));
        expect(replayed.cause.toString(), equals(first.cause.toString()));
      },
    );
  });
}
