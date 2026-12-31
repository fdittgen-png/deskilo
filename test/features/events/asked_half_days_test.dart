// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The half days a person still waits for are those they asked for themselves, in the month that is looked at, and nobody
// decided yet: neither another person's, nor another month's, nor what was accepted. The server is asked for just these,
// so that an old request is found however much happened since.
import 'dart:convert';

import 'package:deskilo/core/data/sweep_throttle.dart';
import 'package:deskilo/core/time/clock.dart';
import 'package:deskilo/features/events/data/supabase_event_repository.dart';
import 'package:deskilo/features/events/domain/workspace_event.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../helpers/fake_event_repository.dart';

void main() {
  test('only what this person asked for in this month and nobody decided yet counts', () async {
    final events = FakeEventRepository();
    Future<String> ask(String id, String period, int halfDays) =>
        events.requestQuotaExtension(
          'ws-1',
          requestId: id,
          period: period,
          halfDays: halfDays,
        );
    Future<int> asked({required String of, String period = '2026-05'}) =>
        events.fetchWaitingHalfDays('ws-1', memberId: of, period: period);

    final first = await ask('a', '2026-05', 4);
    await ask('b', '2026-05', 3);
    await ask('c', '2026-06', 9);
    final me = events.events.first.actorMemberId;
    expect(await asked(of: me), 7);
    expect(await asked(of: me, period: '2026-06'), 9);
    expect(await asked(of: 'somebody-else'), 0);
    await events.respond(first, accept: true);
    expect(await asked(of: me), 3);
    expect(events.events.every((e) => e.type == EventType.quota), isTrue);
  });

  test('the server is asked for the waiting requests of one person and month, whatever their age', () async {
    late Uri asked;
    final client = SupabaseClient(
      'https://canonical.example',
      'test-key',
      httpClient: MockClient((request) async {
        asked = request.url;
        return http.Response(
          jsonEncode([
            for (final halfDays in [4, 3])
              {
                'id': 'quota-$halfDays',
                'workspace_id': 'ws-1',
                'type': 'quota',
                'action': 'submitted',
                'actor_member_id': 'member-1',
                'subject_member_id': 'member-1',
                'reservation_id': null,
                'payload': {'period': '2026-05', 'half_days': halfDays},
                'status': 'pending',
                'created_at': '2026-05-01T08:00:00Z',
                'decided_at': null,
              },
          ]),
          200,
          headers: {
            'content-type': 'application/json',
            'content-range': '0-1/2',
          },
          request: request,
        );
      }),
    );
    addTearDown(client.dispose);
    final events = SupabaseEventRepository(
      client,
      sweeps: SweepThrottle(
        clock: FixedClock(DateTime.utc(2026, 10, 31)),
        interval: () => Duration.zero,
      ),
    );
    expect(
      await events.fetchWaitingHalfDays(
        'ws-1',
        memberId: 'member-1',
        period: '2026-05',
      ),
      7,
    );
    expect(asked.pathSegments.last, 'events');
    expect(
      asked.queryParameters,
      containsPair('payload->>period', 'eq.2026-05'),
    );
    expect(asked.queryParameters, containsPair('workspace_id', 'eq.ws-1'));
    expect(asked.queryParameters, containsPair('type', 'eq.quota'));
    expect(asked.queryParameters, containsPair('status', 'eq.pending'));
    expect(
      asked.queryParameters,
      containsPair('actor_member_id', 'eq.member-1'),
    );
  });
}
