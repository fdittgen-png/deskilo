// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A failure the app cannot explain names a number, and that number alone finds its line in the log: of the app, or of the
// server function that failed. What has a sentence of its own names none. Failures are made on purpose here.
import 'package:deskilo/core/codes/pg_code.dart';
import 'package:deskilo/core/data/app_failure_from.dart';
import 'package:deskilo/core/data/server_error.dart';
import 'package:deskilo/core/failure/problem_report.dart';
import 'package:deskilo/core/trace/guarded.dart';
import 'package:deskilo/core/trace/support_number.dart';
import 'package:deskilo/core/trace/trace_logger.dart';
import 'package:deskilo/core/ui/app_snack.dart';
import 'package:deskilo/core/ui/async_read_body.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:deskilo/l10n/app_localizations_en.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show FunctionException, PostgrestException;

const _request = '3f2a9c1e-5b6d-4e7f-8a90-b1c2d3e4f506';

/// A server function that failed and named its request, as the functions of this project answer.
FunctionException _functionFailed([Object? id = _request]) =>
    FunctionException(status: 500, details: {'error': 'internal_error', 'request_id': id});

/// The number of the newest failure in [logger].
String _number(TraceLogger logger) => logger.entries.map((e) => e.number).nonNulls.first;

/// A page with one button that runs [action] as every guarded action runs.
Widget _page(Future<void> Function() action) => MaterialApp(
  localizationsDelegates: AppLocalizations.localizationsDelegates,
  supportedLocales: AppLocalizations.supportedLocales,
  home: Scaffold(
    body: Builder(
      builder: (context) => TextButton(
        onPressed: () => runGuarded(context, domain: 'money', message: 'a fee was not saved', errorText: 'Not saved.', action: action),
        child: const Text('save'),
      ),
    ),
  ),
);

void main() {
  final l10n = AppLocalizationsEn();
  late TraceLogger logger;
  setUp(() => logger = TraceLogger.instance = TraceLogger(serverNumberOf: serverFailureNumber));

  testWidgets('an action that fails in the app names the number its line in the exported log is found by', (tester) async {
    await tester.pumpWidget(_page(() async => throw ArgumentError('dana@example.test')));
    await tester.tap(find.text('save'));
    await tester.pump();
    final number = _number(logger);
    expect(find.text('Not saved.'), findsOneWidget);
    expect(find.text(l10n.failureSupportNumber(number)), findsOneWidget);
    // written outside of the clock the test holds still
    final log = (await tester.runAsync(logger.exportContent))!;
    final found = log.split('\n').where((line) => line.contains(number)).toList();
    expect(found, hasLength(1));
    expect(found.single, allOf(contains('a fee was not saved'), isNot(contains('dana'))));
  });

  testWidgets('on a phone the number makes the message no taller, so it covers no button it did not cover before', (tester) async {
    tester.view
      ..physicalSize = const Size(390, 844)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(_page(() async {}));
    final page = tester.element(find.text('save'));
    Future<Size> sizeOf({String? detail}) async {
      AppSnack.error(page, 'The declaration could not be recorded. Try again.', replace: true, detail: detail);
      await tester.pumpAndSettle();
      return tester.getSize(find.descendant(of: find.byType(SnackBar), matching: find.byType(Material)).first);
    }

    final alone = await sizeOf();
    expect(await sizeOf(detail: l10n.failureSupportNumber('3f2a9c1e')), alone);
    expect(find.text(l10n.failureSupportNumber('3f2a9c1e')), findsOneWidget);
  });

  testWidgets('a server function that fails gives its own number, the beginning of the id in its log', (tester) async {
    await tester.pumpWidget(_page(() async => throw _functionFailed()));
    await tester.tap(find.text('save'));
    await tester.pump();
    expect(find.text(l10n.failureSupportNumber('3f2a9c1e')), findsOneWidget);
    expect(_number(logger), '3f2a9c1e');
  });

  testWidgets('a refusal that has its own sentence names no number', (tester) async {
    await tester.pumpWidget(
      _page(() async => throw const PostgrestException(message: 'no', code: PgCode.insufficientPrivilege)),
    );
    await tester.tap(find.text('save'));
    await tester.pump();
    expect(find.textContaining('Number for support'), findsNothing);
  });

  testWidgets('a log that cannot be written changes nothing of what the person is told', (tester) async {
    logger = TraceLogger.instance = TraceLogger(directoryProvider: () async => throw StateError('no room'));
    await tester.pumpWidget(_page(() async => throw ArgumentError('x')));
    await tester.tap(find.text('save'));
    await tester.pump();
    expect(find.text('Not saved.'), findsOneWidget);
    expect(find.text(l10n.failureSupportNumber(_number(logger))), findsOneWidget);
  });

  testWidgets('a read that failed for no known reason names it too', (tester) async {
    final error = ArgumentError('x');
    logger.error('provider', 'plans failed', error: error);
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(body: ReadFailureBanner(error: error, onRetry: () {})),
      ),
    );
    expect(find.textContaining(_number(logger)), findsOneWidget);
  });

  test('a form says the number of its own failure, and a sentence made later says none', () async {
    final said = await guardSave(
      domain: 'stock',
      message: 'a place was not saved',
      action: () async => throw ArgumentError('x'),
      problem: (_) => causeUnknown(l10n, 'Not saved.'),
    );
    expect(said, endsWith('${l10n.failureSupportNumber(_number(logger))}.'));
    expect(causeUnknown(l10n, 'Not saved.'), isNot(contains('Number for support')));
  });

  test('a failure keeps its number when it is converted or recorded again, and another gets another', () {
    final error = _functionFailed(null);
    logger
      ..warn('a', 'once', error: error)
      ..error('b', 'again', error: appFailureFrom(error))
      ..error('c', 'another', error: ArgumentError('x'));
    final [another, again, once] = [for (final e in logger.entries) e.number];
    expect(again, once);
    expect(another, isNot(once));
    expect(supportNumberOf(appFailureFrom(error)), once);
  });

  test('the same fault within the hour keeps its number, so the one report that is sent is found by it', () {
    final stack = StackTrace.current;
    for (var i = 0; i < 2; i++) {
      logger.log(TraceLevel.error, 'form', 'try $i', error: StateError('try $i'), stackTrace: stack);
    }
    logger.log(TraceLevel.error, 'another form', 'failed', error: StateError('x'), stackTrace: stack);
    final [other, second, first] = [for (final e in logger.entries) e.number];
    expect(second, first);
    expect(other, isNot(first));
  });

  test('only the id of a request is taken from an answer, and a line that is no failure has no number', () {
    for (final id in ['Dana Example', 'DANA-1', 7, null]) {
      expect(serverFailureNumber(_functionFailed(id)), isNull);
    }
    logger.log(TraceLevel.info, 'money', 'done');
    expect(logger.entries.first.number, isNull);
    expect(giveSupportNumber('a bare sentence'), isNull);
  });
}
