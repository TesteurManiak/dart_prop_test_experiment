import 'dart:math' show Random;

import 'package:dart_prop_test_experiment/dart_prop_test_experiment.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('UriStrategy', () {
    test('validates schemes in factory and constructor', () {
      expect(() => uriStrategy(schemes: const []), throwsArgumentError);
      expect(() => uriStrategy(schemes: const ['1http']), throwsArgumentError);
      expect(() => uriStrategy(schemes: const ['ht tp']), throwsArgumentError);
      expect(() => UriStrategy(schemes: const []), throwsAssertionError);
    });

    test('generates valid URIs deterministically and avoids default ports', () {
      final strat = uriStrategy();
      final r1 = Random(42);
      final r2 = Random(42);
      final first = List.generate(120, (_) => strat.generate(r1));
      final second = List.generate(120, (_) => strat.generate(r2));

      expect(first, equals(second));
      for (final uri in first) {
        expect(uri.scheme, anyOf('http', 'https'));
        expect(uri.host, isNotEmpty);
        expect(uri.host, equals(uri.host.toLowerCase()));
        expect(uri.host.contains('.'), isTrue);
        expect(uri.toString(), isNot(endsWith('?')));
        if (uri.hasPort) {
          expect(uri.port, inInclusiveRange(1, 65535));
          if (uri.scheme == 'http') expect(uri.port, isNot(80));
          if (uri.scheme == 'https') expect(uri.port, isNot(443));
        }
      }

      expect(first.any((u) => u.hasPort), isTrue);
      expect(first.any((u) => u.pathSegments.isNotEmpty), isTrue);
      expect(first.any((u) => u.hasQuery), isTrue);
      expect(first.any((u) => u.hasFragment), isTrue);
    });

    test(
      'respects allowPort, allowPath, allowQuery, and allowFragment flags',
      () {
        final minimalOnly = uriStrategy(
          schemes: const ['HTTPS'],
          allowPort: false,
          allowPath: false,
          allowQuery: false,
          allowFragment: false,
        );
        final rand = Random(13);
        for (var i = 0; i < 60; i++) {
          final uri = minimalOnly.generate(rand);
          expect(uri.scheme, equals('https'));
          expect(uri.hasPort, isFalse);
          expect(uri.path, isEmpty);
          expect(uri.hasQuery, isFalse);
          expect(uri.hasFragment, isFalse);
        }
        for (final edge in minimalOnly.edgeCases.map((n) => n.value)) {
          expect(edge.hasPort, isFalse);
          expect(edge.path, isEmpty);
          expect(edge.hasQuery, isFalse);
          expect(edge.hasFragment, isFalse);
        }
      },
    );

    test('yields minimal URI first in edgeCases and shrinks via forAll and shrink()', () async {
      final strat = uriStrategy(schemes: const ['http', 'https']);
      final edges = strat.edgeCases.map((n) => n.value).toList();
      expect(edges.first, equals(Uri.parse('http://a.aa')));
      expect(strat.shrink(Uri.parse('http://a.aa')), isEmpty);
      expect(strat.shrink(Uri.parse('ftp://a.aa')), isEmpty);

      final directSample = Uri.parse(
        'https://sub.example.com:8080/users/profile?q=test#frag',
      );
      final directShrinks = strat.shrink(directSample).toList();
      expect(directShrinks, isNotEmpty);
      expect(directShrinks, isNot(contains(directSample)));

      late PropertyFailure<Uri> unconditional;
      try {
        await forAll(
          strat,
          (_) => fail('Always fails'),
          includeEdgeCases: false,
          seed: 42,
        );
        fail('Expected PropertyFailure');
      } on PropertyFailure<Uri> catch (e) {
        unconditional = e;
      }
      expect(unconditional.shrunkValue, equals(Uri.parse('http://a.aa')));

      late PropertyFailure<Uri> pathFailure;
      try {
        await forAll(
          strat,
          (uri) {
            expect(uri.pathSegments.length, lessThan(2));
          },
          iterations: 150,
          seed: 42,
        );
        fail('Expected PropertyFailure');
      } on PropertyFailure<Uri> catch (e) {
        pathFailure = e;
      }
      expect(pathFailure.shrunkValue.scheme, equals('http'));
      expect(pathFailure.shrunkValue.host, equals('a.aa'));
      expect(pathFailure.shrunkValue.hasPort, isFalse);
      expect(pathFailure.shrunkValue.hasQuery, isFalse);
      expect(pathFailure.shrunkValue.hasFragment, isFalse);
      expect(pathFailure.shrunkValue.pathSegments, equals(['a', 'a']));
    });
  });
}
