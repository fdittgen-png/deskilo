// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4413 -- what was caught becomes one of four failures, and a command one of three outcomes.
import 'dart:async';
import 'dart:io';

import 'package:deskilo/core/cache/read_failure.dart';
import 'package:deskilo/core/codes/dk_code.dart';
import 'package:deskilo/core/codes/pg_code.dart';
import 'package:deskilo/core/data/app_failure_from.dart';
import 'package:deskilo/core/data/server_error.dart' show serverErrorCode;
import 'package:deskilo/core/failure/app_failure.dart';
import 'package:deskilo/core/trace/trace_logger.dart';
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show JsonShapeException;
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show AuthRetryableFetchException, PostgrestException;

void main() {
  test('a server refusal keeps its code, sentence and details', () {
    final f = appFailureFrom(const PostgrestException(message: 'not an open draft', code: DkCode.dkl04, details: 'r-1'));
    expect(f, isA<Refusal>().having((r) => r.code, 'code', DkCode.dkl04).having((r) => r.details, 'details', 'r-1'));
  });

  test('a gateway status is a transport failure: the commit is unknown', () {
    final f = appFailureFrom(const PostgrestException(message: 'Bad gateway', code: '502'));
    expect(f, isA<TransportFailure>().having((t) => t.status, 'status', 502));
  });

  test('a local StateError is a refusal raised before anything was sent', () {
    expect(appFailureFrom(StateError('nothing to pay')), isA<Refusal>().having((r) => r.code, 'code', isNull));
  });

  test('a lost socket, a timeout and an auth fetch that did not answer are transport failures', () {
    expect(appFailureFrom(const SocketException('down')), isA<TransportFailure>());
    expect(appFailureFrom(TimeoutException('slow')), isA<TransportFailure>());
    expect(appFailureFrom(AuthRetryableFetchException(message: 'offline')), isA<TransportFailure>());
  });

  test('an unreadable answer and a defect are told apart', () {
    expect(appFailureFrom(const FormatException('bad json')), isA<Unreadable>());
    expect(appFailureFrom(ArgumentError('bug')), isA<Defect>());
    const done = Refusal(code: 'X');
    expect(identical(appFailureFrom(done), done), isTrue, reason: 'a converted failure passes through');
  });

  test('a row of the wrong shape and a cached read that did not parse are unreadable, never a defect', () {
    const shape = JsonShapeException('invoices', 'total', 'num', 'String');
    expect(appFailureFrom(shape), isA<Unreadable>().having((u) => u.cause, 'cause', same(shape)));
    expect(appFailureFrom(const CachedReadInvalid('vat-rates', shape)), isA<Unreadable>());
  });

  test('a command keeps the stack of what it caught, on a refusal and on a failure', () async {
    Never deep() => throw const PostgrestException(message: 'no', code: DkCode.dkc07);
    final refused = await runCommand<int>(() async => deep());
    expect((refused as CommandRefused<int>).stack.toString(), contains('deep'));
    final lost = await runCommand<int>(() async => throw const SocketException('down'));
    expect((lost as CommandUnreached<int>).stack, isNotNull);
  });

  test('an unreadable answer or a defect is traced as an error; a refusal or a lost connection as a warning', () async {
    final levels = <String, TraceLevel>{};
    final sub = TraceLogger.instance.added.listen((e) => levels[e.message.split(':').first] = e.level);
    await runCommand<int>(() async => throw const JsonShapeException('t', 'k', 'int', 'null'), what: 'unreadable');
    await runCommand<int>(() async => throw ArgumentError('bug'), what: 'defect');
    await runCommand<int>(() async => throw const PostgrestException(message: 'no', code: DkCode.dkc07), what: 'refused');
    await runCommand<int>(() async => throw const SocketException('down'), what: 'lost');
    await Future<void>.delayed(Duration.zero);
    await sub.cancel();
    expect(levels, {
      'unreadable': TraceLevel.error,
      'defect': TraceLevel.error,
      'refused': TraceLevel.warn,
      'lost': TraceLevel.warn,
    });
  });

  // every code of the two groups by name, not read from the set under test
  for (final code in const [
    PgCode.queryCanceled,
    PgCode.tooManyConnections,
    PgCode.pgrstNoConnection,
    PgCode.pgrstInternalConnection,
    PgCode.pgrstSchemaCacheConnection,
    PgCode.pgrstPoolTimeout,
  ]) {
    test('$code: the server stopped and undid everything, a transport failure that says so', () async {
      final f = appFailureFrom(PostgrestException(message: 'stopped', code: code, details: 'connection refused'));
      expect(
        f,
        isA<TransportFailure>()
            .having((t) => t.code, 'code', code)
            .having((t) => t.nothingDone, 'nothing done', isTrue)
            .having((t) => t.status, 'status', isNull),
      );
      expect(serverErrorCode(f), code, reason: 'the converted failure still names its code');
      final out = await runCommand<int>(() async => throw PostgrestException(message: 'stopped', code: code));
      expect(out, isA<CommandUnreached<int>>().having((u) => u.nothingDone, 'nothing done', isTrue));
      final look = lookUnreached<int>(PostgrestException(message: 'stopped', code: code));
      expect(look.nothingDone, isFalse, reason: 'a look that was stopped says nothing about the write it looked for');
      expect(look.failure, isA<TransportFailure>().having((t) => t.code, 'code', code));
    });
  }

  for (final code in const [
    PgCode.adminShutdown,
    PgCode.crashShutdown,
    PgCode.cannotConnectNow,
    '08000',
    '08003',
    '08006',
    '08001',
    '08004',
    '08007',
  ]) {
    test('$code: the connection broke, a transport failure whose outcome is unknown', () async {
      final f = appFailureFrom(PostgrestException(message: 'gone', code: code));
      expect(
        f,
        isA<TransportFailure>()
            .having((t) => t.code, 'code', code)
            .having((t) => t.nothingDone, 'nothing done', isFalse),
      );
      final out = await runCommand<int>(() async => throw PostgrestException(message: 'gone', code: code));
      expect(out, isA<CommandUnreached<int>>().having((u) => u.nothingDone, 'nothing done', isFalse));
    });
  }

  test('a code that only resembles the two groups stays the refusal it is; no other failure says nothing was done', () {
    for (final code in const [
      '57000',
      PgCode.objectNotInPrerequisiteState,
      PgCode.uniqueViolation,
      PgCode.featureNotSupported,
      '080060',
      '08',
    ]) {
      expect(appFailureFrom(PostgrestException(message: 'no', code: code)), isA<Refusal>(), reason: code);
    }
    for (final e in const [PostgrestException(message: 'Bad gateway', code: '502'), SocketException('down')]) {
      expect(CommandUnreached<int>(appFailureFrom(e)).nothingDone, isFalse, reason: '$e');
    }
    expect(const CommandUnreached<int>(Defect('bug')).nothingDone, isFalse);
  });

  test('a stopped attempt after an answer that did not come leaves the request unknown', () {
    const stopped = PostgrestException(message: 'stopped', code: PgCode.queryCanceled);
    expect(staysUnknown(stopped, earlier: true), isTrue);
    expect(staysUnknown(stopped, earlier: false), isFalse, reason: 'the only attempt was undone');
    expect(
      afterUnknown(stopped, earlier: true),
      isA<TransportFailure>()
          .having((t) => t.nothingDone, 'nothing done', isFalse)
          .having((t) => t.code, 'code', PgCode.queryCanceled)
          .having((t) => t.cause, 'cause', stopped),
    );
    expect(afterUnknown(stopped, earlier: false), same(stopped));
    // converted already, as an outcome carries it
    expect(staysUnknown(appFailureFrom(stopped), earlier: true), isTrue);
    for (final e in const [
      PostgrestException(message: 'no', code: DkCode.dkc07),
      PostgrestException(message: 'gone', code: PgCode.adminShutdown),
      SocketException('down'),
    ]) {
      expect(afterUnknown(e, earlier: true), same(e), reason: 'a definite answer settles it, no answer changes nothing');
    }
  });

  test('a command answers done, refused or unreached', () async {
    expect(await runCommand(() async => 7), isA<CommandDone<int>>().having((d) => d.value, 'value', 7));
    expect(
      await runCommand<int>(() async => throw const PostgrestException(message: 'no', code: DkCode.dkc07)),
      isA<CommandRefused<int>>().having((r) => r.refusal.code, 'code', DkCode.dkc07),
    );
    expect(
      await runCommand<int>(() async => throw const SocketException('down')),
      isA<CommandUnreached<int>>().having((u) => u.failure, 'failure', isA<TransportFailure>()),
    );
  });
}
