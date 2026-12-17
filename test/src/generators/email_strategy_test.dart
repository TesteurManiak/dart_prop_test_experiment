import 'dart:math' show Random;

import 'package:dart_prop_test_experiment/dart_prop_test_experiment.dart';
import 'package:flutter_test/flutter_test.dart';

final RegExp _html5EmailRegex = RegExp(
  r"^[a-zA-Z0-9.!#$%&'*+/=?^_`{|}~-]+@"
  r'[a-zA-Z0-9](?:[a-zA-Z0-9-]{0,61}[a-zA-Z0-9])?'
  r'(?:\.[a-zA-Z0-9](?:[a-zA-Z0-9-]{0,61}[a-zA-Z0-9])?)*$',
);

final RegExp _practicalEmailRegex = RegExp(
  r'^[a-zA-Z0-9]+(?:[._+-][a-zA-Z0-9]+)*@'
  r'(?:[a-zA-Z0-9](?:[a-zA-Z0-9-]{0,61}[a-zA-Z0-9])?\.)+'
  r'[a-zA-Z]{2,63}$',
);

void _expectRfcValidEmail(
  String email, {
  int maxLength = EmailStrategy.maxTotalLength,
  bool allowSingleLabelDomain = false,
}) {
  expect(email.length, lessThanOrEqualTo(maxLength));
  expect(email.length, lessThanOrEqualTo(EmailStrategy.maxTotalLength));
  expect(
    _html5EmailRegex.hasMatch(email),
    isTrue,
    reason: 'Invalid HTML5 email: $email',
  );

  final parts = email.split('@');
  expect(parts, hasLength(2), reason: 'Expected single @ in $email');

  final local = parts[0];
  final domain = parts[1];

  expect(local.length, inInclusiveRange(1, EmailStrategy.maxLocalPartLength));
  expect(local.startsWith('.'), isFalse);
  expect(local.endsWith('.'), isFalse);
  expect(local.contains('..'), isFalse);

  expect(domain.length, inInclusiveRange(1, EmailStrategy.maxDomainLength));
  final labels = domain.split('.');
  if (!allowSingleLabelDomain) {
    expect(labels.length, greaterThanOrEqualTo(2));
    expect(RegExp(r'^[a-zA-Z]{2,63}$').hasMatch(labels.last), isTrue);
  }
  for (final label in labels) {
    expect(
      label.length,
      inInclusiveRange(1, EmailStrategy.maxDomainLabelLength),
      reason: 'Domain label out of 1..63 bounds in $email',
    );
    expect(label.startsWith('-'), isFalse);
    expect(label.endsWith('-'), isFalse);
  }
}

