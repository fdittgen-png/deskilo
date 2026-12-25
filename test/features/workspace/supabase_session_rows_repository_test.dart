// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What the app asks the server for the rows behind the figures of the classes, word for word, and how it reads a refusal
// and a server that has no such function.
import 'dart:convert';
import 'dart:io';

import 'package:deskilo/core/codes/dk_code.dart';
import 'package:deskilo/core/codes/pg_code.dart';
import 'package:deskilo/features/workspace/data/supabase_session_rows_repository.dart';
import 'package:deskilo/features/workspace/domain/kpi_classes.dart';
import 'package:deskilo/features/workspace/domain/kpi_contract.dart';
import 'package:deskilo/features/workspace/domain/kpi_not_here.dart';
import 'package:deskilo/features/workspace/domain/kpi_session_sales.dart';
import 'package:deskilo/features/workspace/domain/session_kpi_rows.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

final _from = DateTime.utc(2026, 6, 28, 22);
final _to = DateTime.utc(2026, 7, 5, 22);

/// What every question carries: the business and the exact interval.
const _always = {'p_workspace_id': 'ws', 'p_from': '2026-06-28T22:00:00.000Z', 'p_to': '2026-07-05T22:00:00.000Z'};

/// A server that keeps each question and answers with [body] under [status].
class _Wire {
  _Wire(this.body, {this.status = 200});

  final Map<String, Object?> body;
  final int status;

  /// Each function asked, with its parameters.
  final asked = <List<Object?>>[];

  /// The repository of the app over this server.
  late final repository = SupabaseSessionRowsRepository(
    SupabaseClient(
      'http://localhost',
      'anon',
      authOptions: const AuthClientOptions(autoRefreshToken: false),
      httpClient: MockClient((request) async {
        asked.add([request.url.path.split('/').last, jsonDecode(request.body)]);
        return http.Response(
          jsonEncode(body),
          status,
          headers: {'content-type': 'application/json; charset=utf-8'},
          request: request,
        );
      }),
    ),
  );
}

/// A page without rows that goes on at [next].
Map<String, Object?> _page({Object? next}) => {'rows': <Object?>[], 'next': next, 'withheld': false};

/// The parameters the function [name] of the server takes.
Set<String> _taken(String name) {
  final sql = File('supabase/schema/functions/$name.sql').readAsStringSync();
  final head = sql.substring(sql.indexOf('('), sql.indexOf('RETURNS'));
  return {for (final m in RegExp(r'\bp_\w+').allMatches(head)) m.group(0)!};
}

