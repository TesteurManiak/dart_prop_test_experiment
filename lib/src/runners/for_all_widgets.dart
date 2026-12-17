import 'dart:async';
import 'dart:math' show Random;

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import '../generators/strategy.dart';
import 'for_all.dart';

enum _WidgetPumpMode { none, singleFrame, settle }

/// Controls how [forAllWidgets] pumps frames after each candidate or cleanup.
class const WidgetPumpStrategy._(
  final _WidgetPumpMode _mode,
  final Duration? _duration,
  final Duration _step,
  final Duration _timeout,
) {
  /// Skips automatic pumping.
  const new none()
    : this._(
        _WidgetPumpMode.none,
        null,
        const Duration(milliseconds: 100),
        const Duration(seconds: 2),
      );

  /// Pumps a single frame with an optional [duration], safe for infinite animations.
  const new singleFrame([Duration? duration])
    : this._(
        _WidgetPumpMode.singleFrame,
        duration,
        const Duration(milliseconds: 100),
        const Duration(seconds: 2),
      );

  /// Repeatedly pumps [step] frames until settled or [timeout] expires.
  const new settle({
    Duration step = const Duration(milliseconds: 100),
    Duration timeout = const Duration(seconds: 2),
  }) : this._(_WidgetPumpMode.settle, null, step, timeout);

  /// Executes this pump strategy against [tester].
  Future<void> pump(WidgetTester tester) async {
    switch (_mode) {
      case _WidgetPumpMode.none:
        return;
      case _WidgetPumpMode.singleFrame:
        await tester.pump(_duration);
      case _WidgetPumpMode.settle:
        await tester.pumpAndSettle(
          _step,
          EnginePhase.sendSemanticsUpdate,
          _timeout,
        );
    }
  }
}

/// Runs a property-based widget test using [tester], [strategy], and [cb].
///
/// Delegates iteration, shrinking, budgets, and seed management to [forAll],
/// while adding Flutter-specific per-candidate isolation:
/// - When [failOnFlutterError] is `true`, [FlutterError.onError] and
///   [WidgetTester.takeException] are captured per candidate so framework or
///   layout errors (such as `RenderFlex` overflows) trigger shrinking without
///   tripping `TestWidgetsFlutterBinding`'s post-test multiple-exception check.
/// - When [resetWidgetTree] is `true`, the widget tree is unmounted after each
///   candidate and [cleanupPump] is executed so stateful widgets dispose
///   controllers, focus nodes, and internal state cleanly between runs.
Future<void> forAllWidgets<T>(
  WidgetTester tester,
  TestStrategy<T> strategy,
  FutureOr<void> Function(WidgetTester tester, T value) cb, {
  int iterations = 50,
  int maxShrinks = 100,
  int maxShrinkEvaluations = 300,
  Duration? shrinkTimeout,
  bool includeEdgeCases = true,
  Random? rand,
  int? seed,
  bool failOnFlutterError = true,
  bool resetWidgetTree = true,
  WidgetPumpStrategy postCandidatePump = const WidgetPumpStrategy.none(),
  WidgetPumpStrategy cleanupPump = const WidgetPumpStrategy.singleFrame(),
}) {
  return forAll<T>(
    strategy,
    (value) async {
      final previousOnError = FlutterError.onError;
      final capturedErrors = <FlutterErrorDetails>[];
      if (failOnFlutterError) {
        FlutterError.onError = capturedErrors.add;
      }

      Object? callbackError;
      StackTrace? callbackStackTrace;
      Object? pendingException;

      try {
        await cb(tester, value);
        await postCandidatePump.pump(tester);
      } catch (error, stackTrace) {
        callbackError = error;
        callbackStackTrace = stackTrace;
      } finally {
        try {
          if (resetWidgetTree) {
            await tester.pumpWidget(SizedBox.shrink(key: UniqueKey()));
            await cleanupPump.pump(tester);
          }
          if (failOnFlutterError) {
            pendingException = tester.takeException();
          }
        } catch (cleanupError, cleanupStackTrace) {
          callbackError ??= cleanupError;
          callbackStackTrace ??= cleanupStackTrace;
        } finally {
          FlutterError.onError = previousOnError;
        }
      }

      if (callbackError != null) {
        Error.throwWithStackTrace(callbackError, callbackStackTrace!);
      }

      if (failOnFlutterError) {
        if (capturedErrors.isNotEmpty) {
          final firstError = capturedErrors.first;
          Error.throwWithStackTrace(
            firstError.exception,
            firstError.stack ?? StackTrace.current,
          );
        }
        final pending = pendingException;
        if (pending != null) {
          throw pending;
        }
      }
    },
    iterations: iterations,
    maxShrinks: maxShrinks,
    maxShrinkEvaluations: maxShrinkEvaluations,
    shrinkTimeout: shrinkTimeout,
    includeEdgeCases: includeEdgeCases,
    rand: rand,
    seed: seed,
  );
}
