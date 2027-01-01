// SPDX-License-Identifier: AGPL-3.0-or-later
//
// An error report says which reading failed, by the name the program gives it
// and by nothing else; and a refusal the app expects is no error report.
import 'dart:convert';

import 'package:deskilo/core/codes/dk_code.dart';
import 'package:deskilo/core/codes/pg_code.dart';
import 'package:deskilo/core/failure/app_failure.dart';
import 'package:deskilo/core/trace/trace_hooks.dart';
import 'package:deskilo/core/trace/trace_logger.dart';
import 'package:deskilo/core/trace/trace_provider_observer.dart';
import 'package:deskilo/core/trace/trace_report.dart';
import 'package:deskilo/core/trace/trace_reporter.dart';
import 'package:deskilo/core/trace/traced.dart';
import 'package:deskilo/features/reservations/data/reservation_refusal_boundary.dart';
import 'package:deskilo/features/reservations/domain/reservation_refusal.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

/// A reading with an argument, as the generated providers have one.
final _statement = FutureProvider.family<int, String>(
  (ref, member) async => throw StateError('no statement for $member'),
  name: 'memberStatementProvider',
);

/// A reading the program gave no name.
final _nameless = FutureProvider<int>((ref) async => throw StateError('boom'));

/// A refusal code of a later version, which this app has no constant for.
const _laterCode = 'DK999';

/// Takes every report and answers that it is stored.
class _Sink implements TraceReportSink {
  final sent = <TraceReport>[];

  @override
  Future<TraceReportAnswer> submit(TraceReport report) async {
    sent.add(report);
    return TraceReportAnswer.stored;
  }
}

/// [entry] as a report of the web app.
TraceReport? _report(TraceEntry entry, {int maxBytes = 16384}) => traceReportOf(
  entry,
  deviceId: 'device-0123456789',
  appVersion: '3.0.0',
  schemaVersion: 1432,
  platform: 'web',
  maxBytes: maxBytes,
);

/// An error with [source] as its name.
TraceEntry _named(String? source, {String? stack}) => TraceEntry(
  ts: DateTime.utc(2026, 12, 26),
  level: TraceLevel.error,
  area: 'provider',
  message: 'failed',
  errorType: 'minified:ci',
  source: source,
  stack: stack,
);

/// The report of an error recorded with [number].
TraceReport _numbered(String? number) => traceReportOf(
  TraceEntry(ts: DateTime.utc(2027), level: TraceLevel.error, area: 'form', message: 'failed', errorType: 'StateError', number: number),
  deviceId: 'device-0123456789',
  appVersion: '3.0.0',
  schemaVersion: 1,
  platform: 'web',
  maxBytes: 16384,
)!;

