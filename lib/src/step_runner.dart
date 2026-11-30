/// Executes portable steps against a mounted Flutter app.
library;

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'steps.dart';

/// Callbacks and records owned by the current frame.
class StepSink {
  /// Creates a sink for a frame.
  const StepSink(
      {required this.records,
      required this.errors,
      required this.settle,
      this.capture});

  /// Captures a completed or failed step when requested.
  final Future<String?> Function(int index, Step step)? capture;

  /// Per-step manifest records.
  final List<Map<String, Object?>> records;

  /// Frame errors.
  final List<String> errors;

  /// Bounded settle supplied by the renderer.
  final Future<void> Function() settle;
}

Finder _finder(Target t) => switch (t.kind) {
      'text' => find.text(t.value!),
      'text_containing' => find.textContaining(t.value!),
      'key' => find.byKey(ValueKey<String>(t.value!)),
      'label' => find.bySemanticsLabel(t.value!),
      'tooltip' => find.byTooltip(t.value!),
      'type' =>
        find.byWidgetPredicate((w) => w.runtimeType.toString() == t.value),
      _ => throw StateError('${t.kind} is not a widget finder'),
    };

Finder _resolve(Target t) {
  final finder = _finder(t);
  final count = finder.evaluate().length;
  if (t.index < 0 || t.index >= count) {
    throw StateError('no widget with ${t.describe()} ($count found)');
  }
  return finder.at(t.index);
}

Offset _point(WidgetTester tester, Target t) {
  if (t.kind == 'at') return Offset(t.x!, t.y!);
  if (t.kind == 'fraction') {
    final size = tester.view.physicalSize / tester.view.devicePixelRatio;
    return Offset(t.x! * size.width, t.y! * size.height);
  }
  return tester.getCenter(_resolve(t));
}

/// Runs steps in order, stopping after the first error while recording skips.
Future<void> runSteps(
    WidgetTester tester, List<Step> steps, StepSink sink) async {
  final semantics = steps.any((s) => s.target?.kind == 'label')
      ? tester.ensureSemantics()
      : null;
  var failed = false;
  try {
    for (var i = 0; i < steps.length; i++) {
      final step = steps[i];
      final record = <String, Object?>{
        'index': i + 1,
        'step': step.toJson(),
        'status': failed ? 'skipped' : 'ok',
        'ms': 0
      };
      sink.records.add(record);
      if (failed) continue;
      final watch = Stopwatch()..start();
      try {
        switch (step.kind) {
          case 'tap':
            await tester.tapAt(_point(tester, step.target!));
          case 'long_press':
            await tester.longPressAt(_point(tester, step.target!));
          case 'drag':
            await tester.dragFrom(
                _point(tester, step.target!), Offset(step.dx, step.dy));
          case 'swipe':
            final size =
                tester.view.physicalSize / tester.view.devicePixelRatio;
            final delta = switch (step.text) {
              'left' => Offset(-size.width * .4, 0),
              'right' => Offset(size.width * .4, 0),
              'up' => Offset(0, -size.height * .4),
              'down' => Offset(0, size.height * .4),
              _ => throw StateError('unknown swipe direction ${step.text}'),
            };
            await tester.dragFrom(size.center(Offset.zero), delta);
          case 'back':
            final back = find.byTooltip('Back');
            if (back.evaluate().isNotEmpty) {
              await tester.pageBack();
            } else {
              final navigator =
                  tester.state<NavigatorState>(find.byType(Navigator).first);
              if (!navigator.canPop()) {
                throw StateError('root navigator cannot pop');
              }
              navigator.pop();
            }
          case 'capture':
            break;
          case 'enter_text':
            var finder = _resolve(step.target!);
            if (finder.evaluate().single.widget is! EditableText) {
              finder = find
                  .descendant(of: finder, matching: find.byType(EditableText))
                  .first;
            }
            await tester.tap(finder, warnIfMissed: false);
            await tester.enterText(finder, step.text!);
          case 'scroll_to':
            final target = step.target!;
            final finder = _finder(target);
            if (finder.evaluate().length > target.index) {
              await tester.ensureVisible(_resolve(target));
            } else {
              await tester.scrollUntilVisible(finder.at(target.index), 300,
                  scrollable: find.byType(Scrollable).first);
            }
          case 'scroll_by':
            final finder = step.target == null
                ? find.byType(Scrollable).first
                : _resolve(step.target!);
            await tester.drag(finder, Offset(-step.dx, -step.dy),
                warnIfMissed: false);
          case 'wait':
            if (step.milliseconds != null) {
              await tester.pump(Duration(milliseconds: step.milliseconds!));
            }
          default:
            throw StateError('${step.kind} execution is not available yet');
        }
        await sink.settle();
      } on Object catch (e) {
        final message = e is StateError ? e.message : '$e';
        final error =
            'step ${i + 1} (${step.describe()}): ${message.split('\n').first}';
        record['status'] = 'failed';
        record['error'] = error;
        sink.errors.add(error);
        failed = true;
      } finally {
        try {
          final file = await sink.capture?.call(i + 1, step);
          if (file != null) record['file'] = file;
        } on Object catch (e) {
          final error =
              'step ${i + 1} (${step.describe()}): capture failed: $e';
          record['status'] = 'failed';
          record['error'] = error;
          sink.errors.add(error);
          failed = true;
        }
        record['ms'] = watch.elapsedMilliseconds;
      }
    }
  } finally {
    semantics?.dispose();
  }
}
