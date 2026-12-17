import 'dart:math' as math show max, min;
import 'dart:math' show Random;
import 'dart:typed_data' show ByteData;

import 'shrinkable.dart';
import 'strategy.dart';

/// A [TestStrategy] that generates IEEE-754 `double` values within
/// `[min, max]`, optionally including `NaN`, infinities, and `-0.0`.
///
/// Shrinking moves `NaN` and infinities into finite bounds, normalizes `-0.0`
/// to `+0.0`, and binary-halves finite values toward `0.0` or the nearest bound.
class const DoubleStrategy({
  /// The inclusive lower finite bound for generated values.
  final double min = -1000.0,

  /// The inclusive upper finite bound for generated values.
  final double max = 1000.0,

  /// Whether `double.nan` may be generated and included in [edgeCases].
  final bool allowNan = false,

  /// Whether `double.infinity` and `double.negativeInfinity` may be generated
  /// and included in [edgeCases].
  final bool allowInfinity = false,

  /// Whether negative zero (`-0.0`) may be generated when `0.0` lies within
  /// `[min, max]` with a negative or `-0.0` lower bound.
  final bool includeNegativeZero = true,
}) extends TestStrategy<double> {
  this
    : assert(
        min > -double.infinity && min < double.infinity,
        'min must be finite',
      ),
      assert(
        max > -double.infinity && max < double.infinity,
        'max must be finite',
      ),
      assert(min <= max, 'min should not be greater than max');

  /// Creates a strategy covering the full IEEE-754 finite range along with
  /// `NaN`, infinities, and `-0.0`.
  const new ieee754()
    : this(
        min: -double.maxFinite,
        max: double.maxFinite,
        allowNan: true,
        allowInfinity: true,
        includeNegativeZero: true,
      );

  static final ByteData _scratch = ByteData(8);

  static (int, int) _doubleKey(double value) {
    if (value.isNaN) {
      return const (0x7ff80000, 0);
    }
    _scratch.setFloat64(0, value);
    return (_scratch.getUint32(0), _scratch.getUint32(4));
  }

  bool get _allowsNegativeZero =>
      includeNegativeZero && (min < 0.0 || identical(min, -0.0)) && max >= 0.0;

  bool get _allowsPositiveZero =>
      min <= 0.0 &&
      max >= 0.0 &&
      !(identical(max, -0.0) && _allowsNegativeZero);

  double get _target {
    if (min > 0.0) {
      return min;
    }
    if (max < 0.0) {
      return max;
    }
    return _allowsPositiveZero ? 0.0 : -0.0;
  }

  bool _isInBounds(double value) {
    if (value.isNaN) {
      return allowNan;
    }
    if (value.isInfinite) {
      return allowInfinity;
    }
    if (value == 0.0) {
      return value.isNegative ? _allowsNegativeZero : _allowsPositiveZero;
    }
    return value >= min && value <= max;
  }

  double _normalizeZero(double value) {
    if (value == 0.0 && value.isNegative && !_allowsNegativeZero) {
      return 0.0;
    }
    return value;
  }

  double _sampleFiniteRange(Random rand, double lo, double hi) {
    if (lo == hi) {
      return _normalizeZero(lo);
    }
    final t = rand.nextDouble();
    var value = lo * (1.0 - t) + hi * t;
    if (value < lo) {
      value = lo;
    } else if (value > hi) {
      value = hi;
    }
    return _normalizeZero(value);
  }

  @override
  Iterable<Shrinkable<double>> get edgeCases sync* {
    final candidates = <double>[
      0.0,
      if (_allowsNegativeZero) -0.0,
      1.0,
      -1.0,
      min,
      max,
      if (allowInfinity) double.infinity,
      if (allowInfinity) double.negativeInfinity,
      if (allowNan) double.nan,
    ];
    final seen = <(int, int)>{};
    for (final value in candidates) {
      if (_isInBounds(value) && seen.add(_doubleKey(value))) {
        yield Shrinkable.fromValue(value, shrink);
      }
    }
  }

  @override
  double generate(Random rand) {
    if (allowNan && rand.nextInt(100) < 3) {
      return double.nan;
    }
    if (allowInfinity) {
      final infRoll = rand.nextInt(100);
      if (infRoll < 3) {
        return double.infinity;
      }
      if (infRoll < 6) {
        return double.negativeInfinity;
      }
    }
    if (_allowsNegativeZero && rand.nextInt(100) < 3) {
      return -0.0;
    }

    if (min == max) {
      return _normalizeZero(min);
    }

    final roll = rand.nextInt(100);
    if (roll < 5) {
      return _normalizeZero(min);
    }
    if (roll < 10) {
      return _normalizeZero(max);
    }
    if (roll < 25) {
      final smallLo = math.max(min, -100.0);
      final smallHi = math.min(max, 100.0);
      if (smallLo <= smallHi) {
        return _sampleFiniteRange(rand, smallLo, smallHi);
      }
    }

    return _sampleFiniteRange(rand, min, max);
  }

  @override
  Iterable<double> shrink(double value) sync* {
    if (!_isInBounds(value)) {
      return;
    }

    final seen = <(int, int)>{_doubleKey(value)};
    bool shouldYield(double candidate) =>
        _isInBounds(candidate) && seen.add(_doubleKey(candidate));

    final target = _target;

    if (value.isNaN) {
      for (final candidate in <double>[
        target,
        if (allowInfinity) double.infinity,
        if (allowInfinity) double.negativeInfinity,
        min,
        max,
      ]) {
        if (shouldYield(candidate)) {
          yield candidate;
        }
      }
      return;
    }

    if (value.isInfinite) {
      for (final candidate in <double>[target, value.isNegative ? min : max]) {
        if (shouldYield(candidate)) {
          yield candidate;
        }
      }
      return;
    }

    if (value == 0.0 && value.isNegative) {
      if (shouldYield(0.0)) {
        yield 0.0;
      }
      return;
    }

    if (value == target) {
      return;
    }

    if (shouldYield(target)) {
      yield target;
    }

    final sign = value > target ? 1.0 : -1.0;
    final absDist = value > target
        ? (value * 0.5 - target * 0.5)
        : (target * 0.5 - value * 0.5);

    if (absDist > 0.5) {
      final unitStep = _normalizeZero(target + sign);
      if (shouldYield(unitStep)) {
        yield unitStep;
      }
    }
    if (absDist > 5.0) {
      final tenStep = _normalizeZero(target + sign * 10.0);
      if (tenStep != value && shouldYield(tenStep)) {
        yield tenStep;
      }
    }
    if (absDist > 50.0) {
      final hundredStep = _normalizeZero(target + sign * 100.0);
      if (hundredStep != value && shouldYield(hundredStep)) {
        yield hundredStep;
      }
    }

    final truncated = _normalizeZero(value.truncateToDouble());
    if ((truncated - target).abs() < (value - target).abs() &&
        shouldYield(truncated)) {
      yield truncated;
    }

    var halfDiff = value * 0.5 - target * 0.5;
    for (var step = 0; step < 24 && halfDiff.abs() >= 1e-6; step++) {
      final candidate = _normalizeZero(value - halfDiff);
      if (candidate == value) {
        break;
      }
      if (shouldYield(candidate)) {
        yield candidate;
      }
      halfDiff *= 0.5;
    }
  }
}

/// Returns a strategy generating `double` values within `[min, max]`,
/// optionally allowing `NaN`, infinities, and `-0.0`.
///
/// Throws an [ArgumentError] if [min] or [max] is non-finite or if [min] is
/// greater than [max].
TestStrategy<double> doubleStrategy({
  double min = -1000.0,
  double max = 1000.0,
  bool allowNan = false,
  bool allowInfinity = false,
  bool includeNegativeZero = true,
}) {
  if (min.isNaN || !min.isFinite) {
    throw ArgumentError.value(min, 'min', 'must be finite');
  }
  if (max.isNaN || !max.isFinite) {
    throw ArgumentError.value(max, 'max', 'must be finite');
  }
  if (min > max) {
    throw ArgumentError('min should not be greater than max');
  }

  return DoubleStrategy(
    min: min,
    max: max,
    allowNan: allowNan,
    allowInfinity: allowInfinity,
    includeNegativeZero: includeNegativeZero,
  );
}