void main() {
  test('a report carries the number the person was shown, and a word of another shape is left out', () {
    expect(_numbered('k7m2p9xa').number, 'k7m2p9xa');
    expect(_numbered('ada@example.test').number, isNull);
    expect(_numbered(null).number, isNull);
  });

  late TraceLogger trace;
  late _Sink sink;
  late TraceReporter reporter;

  setUp(() {
    trace = TraceLogger(errorCodeOf: traceErrorCode);
    final previous = TraceLogger.instance;
    TraceLogger.instance = trace;
    addTearDown(() => TraceLogger.instance = previous);
    sink = _Sink();
    reporter = TraceReporter(
      entries: trace.added,
      report: (e) async => _report(e),
      sink: sink,
      perHour: () => 100,
      now: () => DateTime.utc(2026, 12, 26, 10),
      warn: (_, [_, _]) {},
    );
    addTearDown(reporter.dispose);
  });

  /// Lets the reporter take and send what was recorded.
  Future<void> settle() async {
    await Future<void>.delayed(Duration.zero);
    await reporter.idle;
  }

  group('the name', () {
    test('a reading that failed is named, without its argument', () async {
      final c = ProviderContainer(
        observers: const [TraceProviderObserver()],
        retry: (_, _) => null,
      );
      addTearDown(c.dispose);
      await expectLater(
        c.read(_statement('ada@example.test').future),
        throwsStateError,
      );
      await settle();
      final report = sink.sent.single;
      expect(report.source, 'memberStatementProvider');
      expect(
        '${report.source}${report.failureType}${report.failureCode}',
        isNot(contains('ada')),
      );
    });

    test('a reading without a name stays without one', () async {
      final c = ProviderContainer(
        observers: const [TraceProviderObserver()],
        retry: (_, _) => null,
      );
      addTearDown(c.dispose);
      await expectLater(c.read(_nameless.future), throwsStateError);
      await settle();
      expect(sink.sent.single.source, isNull);
    });

    test('a traced call hands over its name, never its phrase', () async {
      Future<int> fails() async => throw StateError('boom');
      await expectLater(
        traced('money', 'member ledger', fails, source: 'memberLedgerProvider'),
        throwsStateError,
      );
      await expectLater(
        traced('messaging', 'participants', fails),
        throwsStateError,
      );
      await settle();
      expect(sink.sent.map((r) => r.source), ['memberLedgerProvider', null]);
    });

    test('a text that is no name is left out, and the report still goes', () {
      for (final text in [
        'ada@example.test',
        'member statement',
        '00000000-0000-4000-8000-000000000001',
        'statement(1)',
        'reading\n',
        '',
        'a' * 81,
      ]) {
        final report = _report(_named(text));
        expect(report, isNotNull, reason: text);
        expect(report!.source, isNull, reason: text);
      }
      for (final name in ['my_statement_v2', 'money.sweep', 'a' * 80]) {
        expect(_report(_named(name))!.source, name);
      }
    });

    test('the name counts for the size of the report', () {
      final r = _report(_named('a' * 80, stack: 'x' * 5000), maxBytes: 1024)!;
      final sent = '${r.appVersion}${r.platform}${r.failureType}${r.source}${r.stack}';
      expect(utf8.encode(sent).length, lessThanOrEqualTo(1024));
      expect(r.stack, isNotEmpty);
    });
  });

  group('a refusal', () {
    /// What the booking boundary makes of a server's answer.
    Future<Object> booking(String code, String message) async {
      try {
        await asReservationRefusal<void>(
          () async => throw PostgrestException(message: message, code: code),
        );
      } on Object catch (e) {
        return e;
      }
      throw StateError('not refused');
    }

    test('the app expects stays on the device', () async {
      final expected = <Object>[
        const Refusal(code: DkCode.dkl04, message: 'closed'),
        const PostgrestException(message: 'closed', code: DkCode.dkl04),
        const ReservationRefused(ReservationRefusal.coded(DkCode.dkk26)),
        await booking(DkCode.dkk01, 'too short'),
        await booking(DkCode.dkn01, 'not allowed to make reservations'),
        await booking(
          PgCode.exclusionViolation,
          'that space is already reserved in that period',
        ),
      ];
      for (final (i, error) in expected.indexed) {
        trace.error('area$i', 'refused', error: error);
      }
      await settle();
      expect(sink.sent.map((r) => '${r.failureType} ${r.failureCode}'), isEmpty);
      expect(trace.entries, hasLength(expected.length));
    });

    test('nobody expects is reported', () async {
      final faults = <Object>[
        const Refusal(code: _laterCode, message: 'a code of a later version'),
        const Refusal(code: PgCode.raiseException, message: 'no code of its own'),
        const PostgrestException(
          message: 'permission denied for table members',
          code: PgCode.insufficientPrivilege,
        ),
        const Refusal(message: 'raised in the app'),
        await booking(PgCode.insufficientPrivilege, 'not allowed to make reservations'),
        await booking(PgCode.raiseException, 'something new'),
        await booking(PgCode.exclusionViolation, 'another constraint'),
      ];
      for (final (i, error) in faults.indexed) {
        trace.error('area$i', 'refused', error: error);
      }
      await settle();
      expect(sink.sent.map((r) => r.failureCode), [
        _laterCode,
        PgCode.raiseException,
        PgCode.insufficientPrivilege,
        null,
        PgCode.insufficientPrivilege,
        PgCode.raiseException,
        PgCode.exclusionViolation,
      ]);
    });
  });

  test('a single lost connection is not reported, a run of them is', () async {
    const lost = PostgrestException(message: 'gone', code: '08006');
    trace.error('money', 'failed', error: lost);
    await settle();
    expect(sink.sent, isEmpty);
    for (var i = 0; i < 4; i++) {
      trace.error('money', 'failed', error: lost);
    }
    await settle();
    expect(sink.sent, hasLength(1));
  });
}
