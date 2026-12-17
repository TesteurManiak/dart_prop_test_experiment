import 'dart:math' show Random;

import 'shrinkable.dart';
import 'strategy.dart';

/// A [TestStrategy] that generates `bool` values and shrinks `true` to `false`.
class const BoolStrategy() extends TestStrategy<bool> {
  @override
  Iterable<Shrinkable<bool>> get edgeCases sync* {
    yield Shrinkable.fromValue(false, shrink);
    yield Shrinkable.fromValue(true, shrink);
  }

  @override
  bool generate(Random rand) => rand.nextBool();

  @override
  Iterable<bool> shrink(bool value) => value ? const [false] : const [];
}

/// Returns a strategy generating `bool` values that shrinks `true` to `false`.
TestStrategy<bool> boolStrategy() => const BoolStrategy();
