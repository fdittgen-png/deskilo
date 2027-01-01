// SPDX-License-Identifier: AGPL-3.0-or-later
//
// An error report reaches an installation with and without the update that
// keeps the name of what failed.
import 'dart:convert';

import 'package:deskilo/core/codes/dk_code.dart';
import 'package:deskilo/core/codes/pg_code.dart';
import 'package:deskilo/core/data/supabase_trace_report_sink.dart';
import 'package:deskilo/core/trace/trace_report.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// One installation: knows the name or not, or refuses with [refusal].
class _Host {
  _Host({required this.knowsName, this.knowsNumber = false, this.refusal});

  final bool knowsName, knowsNumber;
  final String? refusal;

  /// The arguments of every call that arrived.
  final calls = <Map<String, Object?>>[];

  late final SupabaseClient client = SupabaseClient(
    'https://desk.example',
    'sb_publishable_test',
    httpClient: MockClient((r) async {
      final body = (jsonDecode(r.body) as Map).cast<String, Object?>();
      calls.add(body);
      final code =
          (!knowsName && body.containsKey('p_source')) || (!knowsNumber && body.containsKey('p_number'))
          ? PgCode.pgrstFunctionNotFound
          : refusal;
      return http.Response(
        jsonEncode(code == null ? 'stored' : {'code': code, 'message': 'no'}),
        code == null ? 200 : 404,
        headers: {'content-type': 'application/json'},
        request: r,
      );
    }),
    authOptions: const AuthClientOptions(autoRefreshToken: false),
  );
}

/// A report named [source], with the [number] the person was shown.
TraceReport _report(String? source, {String? number}) => TraceReport(
  number: number,
  deviceId: 'device-0123456789',
  appVersion: '3.0.0',
  schemaVersion: 1432,
  platform: 'web',
  failureType: 'provider/minified:ci',
  failureCode: null,
  source: source,
  stack: '#0 main',
);

void main() {
  test('the name goes with the report', () async {
    final host = _Host(knowsName: true);
    final sink = SupabaseTraceReportSink(host.client);
    expect(
      await sink.submit(_report('myLedgerProvider')),
      TraceReportAnswer.stored,
    );
    expect(host.calls.single['p_source'], 'myLedgerProvider');
  });

  test('an installation without the update gets the report without the name, and is asked once', () async {
    final host = _Host(knowsName: false);
    final sink = SupabaseTraceReportSink(host.client);
    for (final name in ['myLedgerProvider', 'myStatementProvider']) {
      expect(await sink.submit(_report(name)), TraceReportAnswer.stored);
    }
    expect(host.calls.map((c) => c['p_source']), [
      'myLedgerProvider',
      null,
      null,
    ]);
    // The call of the last release, to the letter: no argument it does not know.
    expect(host.calls.last.keys, {
      'p_device_id',
      'p_app_version',
      'p_schema_version',
      'p_platform',
      'p_failure_type',
      'p_failure_code',
      'p_stack',
    });
  });

  test('the number goes with the report, with or without a name', () async {
    final host = _Host(knowsName: true, knowsNumber: true);
    final sink = SupabaseTraceReportSink(host.client);
    await sink.submit(_report('myLedgerProvider', number: 'k7m2p9xa'));
    await sink.submit(_report(null, number: '3f2504e0'));
    expect(host.calls.map((c) => (c['p_source'], c['p_number'])), [('myLedgerProvider', 'k7m2p9xa'), (null, '3f2504e0')]);
  });

  test('an installation that knows names and no numbers keeps the name, and is asked once', () async {
    final host = _Host(knowsName: true);
    final sink = SupabaseTraceReportSink(host.client);
    for (final number in ['k7m2p9xa', '3f2504e0']) {
      expect(await sink.submit(_report('myLedgerProvider', number: number)), TraceReportAnswer.stored);
    }
    expect(host.calls.map((c) => c['p_number']), ['k7m2p9xa', null, null]);
    expect(host.calls.map((c) => c['p_source']), everyElement('myLedgerProvider'));
  });

  test('an installation that knows neither still gets the report', () async {
    final host = _Host(knowsName: false);
    final sink = SupabaseTraceReportSink(host.client);
    expect(await sink.submit(_report('myLedgerProvider', number: 'k7m2p9xa')), TraceReportAnswer.stored);
    expect(host.calls.last.keys, isNot(contains('p_source')));
    expect(host.calls.last.keys, isNot(contains('p_number')));
  });

  test('a report without a name is the call every installation knows', () async {
    final host = _Host(knowsName: false);
    final sink = SupabaseTraceReportSink(host.client);
    expect(await sink.submit(_report(null)), TraceReportAnswer.stored);
    expect(host.calls, hasLength(1));
  });

  test('a refusal of the sender is passed on, not sent again without the name', () async {
    final host = _Host(knowsName: true, refusal: DkCode.dkn01);
    final sink = SupabaseTraceReportSink(host.client);
    await expectLater(
      sink.submit(_report('myLedgerProvider')),
      throwsA(isA<PostgrestException>()),
    );
    expect(host.calls, hasLength(1));
  });
}
