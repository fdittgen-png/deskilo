// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The half days a person still waits for are those they asked for themselves, in the month that is looked at, and nobody
// decided yet: neither another person's, nor another month's, nor what was accepted.
import 'package:deskilo/features/events/data/asked_half_days.dart';
import 'package:deskilo/features/events/domain/workspace_event.dart';
import 'package:flutter_test/flutter_test.dart';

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
    int asked({String? of, String period = '2026-05'}) =>
        askedHalfDaysOf(events.events, memberId: of, period: period);

    final first = await ask('a', '2026-05', 4);
    await ask('b', '2026-05', 3);
    await ask('c', '2026-06', 9);
    final me = events.events.first.actorMemberId;
    expect(asked(of: me), 7);
    expect(asked(of: me, period: '2026-06'), 9);
    expect(asked(of: 'somebody-else'), 0);
    expect(asked(), 0, reason: 'who is looking is not known yet');
    await events.respond(first, accept: true);
    expect(asked(of: me), 3);
    expect(events.events.every((e) => e.type == EventType.quota), isTrue);
  });
}
