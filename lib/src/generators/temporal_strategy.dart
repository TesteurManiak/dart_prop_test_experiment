import 'dart:math' show Random;

import 'int_strategy.dart' show IntStrategy;
import 'shrinkable.dart';
import 'strategy.dart';

/// A [TestStrategy] that generates [Duration] values within `[min, max]`.
///
/// Delegates sampling and shrinking to [IntStrategy] over microsecond counts,
/// shrinking toward [Duration.zero] or the nearest bound.
class const DurationStrategy({
  /// The inclusive lower bound for generated durations.
  final Duration min = const Duration(days: -365),

  /// The inclusive upper bound for generated durations.
  final Duration max = const Duration(days: 365),
}) extends TestStrategy<Duration> {
  this : assert(min <= max, 'min should not be greater than max');

  IntStrategy get _microStrategy =>
      IntStrategy(min: min.inMicroseconds, max: max.inMicroseconds);

  @override
  Iterable<Shrinkable<Duration>> get edgeCases => _microStrategy.edgeCases.map(
    (node) => node.map((us) => Duration(microseconds: us)),
  );

  @override
  Duration generate(Random rand) =>
      Duration(microseconds: _microStrategy.generate(rand));

  @override
  Shrinkable<Duration> generateShrinkable(Random rand) => _microStrategy
      .generateShrinkable(rand)
      .map((us) => Duration(microseconds: us));

  @override
  Iterable<Duration> shrink(Duration value) {
    if (value < min || value > max) {
      return const [];
    }
    return _microStrategy
        .shrink(value.inMicroseconds)
        .map((us) => Duration(microseconds: us));
  }
}

/// Returns a strategy generating [Duration] values within `[min, max]`.
///
/// Throws an [ArgumentError] if [min] is greater than [max].
TestStrategy<Duration> durationStrategy({
  Duration min = const Duration(days: -365),
  Duration max = const Duration(days: 365),
}) {
  if (min > max) {
    throw ArgumentError('min should not be greater than max');
  }
  return DurationStrategy(min: min, max: max);
}

/// A [TestStrategy] that generates [DateTime] values between
/// [minMicrosecondsSinceEpoch] and [maxMicrosecondsSinceEpoch].
///
/// Delegates sampling and shrinking to [IntStrategy] over microseconds since
/// Unix epoch, shrinking toward `1970-01-01T00:00:00Z` or the nearest bound.
class const DateTimeStrategy({
  /// The inclusive lower bound in microseconds since the Unix epoch.
  final int minMicrosecondsSinceEpoch = _defaultMinMicros,

  /// The inclusive upper bound in microseconds since the Unix epoch.
  final int maxMicrosecondsSinceEpoch = _defaultMaxMicros,

  /// Whether generated [DateTime] values are created in UTC (`true`) or local
  /// time (`false`).
  final bool isUtc = true,
}) extends TestStrategy<DateTime> {
  this
    : assert(
        minMicrosecondsSinceEpoch <= maxMicrosecondsSinceEpoch,
        'minMicrosecondsSinceEpoch should not be greater than '
        'maxMicrosecondsSinceEpoch',
      );

  static const int _defaultMinMicros = 0; // 1970-01-01T00:00:00Z
  static const int _defaultMaxMicros = 4102444800000000; // 2100-01-01T00:00:00Z

  IntStrategy get _microStrategy => IntStrategy(
    min: minMicrosecondsSinceEpoch,
    max: maxMicrosecondsSinceEpoch,
  );

  DateTime _fromMicros(int us) =>
      DateTime.fromMicrosecondsSinceEpoch(us, isUtc: isUtc);

  @override
  Iterable<Shrinkable<DateTime>> get edgeCases =>
      _microStrategy.edgeCases.map((node) => node.map(_fromMicros));

  @override
  DateTime generate(Random rand) => _fromMicros(_microStrategy.generate(rand));

  @override
  Shrinkable<DateTime> generateShrinkable(Random rand) =>
      _microStrategy.generateShrinkable(rand).map(_fromMicros);

  @override
  Iterable<DateTime> shrink(DateTime value) {
    final us = value.microsecondsSinceEpoch;
    if (us < minMicrosecondsSinceEpoch || us > maxMicrosecondsSinceEpoch) {
      return const [];
    }
    return _microStrategy.shrink(us).map(_fromMicros);
  }

  @override
  String describeValue(DateTime value) => value.toIso8601String();
}

/// Returns a strategy generating [DateTime] values within `[min, max]`.
///
/// Defaults to `[1970-01-01T00:00:00Z, 2100-01-01T00:00:00Z]`. Throws an
/// [ArgumentError] if [min] is after [max].
TestStrategy<DateTime> dateTimeStrategy({
  DateTime? min,
  DateTime? max,
  bool isUtc = true,
}) {
  final minMicros =
      min?.microsecondsSinceEpoch ?? DateTimeStrategy._defaultMinMicros;
  final maxMicros =
      max?.microsecondsSinceEpoch ?? DateTimeStrategy._defaultMaxMicros;
  if (minMicros > maxMicros) {
    throw ArgumentError('min should not be greater than max');
  }
  return DateTimeStrategy(
    minMicrosecondsSinceEpoch: minMicros,
    maxMicrosecondsSinceEpoch: maxMicros,
    isUtc: isUtc,
  );
}