void main() {
  test('each of the five figures asks for the classes held, first and following page', () async {
    const cursor = {'starts_at': '2026-07-01T09:00:00+00:00', 'id': 'c1'};
    for (final id in heldKpiIds) {
      final wire = _Wire(_page(next: cursor));
      final first = await wire.repository.page('ws', id, from: _from, to: _to);
      expect(first.next, cursor);
      await wire.repository.page(
        'ws',
        id,
        from: _from,
        to: _to,
        filter: (by: 'practitioner', value: 'ana'),
        after: first.next,
      );
      expect(wire.asked, [
        ['kpi_session_rows_v1', _always],
        [
          'kpi_session_rows_v1',
          {
            ..._always,
            'p_filter_by': 'practitioner',
            'p_filter_value': 'ana',
            'p_after_starts': '2026-07-01T09:00:00+00:00',
            'p_after_id': 'c1',
          },
        ],
      ], reason: id);
      expect(_taken('kpi_session_rows_v1'), containsAll((wire.asked.last.last! as Map).keys));
    }
  });

  test('each of the three amounts asks by its measure, first and following page', () async {
    for (final (id, measure) in [
      (salesInvoicedKpiId, 'invoiced'),
      (salesReceivedKpiId, 'received'),
      (sessionsValueKpiId, 'value'),
    ]) {
      final wire = _Wire(_page(next: 100));
      final first = await wire.repository.page('ws', id, from: _from, to: _to);
      await wire.repository.page('ws', id, from: _from, to: _to, filter: (by: 'hour', value: '9'), after: first.next);
      expect(wire.asked, [
        ['kpi_session_sale_rows_v1', {..._always, 'p_measure': measure}],
        [
          'kpi_session_sale_rows_v1',
          {..._always, 'p_measure': measure, 'p_filter_by': 'hour', 'p_filter_value': '9', 'p_after': 100},
        ],
      ]);
      expect(_taken('kpi_session_sale_rows_v1'), containsAll((wire.asked.last.last! as Map).keys));
    }
  });

  test('the interval of a business elsewhere is asked in the time of the server', () async {
    final wire = _Wire(_page());
    await wire.repository.page('ws', fillRateKpiId, from: _from.toLocal(), to: _to.toLocal());
    expect(wire.asked.single.last, _always);
  });

  test('the fee of a class comes with its currency; without the key there is none, and half of it refuses the page', () async {
    Future<SessionRowsPage> read(Map<String, Object?> more) => _Wire({
      'rows': [
        {
          'session_id': 'c1',
          'starts_at': '2026-07-01T09:00:00Z',
          for (final n in ['offered', 'taken', 'came', 'not_come', 'attendance_open', 'late_cancellations', 'waiting'])
            n: 1,
          ...more,
        },
      ],
    }).repository.page('ws', fillRateKpiId, from: _from, to: _to);
    final paid = (await read({'fee': {'amount_minor': 8940, 'currency': 'GBP'}})).rows.single as SessionHeldRow;
    expect(paid.fee, (minor: 8940, currency: 'GBP'));
    expect(paid.withTeachers(const []).fee, paid.fee);
    expect(((await read(const {})).rows.single as SessionHeldRow).fee, isNull, reason: 'an older server');
    await expectLater(read({'fee': {'currency': 'GBP'}}), throwsA(anything));
  });

  test('a page is read by the figure that asked: a class, or a document', () async {
    final held = await _Wire({
      'rows': [
        {
          'session_id': 'c1',
          'starts_at': '2026-07-01T09:00:00Z',
          for (final n in ['offered', 'taken', 'came', 'not_come', 'attendance_open', 'late_cancellations', 'waiting'])
            n: 1,
          'teachers': [
            {'id': 'ana', 'name': 'Ana'},
          ],
        },
      ],
    }).repository.page('ws', noShowsKpiId, from: _from, to: _to);
    expect((held.rows.single as SessionHeldRow).teachers, [(id: 'ana', name: 'Ana')]);
    final sold = await _Wire({
      'rows': [
        {'at': '2026-07-01T09:00:00Z', 'kind': 'pass', 'amount_minor': 1500, 'currency': 'GBP', 'number': 'INV-7'},
      ],
    }).repository.page('ws', salesInvoicedKpiId, from: _from, to: _to);
    expect((sold.rows.single as SessionSaleRow).number, 'INV-7');
  });

  for (final id in [fillRateKpiId, sessionsValueKpiId]) {
    test('$id: a refusal, a server without the function and any other failure are told apart', () async {
      Future<SessionRowsPage> refused(int status, String code) => _Wire({
        'code': code,
        'message': 'no',
        'details': null,
        'hint': null,
      }, status: status).repository.page('ws', id, from: _from, to: _to);
      await expectLater(refused(403, PgCode.insufficientPrivilege), throwsA(isA<KpiForbidden>()));
      await expectLater(refused(400, DkCode.dkn01), throwsA(isA<KpiForbidden>()));
      await expectLater(refused(404, PgCode.pgrstFunctionNotFound), throwsA(isA<KpiNotHere>()));
      await expectLater(
        refused(400, DkCode.dko14),
        throwsA(isA<PostgrestException>().having((e) => e.code, 'code', DkCode.dko14)),
      );
    });
  }
}
