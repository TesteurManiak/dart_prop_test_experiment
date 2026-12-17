import 'dart:math' show Random;

import 'package:dart_prop_test_experiment/dart_prop_test_experiment.dart';
import 'package:flutter_test/flutter_test.dart';

class _Order {
  const _Order({
    required this.id,
    required this.qty,
    required this.note,
    required this.priority,
  });

  final int id;
  final int qty;
  final String note;
  final int priority;

  @override
  bool operator ==(Object other) =>
      other is _Order &&
      other.id == id &&
      other.qty == qty &&
      other.note == note &&
      other.priority == priority;

  @override
  int get hashCode => Object.hash(id, qty, note, priority);

  @override
  String toString() => '_Order($id, $qty, $note, $priority)';
}

class _NoEdgeStrategy extends TestStrategy<int> {
  const _NoEdgeStrategy();

  @override
  int generate(Random rand) => 1;
}

void main() {
  group('Record combinators', () {
    test('combine2 generates, shrinks components independently, and describes values', () async {
      final pairStrat = combine2(
        intStrategy(min: 0, max: 50),
        stringStrategy(
          minLength: 1,
          maxLength: 10,
          includeWhitespace: false,
          includePunctuation: false,
          includeUnicode: false,
        ),
      );

      expect(pairStrat.describeValue((7, 'hi\n')), equals(r'(7, "hi\n")'));
      expect(
        pairStrat.edgeCases.map((n) => n.value).toList(),
        equals([(0, 'a')]),
      );

      final missingEdge = combine2(const _NoEdgeStrategy(), intStrategy());
      expect(missingEdge.edgeCases, isEmpty);

      late PropertyFailure<(int, String)> caught;
      try {
        await forAll(
          pairStrat,
          (pair) {
            final (count, label) = pair;
            if (count >= 5 && label.length >= 2) {
              fail('Invalid pair');
            }
          },
          iterations: 150,
          seed: 42,
        );
        fail('Expected PropertyFailure to be thrown');
      } on PropertyFailure<(int, String)> catch (e) {
        caught = e;
      }

      expect(caught.shrunkValue, equals((5, 'aa')));
    });

    test(
      'combine3 shrinks independently and delegates describeValue',
      () async {
        final strat = combine3(
          intStrategy(min: 1, max: 20),
          intStrategy(min: 1, max: 20),
          stringStrategy(
            minLength: 0,
            maxLength: 5,
            includeWhitespace: false,
            includePunctuation: false,
            includeUnicode: false,
          ),
        );

        expect(strat.describeValue((1, 2, 'x')), equals('(1, 2, "x")'));
        expect(
          strat.edgeCases.map((n) => n.value).toList(),
          equals([(1, 1, '')]),
        );

        late PropertyFailure<(int, int, String)> caught;
        try {
          await forAll(
            strat,
            (t) {
              if (t.$1 >= 3 && t.$2 >= 4 && t.$3.length >= 2) {
                fail('Threshold exceeded');
              }
            },
            iterations: 150,
            seed: 9,
          );
          fail('Expected PropertyFailure to be thrown');
        } on PropertyFailure<(int, int, String)> catch (e) {
          caught = e;
        }

        expect(caught.shrunkValue, equals((3, 4, 'aa')));
      },
    );

    test('combine4 maps into domain model and shrinks all fields', () async {
      final orderStrategy = combine4(
        intStrategy(min: 1, max: 100),
        intStrategy(min: 1, max: 50),
        stringStrategy(
          minLength: 1,
          maxLength: 8,
          includeWhitespace: false,
          includePunctuation: false,
          includeUnicode: false,
        ),
        intStrategy(min: 0, max: 10),
      ).map((r) => _Order(id: r.$1, qty: r.$2, note: r.$3, priority: r.$4));

      late PropertyFailure<_Order> caught;
      try {
        await forAll(
          orderStrategy,
          (order) {
            if (order.qty >= 4 && order.priority >= 2) {
              fail('Order exceeds threshold');
            }
          },
          iterations: 200,
          seed: 11,
        );
        fail('Expected PropertyFailure to be thrown');
      } on PropertyFailure<_Order> catch (e) {
        caught = e;
      }

      expect(
        caught.shrunkValue,
        equals(const _Order(id: 1, qty: 4, note: 'a', priority: 2)),
      );
    });
  });

  group('Choice combinators', () {
    test('elementOf validates non-empty, deduplicates edgeCases, and binary-halves toward index 0', () async {
      expect(() => elementOf<int>([]), throwsArgumentError);

      final items = ['first', 'second', 'third', 'fourth', 'fifth'];
      final strat = elementOf(items);
      expect(
        strat.edgeCases.map((n) => n.value).toList(),
        equals(['first', 'fifth']),
      );

      final dedupEdge = elementOf(['a', 'b', 'a']);
      expect(dedupEdge.edgeCases.map((n) => n.value).toList(), equals(['a']));
      expect(dedupEdge.shrink('a'), isEmpty);

      // Index 4 ('fifth') shrinks by diff 4 -> 0 ('first'), 2 -> 2 ('third'), 1 -> 3 ('fourth').
      expect(
        strat.shrink('fifth').toList(),
        equals(['first', 'third', 'fourth']),
      );
      expect(strat.shrink('first'), isEmpty);

      late PropertyFailure<String> caught;
      try {
        await forAll(
          strat,
          (value) {
            expect(value, isNot(anyOf('third', 'fourth', 'fifth')));
          },
          iterations: 50,
          seed: 42,
        );
        fail('Expected PropertyFailure to be thrown');
      } on PropertyFailure<String> catch (e) {
        caught = e;
      }

      expect(caught.shrunkValue, equals('third'));
    });

    test('oneOf validates non-empty, delegates edgeCases, and shrinks toward earlier strategies', () async {
      expect(() => oneOf<int>([]), throwsArgumentError);

      final strat = oneOf<int>([
        intStrategy(min: 0, max: 10),
        intStrategy(min: 100, max: 200),
      ]);

      final edges = strat.edgeCases.map((n) => n.value).toList();
      expect(edges, containsAll([0, 10, 100, 200]));

      final rand = Random(42);
      for (var i = 0; i < 40; i++) {
        final v = strat.generate(rand);
        expect((v >= 0 && v <= 10) || (v >= 100 && v <= 200), isTrue);
      }

      // Property fails for x >= 5; even if initially drawn from [100, 200],
      // oneOf shrinks into the earlier [0, 10] strategy and settles at 5.
      late PropertyFailure<int> caught;
      try {
        await forAll(
          strat,
          (value) {
            expect(value, lessThan(5));
          },
          iterations: 50,
          includeEdgeCases: false,
          seed: 42,
        );
        fail('Expected PropertyFailure to be thrown');
      } on PropertyFailure<int> catch (e) {
        caught = e;
      }

      expect(caught.shrunkValue, equals(5));
    });
  });
}