void main() {
  group('emailStrategy', () {
    test('generates strictly valid and diverse emails by default', () {
      const strategy = EmailStrategy();
      final rand = Random(42);
      final emails = List.generate(500, (_) => strategy.generate(rand));

      for (final email in emails) {
        _expectRfcValidEmail(email);
        expect(
          _practicalEmailRegex.hasMatch(email),
          isTrue,
          reason:
              'Default mode should pass strict practical validators: $email',
        );
      }

      expect(
        emails.any((e) => e.split('@').first.contains('.')),
        isTrue,
        reason: 'Should generate dot-separated local-part atoms',
      );
      expect(
        emails.any((e) => e.split('@').first.contains('+')),
        isTrue,
        reason: 'Should generate +tag sub-addressed local parts',
      );
      expect(
        emails.any((e) => RegExp(r'[A-Z]').hasMatch(e)),
        isTrue,
        reason: 'Should generate uppercase ASCII characters',
      );
      expect(
        emails.any((e) => RegExp(r'[0-9]').hasMatch(e)),
        isTrue,
        reason: 'Should generate digits',
      );
      expect(
        emails.any((e) => e.split('@').last.split('.').length >= 3),
        isTrue,
        reason: 'Should generate multi-label subdomains',
      );
      expect(
        emails.any((e) => e.split('@').last.contains('-')),
        isTrue,
        reason: 'Should generate hyphenated domain labels',
      );
      expect(
        emails.any((e) => e.length == EmailStrategy.maxTotalLength),
        isTrue,
        reason: 'Should exercise the exact 254-character total boundary',
      );
      expect(
        emails.any(
          (e) => e.split('@').first.length == EmailStrategy.maxLocalPartLength,
        ),
        isTrue,
        reason: 'Should exercise the 64-character local-part boundary',
      );
    });

    test('respects allowSubAddressing: false and allowUppercase: false', () {
      final strategy = emailStrategy(
        allowSubAddressing: false,
        allowUppercase: false,
      );
      final rand = Random(7);
      final emails = List.generate(300, (_) => strategy.generate(rand));

      for (final email in emails) {
        _expectRfcValidEmail(email);
        expect(email.contains('+'), isFalse);
        expect(email, equals(email.toLowerCase()));
      }
    });

    test(
      'supports full RFC 5322 atext specials when includeRfcSpecials is true',
      () {
        final strategy = emailStrategy(includeRfcSpecials: true);
        final rand = Random(19);
        final emails = List.generate(300, (_) => strategy.generate(rand));

        for (final email in emails) {
          _expectRfcValidEmail(email);
        }
        expect(
          emails.any(
            (e) => RegExp(r"[!#$%&'*/=?^`{|}~]").hasMatch(e.split('@').first),
          ),
          isTrue,
          reason: 'Should generate RFC 5322 special characters in local part',
        );
      },
    );

    test(
      'supports single-label domains when allowSingleLabelDomain is true',
      () {
        final strategy = emailStrategy(allowSingleLabelDomain: true);
        final rand = Random(101);
        final emails = List.generate(300, (_) => strategy.generate(rand));

        for (final email in emails) {
          _expectRfcValidEmail(email, allowSingleLabelDomain: true);
        }
        expect(
          emails.any((e) => !e.split('@').last.contains('.')),
          isTrue,
          reason: 'Should generate single-label dotless domains',
        );
      },
    );

    test('respects custom maxLength down to minimal valid lengths', () {
      final minStandard = emailStrategy(maxLength: 6, allowUppercase: false);
      final rand = Random(0);
      for (var i = 0; i < 30; i++) {
        final email = minStandard.generate(rand);
        _expectRfcValidEmail(email, maxLength: 6);
        expect(email, hasLength(6));
      }

      final minSingle = emailStrategy(
        maxLength: 3,
        allowSingleLabelDomain: true,
        allowUppercase: false,
      );
      for (var i = 0; i < 30; i++) {
        final email = minSingle.generate(rand);
        _expectRfcValidEmail(email, maxLength: 3, allowSingleLabelDomain: true);
        expect(email, hasLength(3));
      }
    });

    test('throws ArgumentError for out-of-range maxLength', () {
      expect(() => emailStrategy(maxLength: 255), throwsArgumentError);
      expect(() => emailStrategy(maxLength: 5), throwsArgumentError);
      expect(
        () => emailStrategy(maxLength: 2, allowSingleLabelDomain: true),
        throwsArgumentError,
      );
    });

    test(
      'is deterministic for a given Random seed and quotes describeValue',
      () {
        final strategy = emailStrategy();
        final first = List.generate(50, (_) => strategy.generate(Random(555)));
        final second = List.generate(50, (_) => strategy.generate(Random(555)));

        expect(first, equals(second));
        expect(
          strategy.describeValue('jane@example.com'),
          equals('"jane@example.com"'),
        );
      },
    );

    group('edgeCases', () {
      test('yields deduplicated valid boundary emails covering RFC limits', () {
        final edges = emailStrategy().edgeCases.map((n) => n.value).toList();

        expect(edges.toSet().length, equals(edges.length));
        for (final edge in edges) {
          _expectRfcValidEmail(edge);
        }

        expect(
          edges,
          containsAll([
            'a@a.aa',
            'j.doe+sales@example.com',
            'Jane.Doe@Example.COM',
            '${'a' * 64}@a.aa',
            'a@${'a' * 63}.aa',
          ]),
        );
        expect(
          edges.any((e) => e.length == EmailStrategy.maxTotalLength),
          isTrue,
        );
      });

      test('filters edge cases according to configuration flags', () {
        final restricted = emailStrategy(
          maxLength: 12,
          allowSubAddressing: false,
          allowUppercase: false,
        ).edgeCases.map((n) => n.value).toList();

        expect(restricted, isNotEmpty);
        for (final edge in restricted) {
          _expectRfcValidEmail(edge, maxLength: 12);
          expect(edge.contains('+'), isFalse);
          expect(edge, equals(edge.toLowerCase()));
        }
      });
    });

    group('shrink', () {
      test(
        'shrinks unconditional failure to minimal valid email a@a.aa',
        () async {
          late PropertyFailure<String> caught;
          try {
            await forAll(
              emailStrategy(),
              (_) => fail('Always fails'),
              includeEdgeCases: false,
              seed: 42,
            );
            fail('Expected PropertyFailure');
          } on PropertyFailure<String> catch (e) {
            caught = e;
          }

          expect(caught.shrunkValue, equals('a@a.aa'));
          expect(
            caught.toString(),
            contains('Minimal counterexample: "a@a.aa"'),
          );
        },
      );

      test('shrinks sub-addressing failure to a+a@a.aa', () async {
        late PropertyFailure<String> caught;
        try {
          await forAll(
            emailStrategy(),
            (email) {
              expect(email.contains('+'), isFalse);
            },
            iterations: 100,
            seed: 42,
          );
          fail('Expected PropertyFailure');
        } on PropertyFailure<String> catch (e) {
          caught = e;
        }

        expect(caught.shrunkValue, equals('a+a@a.aa'));
      });

      test('shrinks hyphenated domain failure to a@a-a.aa', () async {
        late PropertyFailure<String> caught;
        try {
          await forAll(
            emailStrategy(),
            (email) {
              expect(email.split('@').last.contains('-'), isFalse);
            },
            iterations: 100,
            seed: 42,
          );
          fail('Expected PropertyFailure');
        } on PropertyFailure<String> catch (e) {
          caught = e;
        }

        expect(caught.shrunkValue, equals('a@a-a.aa'));
      });

      test(
        'shrinks uppercase failure to minimal uppercase counterexample',
        () async {
          late PropertyFailure<String> caught;
          try {
            await forAll(
              emailStrategy(),
              (email) {
                expect(email, equals(email.toLowerCase()));
              },
              includeEdgeCases: false,
              iterations: 100,
              seed: 42,
            );
            fail('Expected PropertyFailure');
          } on PropertyFailure<String> catch (e) {
            caught = e;
          }

          _expectRfcValidEmail(caught.shrunkValue);
          expect(caught.shrunkValue, hasLength(6));
          expect(
            caught.shrunkValue,
            anyOf(
              equals('A@a.aa'),
              equals('a@A.aa'),
              equals('a@a.Aa'),
              equals('a@a.aA'),
            ),
          );
        },
      );

      test('shrinks high length-threshold failure to exact boundary without exhausting budget', () async {
        late PropertyFailure<String> caught;
        try {
          await forAll(
            emailStrategy(),
            (email) {
              expect(email.length, lessThanOrEqualTo(180));
            },
            iterations: 100,
            seed: 42,
          );
          fail('Expected PropertyFailure');
        } on PropertyFailure<String> catch (e) {
          caught = e;
        }

        _expectRfcValidEmail(caught.shrunkValue);
        expect(caught.shrunkValue, hasLength(181));
        expect(caught.shrinkBudgetExhausted, isFalse);
        expect(RegExp(r'^[a.@]+$').hasMatch(caught.shrunkValue), isTrue);
      });

      test('only yields valid candidates and returns empty for minimal or invalid values', () {
        final strategy = emailStrategy();
        expect(strategy.shrink('a@a.aa'), isEmpty);
        expect(strategy.shrink('not-an-email'), isEmpty);
        expect(strategy.shrink('a@${'b' * 64}.com'), isEmpty);

        const sample = 'Jane.Doe_99+Sales-2026@Sub-1.My-Domain.COM';
        final candidates = strategy.shrink(sample).toList();
        expect(candidates, isNotEmpty);
        expect(candidates, isNot(contains(sample)));
        for (final candidate in candidates) {
          _expectRfcValidEmail(candidate);
          expect(candidate.length, lessThanOrEqualTo(sample.length));
        }
      });
    });
  });
}
