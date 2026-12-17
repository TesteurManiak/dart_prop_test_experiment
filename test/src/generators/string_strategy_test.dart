import 'dart:math' show Random;

import 'package:dart_prop_test_experiment/dart_prop_test_experiment.dart';
import 'package:flutter_test/flutter_test.dart';

bool _hasUnpairedSurrogate(String input) {
  final units = input.codeUnits;
  for (var i = 0; i < units.length; i++) {
    final unit = units[i];
    if (unit >= 0xD800 && unit <= 0xDBFF) {
      if (i + 1 >= units.length ||
          units[i + 1] < 0xDC00 ||
          units[i + 1] > 0xDFFF) {
        return true;
      }
      i++;
    } else if (unit >= 0xDC00 && unit <= 0xDFFF) {
      return true;
    }
  }
  return false;
}

void main() {
  final alphanumeric = RegExp(r'^[a-zA-Z0-9]*$');

  group('stringStrategy', () {
    test('uses default bounds of 0 to 100 and includes whitespace, punctuation, and Unicode', () {
      final strategy = stringStrategy();
      final rand = Random(42);
      final values = List.generate(300, (_) => strategy.generate(rand));

      expect(values, hasLength(300));
      for (final value in values) {
        expect(value.length, inInclusiveRange(0, 100));
        expect(_hasUnpairedSurrogate(value), isFalse);
      }

      expect(
        values.any((s) => s.startsWith(' ') || s.endsWith(' ')),
        isTrue,
        reason: 'Should generate strings with leading or trailing spaces',
      );
      expect(
        values.any(
          (s) => s.runes.any(
            (r) => StringStrategy.asciiPunctuation.runes.contains(r),
          ),
        ),
        isTrue,
        reason: 'Should generate ASCII punctuation',
      );
      expect(
        values.any((s) => s.runes.any((r) => r > 0x7F)),
        isTrue,
        reason: 'Should generate non-ASCII Unicode characters',
      );
      expect(
        values.any((s) => s.runes.any((r) => r > 0xFFFF)),
        isTrue,
        reason: 'Should generate supplementary-plane Unicode (emoji)',
      );
    });

    test('supports alphanumeric-only mode via flags and named constructor', () {
      const constStrategy = StringStrategy.alphanumeric(
        minLength: 5,
        maxLength: 10,
      );
      final factoryStrategy = stringStrategy(
        minLength: 5,
        maxLength: 10,
        includeWhitespace: false,
        includePunctuation: false,
        includeUnicode: false,
      );

      final rand1 = Random(123);
      final rand2 = Random(123);
      final values1 = List.generate(200, (_) => constStrategy.generate(rand1));
      final values2 = List.generate(
        200,
        (_) => factoryStrategy.generate(rand2),
      );

      expect(values1, equals(values2));
      for (final value in values1) {
        expect(value.length, inInclusiveRange(5, 10));
        expect(alphanumeric.hasMatch(value), isTrue);
      }
      expect(values1.map((s) => s.length).toSet().length, greaterThan(1));
      expect(values1.toSet().length, greaterThan(1));
    });

    test('supports ASCII-only mode without non-ASCII Unicode', () {
      const strategy = StringStrategy.ascii(minLength: 1, maxLength: 40);
      final rand = Random(99);
      final values = List.generate(200, (_) => strategy.generate(rand));

      for (final value in values) {
        expect(value.length, inInclusiveRange(1, 40));
        expect(value.codeUnits.every((c) => c < 128), isTrue);
      }
      expect(values.any((s) => s.contains(' ')), isTrue);
    });

    test('supports custom charset including supplementary Unicode', () {
      final binary = stringStrategy(minLength: 4, maxLength: 8, charset: '01');
      final rand = Random(7);
      for (var i = 0; i < 50; i++) {
        final value = binary.generate(rand);
        expect(value.length, inInclusiveRange(4, 8));
        expect(RegExp(r'^[01]+$').hasMatch(value), isTrue);
      }

      final emojiOnly = stringStrategy(
        minLength: 1,
        maxLength: 6,
        charset: '🚀🎉',
      );
      for (var i = 0; i < 50; i++) {
        final value = emojiOnly.generate(rand);
        expect(value.length, anyOf(equals(2), equals(4), equals(6)));
        expect(_hasUnpairedSurrogate(value), isFalse);
        expect(value.runes.every((r) => r == 0x1F680 || r == 0x1F389), isTrue);
      }
    });

    test('handles minLength == maxLength even with supplementary Unicode', () {
      final strategy = stringStrategy(minLength: 7, maxLength: 7);
      final rand = Random(0);
      final values = List.generate(100, (_) => strategy.generate(rand));

      for (final value in values) {
        expect(value, hasLength(7));
        expect(_hasUnpairedSurrogate(value), isFalse);
      }
    });

    test(
      'handles minLength == 0 and maxLength == 0 by returning empty strings',
      () {
        final strategy = stringStrategy(minLength: 0, maxLength: 0);
        final rand = Random(0);
        final values = List.generate(10, (_) => strategy.generate(rand));

        expect(values, everyElement(isEmpty));
      },
    );

    test(
      'throws ArgumentError for invalid length bounds or invalid charset',
      () {
        expect(
          () => stringStrategy(minLength: 10, maxLength: 5),
          throwsArgumentError,
        );
        expect(
          () => stringStrategy(minLength: -1, maxLength: 5),
          throwsArgumentError,
        );
        expect(
          () => stringStrategy(minLength: -2, maxLength: -1),
          throwsArgumentError,
        );
        expect(() => stringStrategy(charset: ''), throwsArgumentError);
        expect(
          () => stringStrategy(charset: String.fromCharCode(0xD83D)),
          throwsArgumentError,
        );
        expect(
          () => stringStrategy(minLength: 3, maxLength: 3, charset: '🚀🎉'),
          throwsArgumentError,
        );
      },
    );

    test('is deterministic for a given Random seed', () {
      final strategy = stringStrategy(minLength: 3, maxLength: 24);
      final firstRand = Random(999);
      final secondRand = Random(999);
      final first = List.generate(50, (_) => strategy.generate(firstRand));
      final second = List.generate(50, (_) => strategy.generate(secondRand));

      expect(first, equals(second));
    });

    test(
      'describeValue quotes strings and escapes whitespace without mangling',
      () {
        final strategy = stringStrategy();

        expect(strategy.describeValue(''), equals('""'));
        expect(strategy.describeValue(' '), equals('" "'));
        expect(strategy.describeValue('a\nb\t'), equals(r'"a\nb\t"'));
        expect(strategy.describeValue('myString'), equals('"myString"'));
      },
    );

    test('works with forAll', () async {
      await forAll(
        stringStrategy(minLength: 1, maxLength: 20),
        (value) {
          expect(value, isNotEmpty);
          expect(value.length, lessThanOrEqualTo(20));
          expect(_hasUnpairedSurrogate(value), isFalse);
        },
        iterations: 50,
        seed: 7,
      );
    });

    group('shrink', () {
      test(
        'shrinks toward empty string and simplifies characters toward a',
        () {
          final strategy = stringStrategy(minLength: 0, maxLength: 10);
          final candidates = strategy.shrink('b9').toList();

          expect(candidates.first, isEmpty);
          expect(candidates, containsAll(['9', 'b', 'a9', 'ba']));
          expect(candidates, isNot(contains('b9')));
        },
      );

      test('never shrinks below minLength or splits surrogate pairs', () {
        final strategy = stringStrategy(minLength: 3, maxLength: 12);
        final candidates = strategy.shrink('Z🚀é1').toList();

        expect(candidates, isNotEmpty);
        for (final candidate in candidates) {
          expect(candidate.length, inInclusiveRange(3, 6));
          expect(_hasUnpairedSurrogate(candidate), isFalse);
        }
      });

      test('simplifies supplementary emoji at exact minLength boundary to minimal ASCII', () async {
        late PropertyFailure<String> caught;
        try {
          await forAll(
            stringStrategy(minLength: 3, maxLength: 12),
            (value) {
              expect(value.length, lessThan(3));
            },
            iterations: 30,
            seed: 11,
          );
          fail('Expected PropertyFailure to be thrown');
        } on PropertyFailure<String> catch (e) {
          caught = e;
        }

        expect(caught.shrunkValue, equals('aaa'));
      });

      test('shrinks leading/trailing space failure to a single space counterexample', () async {
        late PropertyFailure<String> caught;
        try {
          await forAll(
            stringStrategy(maxLength: 200),
            (value) {
              expect(!value.startsWith(' ') && !value.endsWith(' '), isTrue);
            },
            iterations: 100,
            seed: 42,
          );
          fail('Expected PropertyFailure to be thrown');
        } on PropertyFailure<String> catch (e) {
          caught = e;
        }

        expect(caught.shrunkValue, equals(' '));
        expect(caught.toString(), contains('Minimal counterexample: " "'));
      });

      test('returns empty iterable for already-minimal string', () {
        expect(stringStrategy(minLength: 0, maxLength: 5).shrink(''), isEmpty);
        expect(
          stringStrategy(minLength: 3, maxLength: 5).shrink('aaa'),
          isEmpty,
        );
      });
    });

    group('edgeCases', () {
      test(
        'yields deduplicated valid boundary strings for default charset',
        () {
          final edges = stringStrategy(
            minLength: 0,
            maxLength: 10,
          ).edgeCases.map((n) => n.value).toList();

          expect(edges.toSet().length, equals(edges.length));
          expect(
            edges,
            containsAll([
              '',
              ' ',
              '\n',
              '\t',
              '😀',
              'aaaaaaaaaa',
              ' aaaaaaaa ',
            ]),
          );
        },
      );

      test('respects alphanumeric and length constraints', () {
        final edges = const StringStrategy.alphanumeric(
          minLength: 2,
          maxLength: 5,
        ).edgeCases.map((n) => n.value).toList();

        expect(edges, equals(['aa', 'aaaaa']));
      });

      test('handles supplementary-only and mixed charsets cleanly', () {
        final emojiOnly = stringStrategy(
          minLength: 1,
          maxLength: 5,
          charset: '🚀🎉',
        ).edgeCases.map((n) => n.value).toList();
        expect(emojiOnly, equals(['🚀', '🚀🚀']));

        final mixed = stringStrategy(
          minLength: 3,
          maxLength: 5,
          charset: '🚀ab',
        ).edgeCases.map((n) => n.value).toList();
        expect(mixed, equals(['aaa', 'aaaaa']));
      });
    });
  });
}
