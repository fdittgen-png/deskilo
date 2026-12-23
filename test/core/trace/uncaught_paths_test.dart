// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4416 -- the paths an error can take past every catch reach the trace: an
// error no zone handles arrives at PlatformDispatcher.onError (which is why
// start-up needs no runZonedGuarded), and a failure inside work run with
// tracedCompute is written to the main isolate's trace and rethrown.
import 'package:deskilo/core/trace/trace_hooks.dart';
import 'package:deskilo/core/trace/trace_logger.dart';
import 'package:deskilo/core/trace/trace_place.dart';
import 'package:deskilo/core/trace/traced_compute.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';

int _fails(int n) => throw StateError('the work failed on $n');

int _double(int n) => n * 2;

/// Installs the hooks on a new logger and gives back what was there before at the end of the test. The lines written to
/// the console and the errors handed on to the handler that stood before are kept.
({TraceLogger logger, List<String> console, List<FlutterErrorDetails> handedOn}) _install({required bool release}) {
  final onError = FlutterError.onError;
  final dispatcher = PlatformDispatcher.instance.onError;
  final pattern = TracePlace.pattern;
  addTearDown(() {
    FlutterError.onError = onError;
    PlatformDispatcher.instance.onError = dispatcher;
    TracePlace.pattern = pattern;
  });
  final installed = (logger: TraceLogger(), console: <String>[], handedOn: <FlutterErrorDetails>[]);
  FlutterError.onError = installed.handedOn.add;
  installGlobalTraceHooks(installed.logger, release: release, console: installed.console.add);
  return installed;
}

/// An error as the framework reports it.
FlutterErrorDetails _reported(String text, {bool silent = false}) => FlutterErrorDetails(
  exception: StateError(text),
  library: 'widgets library',
  context: ErrorDescription('building the row of a member'),
  silent: silent,
);

void main() {
  test('a framework error is kept with its library, what it was doing and the page', () {
    final hooks = _install(release: false);
    TracePlace.pattern = () => '/members/:id';
    final details = _reported('no size');

    FlutterError.onError!(details);

    final entry = hooks.logger.entries.single;
    expect(entry.area, 'flutter');
    expect(entry.message, contains('no size'));
    expect(entry.message, contains('widgets library'));
    expect(entry.message, contains('building the row of a member'));
    expect(entry.message, contains('/members/:id'));
    expect(entry.error, contains('no size'));
    expect(hooks.handedOn, [details], reason: 'the handler that stood before still runs');
    expect(hooks.console, isEmpty, reason: 'a debug build prints the error in full already');
  });

  test('a release build writes every error by its text to the console, not only the first', () {
    final hooks = _install(release: true);
    TracePlace.pattern = () => '/vat';

    FlutterError.onError!(_reported('the first'));
    FlutterError.onError!(_reported('the second, of ada@example.org'));
    FlutterError.onError!(_reported('an image did not load', silent: true));

    expect(hooks.console, hasLength(2), reason: 'a silent error stays silent');
    expect(hooks.console.first, contains('the first'));
    expect(hooks.console.last, contains('the second'));
    expect(hooks.console.last, contains('building the row of a member'));
    expect(hooks.console.last, contains('/vat'));
    expect(hooks.console.last, isNot(contains('ada@example.org')), reason: 'a console is read over the shoulder');
    expect(hooks.logger.entries, hasLength(3));
  });

  test('an error with no library, no context and no page is kept by its text', () {
    final hooks = _install(release: true);
    TracePlace.pattern = null;

    FlutterError.onError!(FlutterErrorDetails(exception: StateError('alone'), library: null));

    expect(hooks.logger.entries.single.message, 'Bad state: alone');
    expect(hooks.console, ['Bad state: alone']);
  });

  test('an error outside the framework is kept with its page; the platform prints it', () {
    final hooks = _install(release: true);
    TracePlace.pattern = () => '/reserve';

    final handled = PlatformDispatcher.instance.onError!(StateError('an unawaited future'), StackTrace.current);

    expect(handled, isFalse, reason: 'it goes on to the platform, which prints it');
    expect(hooks.logger.entries.single.message, 'Bad state: an unawaited future | on /reserve');
    expect(hooks.console, isEmpty);
  });

  test('an error no zone handles is traced by the platform hook, and '
      'keeps propagating', () {
    final onError = FlutterError.onError;
    final dispatcher = PlatformDispatcher.instance.onError;
    addTearDown(() {
      FlutterError.onError = onError;
      PlatformDispatcher.instance.onError = dispatcher;
    });
    final logger = TraceLogger();
    installGlobalTraceHooks(logger);

    final handled = PlatformDispatcher.instance.onError!(
      StateError('an unawaited future failed'),
      StackTrace.current,
    );

    expect(handled, isFalse, reason: 'the crash semantics stay as they were');
    final entry = logger.entries.single;
    expect(entry.area, 'platform');
    expect(entry.level, TraceLevel.error);
    expect(entry.error, contains('an unawaited future failed'));
  });

  test('a failure inside isolate work is traced once and rethrown', () async {
    final previous = TraceLogger.instance;
    final logger = TraceLogger();
    TraceLogger.instance = logger;
    addTearDown(() => TraceLogger.instance = previous);

    await expectLater(
      tracedCompute(_fails, 7, area: 'images', what: 'a test job'),
      throwsA(anything),
    );
    final entry = logger.entries.single;
    expect(entry.area, 'images');
    expect(entry.level, TraceLevel.error);
    expect(entry.message, contains('a test job failed'));
    expect(entry.error, contains('the work failed on 7'));
  });

  test('a job that succeeds answers its value and writes nothing', () async {
    final previous = TraceLogger.instance;
    final logger = TraceLogger();
    TraceLogger.instance = logger;
    addTearDown(() => TraceLogger.instance = previous);

    expect(await tracedCompute(_double, 21, area: 'images', what: 'x'), 42);
    expect(logger.entries, isEmpty);
  });
}
