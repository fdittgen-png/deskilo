// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The id of a request as it crosses the wire: the server knows a repeat by it, so a write that leaves it out acts twice.
import 'dart:convert';

import 'package:deskilo/core/data/sweep_throttle.dart';
import 'package:deskilo/core/time/clock.dart';
import 'package:deskilo/features/events/data/supabase_event_repository.dart';
import 'package:deskilo/features/money/data/supabase_expense_repository.dart';
import 'package:deskilo/features/money/domain/expense_schedule.dart';
import 'package:deskilo/features/money/domain/expense_schedule_draft.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

void main() {
  late SupabaseClient client;
  late Map<String, Object?> sent;

  setUp(() {
    sent = {};
    client = SupabaseClient(
      'https://canonical.example',
      'test-key',
      httpClient: MockClient((request) async {
        sent[request.url.pathSegments.last] = jsonDecode(request.body);
        return http.Response(
          '"made-1"',
          200,
          headers: {'content-type': 'application/json'},
          request: request,
        );
      }),
    );
    addTearDown(client.dispose);
  });

  test('more half days are asked for under their request', () async {
    final events = SupabaseEventRepository(
      client,
      sweeps: SweepThrottle(
        clock: FixedClock(DateTime.utc(2026, 10, 31)),
        interval: () => Duration.zero,
      ),
    );
    expect(
      await events.requestQuotaExtension(
        'ws-1',
        requestId: 'r-1',
        period: '2026-10',
        halfDays: 4,
      ),
      'made-1',
    );
    expect(sent['request_quota_extension'], {
      'p_workspace_id': 'ws-1',
      'p_period': '2026-10',
      'p_half_days': 4,
      'p_request_id': 'r-1',
    });
  });

  test('a recurring expense is set up under its request', () async {
    final id = await SupabaseExpenseRepository(client).createExpenseSchedule(
      'ws-1',
      ExpenseScheduleDraft(
        title: ' Internet ',
        amountCents: 3999,
        startsOn: DateTime(2026, 11),
        unit: ScheduleUnit.month,
        endsOn: DateTime(2027, 10, 31),
        description: 'Fibre',
      ),
      requestId: 'r-2',
    );
    expect(id, 'made-1');
    expect(sent['create_expense_schedule'], {
      'p_workspace_id': 'ws-1',
      'p_title': 'Internet',
      'p_amount_cents': 3999,
      'p_starts_on': '2026-11-01',
      'p_unit': 'month',
      'p_every': 1,
      'p_repeat_count': null,
      'p_ends_on': '2027-10-31',
      'p_description': 'Fibre',
      'p_request_id': 'r-2',
    });
  });
}
