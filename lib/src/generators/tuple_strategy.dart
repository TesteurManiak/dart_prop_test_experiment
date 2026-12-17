import 'dart:math' show Random;

import 'shrinkable.dart';
import 'strategy.dart';

/// Combines two strategies into a strategy yielding `(A, B)` records with
/// independent component shrinking.
TestStrategy<(A, B)> combine2<A, B>(TestStrategy<A> s1, TestStrategy<B> s2) =>
    _Combine2Strategy<A, B>(s1, s2);

/// Combines three strategies into a strategy yielding `(A, B, C)` records with
/// independent component shrinking.
TestStrategy<(A, B, C)> combine3<A, B, C>(
  TestStrategy<A> s1,
  TestStrategy<B> s2,
  TestStrategy<C> s3,
) => _Combine3Strategy<A, B, C>(s1, s2, s3);

/// Combines four strategies into a strategy yielding `(A, B, C, D)` records
/// with independent component shrinking.
TestStrategy<(A, B, C, D)> combine4<A, B, C, D>(
  TestStrategy<A> s1,
  TestStrategy<B> s2,
  TestStrategy<C> s3,
  TestStrategy<D> s4,
) => _Combine4Strategy<A, B, C, D>(s1, s2, s3, s4);

/// Returns a strategy that selects uniformly from [elements] and shrinks
/// toward earlier elements in the list via binary halving on the index.
TestStrategy<T> elementOf<T>(List<T> elements) {
  if (elements.isEmpty) {
    throw ArgumentError.value(elements, 'elements', 'must not be empty');
  }
  return _ElementOfStrategy<T>(List<T>.unmodifiable(elements));
}

/// Returns a strategy that picks a sub-strategy from [strategies] and shrinks
/// both toward earlier strategies and within the chosen strategy's shrink tree.
TestStrategy<T> oneOf<T>(List<TestStrategy<T>> strategies) {
  if (strategies.isEmpty) {
    throw ArgumentError.value(strategies, 'strategies', 'must not be empty');
  }
  return _OneOfStrategy<T>(List<TestStrategy<T>>.unmodifiable(strategies));
}

class const _Combine2Strategy<A, B>(
  final TestStrategy<A> _s1,
  final TestStrategy<B> _s2,
) extends TestStrategy<(A, B)> {
  Shrinkable<(A, B)> _buildTree(Shrinkable<A> a, Shrinkable<B> b) =>
      Shrinkable<(A, B)>((a.value, b.value), () sync* {
        for (final nextA in a.shrinks) {
          yield _buildTree(nextA, b);
        }
        for (final nextB in b.shrinks) {
          yield _buildTree(a, nextB);
        }
      });

  @override
  Iterable<Shrinkable<(A, B)>> get edgeCases sync* {
    final it1 = _s1.edgeCases.iterator;
    final it2 = _s2.edgeCases.iterator;
    if (it1.moveNext() && it2.moveNext()) {
      yield _buildTree(it1.current, it2.current);
    }
  }

  @override
  (A, B) generate(Random rand) => generateShrinkable(rand).value;

  @override
  Shrinkable<(A, B)> generateShrinkable(Random rand) =>
      _buildTree(_s1.generateShrinkable(rand), _s2.generateShrinkable(rand));

  @override
  Iterable<(A, B)> shrink((A, B) value) => _buildTree(
    Shrinkable<A>.fromValue(value.$1, _s1.shrink),
    Shrinkable<B>.fromValue(value.$2, _s2.shrink),
  ).shrinks.map((node) => node.value);

  @override
  String describeValue((A, B) value) =>
      '(${_s1.describeValue(value.$1)}, ${_s2.describeValue(value.$2)})';
}

class const _Combine3Strategy<A, B, C>(
  final TestStrategy<A> _s1,
  final TestStrategy<B> _s2,
  final TestStrategy<C> _s3,
) extends TestStrategy<(A, B, C)> {
  Shrinkable<(A, B, C)> _buildTree(
    Shrinkable<A> a,
    Shrinkable<B> b,
    Shrinkable<C> c,
  ) => Shrinkable<(A, B, C)>((a.value, b.value, c.value), () sync* {
    for (final nextA in a.shrinks) {
      yield _buildTree(nextA, b, c);
    }
    for (final nextB in b.shrinks) {
      yield _buildTree(a, nextB, c);
    }
    for (final nextC in c.shrinks) {
      yield _buildTree(a, b, nextC);
    }
  });

  @override
  Iterable<Shrinkable<(A, B, C)>> get edgeCases sync* {
    final it1 = _s1.edgeCases.iterator;
    final it2 = _s2.edgeCases.iterator;
    final it3 = _s3.edgeCases.iterator;
    if (it1.moveNext() && it2.moveNext() && it3.moveNext()) {
      yield _buildTree(it1.current, it2.current, it3.current);
    }
  }

  @override
  (A, B, C) generate(Random rand) => generateShrinkable(rand).value;

  @override
  Shrinkable<(A, B, C)> generateShrinkable(Random rand) => _buildTree(
    _s1.generateShrinkable(rand),
    _s2.generateShrinkable(rand),
    _s3.generateShrinkable(rand),
  );

  @override
  Iterable<(A, B, C)> shrink((A, B, C) value) => _buildTree(
    Shrinkable<A>.fromValue(value.$1, _s1.shrink),
    Shrinkable<B>.fromValue(value.$2, _s2.shrink),
    Shrinkable<C>.fromValue(value.$3, _s3.shrink),
  ).shrinks.map((node) => node.value);

  @override
  String describeValue((A, B, C) value) =>
      '(${_s1.describeValue(value.$1)}, ${_s2.describeValue(value.$2)}, '
      '${_s3.describeValue(value.$3)})';
}

