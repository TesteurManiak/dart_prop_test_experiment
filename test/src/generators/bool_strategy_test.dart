import 'dart:math' show Random;

import 'package:flutter_prop_testing/flutter_prop_testing.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('BoolStrategy', () {
    test('generates both true and false deterministically for a seed', () {
      final strategy = boolStrategy();
      final r1 = Random(42);
      final r2 = Random(42);
      final first = List.generate(40, (_) => strategy.generate(r1));
      final second = List.generate(40, (_) => strategy.generate(r2));

      expect(first, equals(second));
      expect(first, contains(true));
      expect(first, contains(false));
    });

    test('yields false then true in edgeCases', () {
      const strategy = BoolStrategy();
      final edges = strategy.edgeCases.toList();

      expect(edges.map((n) => n.value).toList(), equals([false, true]));
      expect(edges.first.shrinks, isEmpty);
      expect(edges.last.shrinks.map((n) => n.value).toList(), equals([false]));
    });

    test('shrinks true to false and returns empty for false', () async {
      final strategy = boolStrategy();
      expect(strategy.shrink(true).toList(), equals([false]));
      expect(strategy.shrink(false), isEmpty);

      late PropertyFailure<bool> caught;
      try {
        await forAll(
          strategy,
          (value) {
            expect(value, isFalse);
          },
          includeEdgeCases: false,
          seed: 42,
        );
        fail('Expected PropertyFailure');
      } on PropertyFailure<bool> catch (e) {
        caught = e;
      }

      expect(caught.shrunkValue, isTrue);
    });
  });
}
