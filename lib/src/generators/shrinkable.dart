/// A lazy rose-tree node pairing a generated [value] with its lazy [shrinks].
///
/// Enables shrink-preserving strategy combinators such as [map] and [filter]
/// without requiring an inverse function for transformed domain types.
class Shrinkable<T>(
  final T value, [
  final Iterable<Shrinkable<T>> Function() _shrinks = _emptyShrinks,
]) {
  static Iterable<Never> _emptyShrinks() => const [];

  /// Wraps [value] and a value-based [shrink] function into a lazy rose tree.
  factory fromValue(T value, Iterable<T> Function(T value) shrink) =>
      Shrinkable<T>(
        value,
        () => shrink(value).map((s) => Shrinkable<T>.fromValue(s, shrink)),
      );

  /// Lazy sequence of strictly simpler candidate [Shrinkable] nodes.
  Iterable<Shrinkable<T>> get shrinks => _shrinks();

  /// Transforms [value] and all descendant shrinks using [transform].
  Shrinkable<R> map<R>(R Function(T value) transform) => Shrinkable<R>(
    transform(value),
    () => shrinks.map((child) => child.map(transform)),
  );

  /// Filters this tree to nodes satisfying [predicate].
  ///
  /// Returns `null` if the root [value] does not satisfy [predicate]. When a
  /// child fails [predicate] and [depthRemaining] > 1, its descendants are
  /// searched up to [maxSkipDepth] levels so shrinking can bridge over invalid
  /// intermediate values.
  Shrinkable<T>? filter(
    bool Function(T value) predicate, {
    int maxSkipDepth = 3,
  }) {
    if (maxSkipDepth < 1) {
      throw ArgumentError.value(maxSkipDepth, 'maxSkipDepth', 'must be >= 1');
    }
    if (!predicate(value)) {
      return null;
    }

    Iterable<Shrinkable<T>> filterChildren(
      T parentValue,
      Iterable<Shrinkable<T>> children,
    ) sync* {
      final seen = <T>{parentValue};

      Iterable<Shrinkable<T>> visit(
        Iterable<Shrinkable<T>> nodes,
        int depthRemaining,
      ) sync* {
        for (final child in nodes) {
          if (predicate(child.value)) {
            if (seen.add(child.value)) {
              yield Shrinkable<T>(
                child.value,
                () => filterChildren(child.value, child.shrinks),
              );
            }
          } else if (depthRemaining > 1) {
            yield* visit(child.shrinks, depthRemaining - 1);
          }
        }
      }

      yield* visit(children, maxSkipDepth);
    }

    return Shrinkable<T>(value, () => filterChildren(value, shrinks));
  }
}
