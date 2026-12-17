import 'dart:async';
import 'dart:math' show Random;

abstract class const TestStrategy<T>() {
  T generate(Random rand);

  FutureOr<T> setUp(T value) => value;
  FutureOr<void> tearDown(T value) async {}

  String describeValue(T value) => value.toString().replaceFirst('$T', '');
}