class const _Combine4Strategy<A, B, C, D>(
  final TestStrategy<A> _s1,
  final TestStrategy<B> _s2,
  final TestStrategy<C> _s3,
  final TestStrategy<D> _s4,
) extends TestStrategy<(A, B, C, D)> {
  Shrinkable<(A, B, C, D)> _buildTree(
    Shrinkable<A> a,
    Shrinkable<B> b,
    Shrinkable<C> c,
    Shrinkable<D> d,
  ) => Shrinkable<(A, B, C, D)>((a.value, b.value, c.value, d.value), () sync* {
    for (final nextA in a.shrinks) {
      yield _buildTree(nextA, b, c, d);
    }
    for (final nextB in b.shrinks) {
      yield _buildTree(a, nextB, c, d);
    }
    for (final nextC in c.shrinks) {
      yield _buildTree(a, b, nextC, d);
    }
    for (final nextD in d.shrinks) {
      yield _buildTree(a, b, c, nextD);
    }
  });

  @override
  Iterable<Shrinkable<(A, B, C, D)>> get edgeCases sync* {
    final it1 = _s1.edgeCases.iterator;
    final it2 = _s2.edgeCases.iterator;
    final it3 = _s3.edgeCases.iterator;
    final it4 = _s4.edgeCases.iterator;
    if (it1.moveNext() && it2.moveNext() && it3.moveNext() && it4.moveNext()) {
      yield _buildTree(it1.current, it2.current, it3.current, it4.current);
    }
  }

  @override
  (A, B, C, D) generate(Random rand) => generateShrinkable(rand).value;

  @override
  Shrinkable<(A, B, C, D)> generateShrinkable(Random rand) => _buildTree(
    _s1.generateShrinkable(rand),
    _s2.generateShrinkable(rand),
    _s3.generateShrinkable(rand),
    _s4.generateShrinkable(rand),
  );

  @override
  Iterable<(A, B, C, D)> shrink((A, B, C, D) value) => _buildTree(
    Shrinkable<A>.fromValue(value.$1, _s1.shrink),
    Shrinkable<B>.fromValue(value.$2, _s2.shrink),
    Shrinkable<C>.fromValue(value.$3, _s3.shrink),
    Shrinkable<D>.fromValue(value.$4, _s4.shrink),
  ).shrinks.map((node) => node.value);

  @override
  String describeValue((A, B, C, D) value) =>
      '(${_s1.describeValue(value.$1)}, ${_s2.describeValue(value.$2)}, '
      '${_s3.describeValue(value.$3)}, ${_s4.describeValue(value.$4)})';
}

class const _ElementOfStrategy<T>(final List<T> _elements)
    extends TestStrategy<T> {
  Shrinkable<T> _buildNode(int index) =>
      Shrinkable<T>(_elements[index], () sync* {
        if (index <= 0) {
          return;
        }
        var diff = index;
        while (diff != 0) {
          final targetIndex = index - diff;
          if (_elements[targetIndex] != _elements[index]) {
            yield _buildNode(targetIndex);
          }
          diff ~/= 2;
        }
      });

  @override
  Iterable<Shrinkable<T>> get edgeCases sync* {
    yield _buildNode(0);
    if (_elements.length > 1 && _elements.last != _elements.first) {
      yield _buildNode(_elements.length - 1);
    }
  }

  @override
  T generate(Random rand) => _elements[rand.nextInt(_elements.length)];

  @override
  Shrinkable<T> generateShrinkable(Random rand) =>
      _buildNode(rand.nextInt(_elements.length));

  @override
  Iterable<T> shrink(T value) sync* {
    final index = _elements.indexOf(value);
    if (index <= 0) {
      return;
    }
    final seen = <T>{value};
    var diff = index;
    while (diff != 0) {
      final candidate = _elements[index - diff];
      if (seen.add(candidate)) {
        yield candidate;
      }
      diff ~/= 2;
    }
  }
}

class const _OneOfStrategy<T>(final List<TestStrategy<T>> _strategies)
    extends TestStrategy<T> {
  Shrinkable<T> _wrap(int idx, Shrinkable<T> node, int seed) =>
      Shrinkable<T>(node.value, () sync* {
        for (var earlierIdx = 0; earlierIdx < idx; earlierIdx++) {
          final earlier = _strategies[earlierIdx];
          final edgeIt = earlier.edgeCases.iterator;
          Shrinkable<T>? firstEdge;
          if (edgeIt.moveNext()) {
            firstEdge = edgeIt.current;
            yield _wrap(earlierIdx, firstEdge, seed);
          }
          final sampled = earlier.generateShrinkable(Random(seed + earlierIdx));
          if (firstEdge == null || sampled.value != firstEdge.value) {
            yield _wrap(earlierIdx, sampled, seed);
          }
        }
        yield* node.shrinks;
      });

  @override
  Iterable<Shrinkable<T>> get edgeCases sync* {
    for (final strategy in _strategies) {
      yield* strategy.edgeCases;
    }
  }

  @override
  T generate(Random rand) => generateShrinkable(rand).value;

  @override
  Shrinkable<T> generateShrinkable(Random rand) {
    final idx = rand.nextInt(_strategies.length);
    final seed = rand.nextInt(0x7fffffff);
    final chosenNode = _strategies[idx].generateShrinkable(rand);
    return _wrap(idx, chosenNode, seed);
  }

  @override
  Iterable<T> shrink(T value) sync* {
    final seen = <T>{value};
    for (final strategy in _strategies) {
      for (final candidate in strategy.shrink(value)) {
        if (seen.add(candidate)) {
          yield candidate;
        }
      }
    }
  }
}
