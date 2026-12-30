// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4735 M1 -- the person's calendar from the server: me_calendar_v1 (1130), one page at a time.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show JsonReader;
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/calendar/class_role.dart';
import '../../events/domain/workspace_event.dart' show EventType;
import '../domain/me_calendar.dart';

class SupabaseMeCalendarRepository implements MeCalendarRepository {
  const SupabaseMeCalendarRepository(this._client);

  final SupabaseClient _client;

  @override
  Future<MeCalendarPage> page(DateTime from, DateTime to, {MeCalendarCursor? after, int limit = 200}) async {
    final answer = await _client.rpc<Object?>(
      'me_calendar_v1',
      params: {
        'p_from': from.toUtc().toIso8601String(),
        'p_to': to.toUtc().toIso8601String(),
        'p_after_at': after?.at.toUtc().toIso8601String(),
        'p_after_key': after?.key,
        'p_limit': limit,
      },
    );
    final r = JsonReader.of(answer, context: 'my calendar');
    final next = r.objectOrNull('next');
    return MeCalendarPage(
      [
        for (final row in r.list('items'))
          if (JsonReader.of(row, context: 'my calendar item') case final i)
            MeCalendarItem(
              kind: MeCalendarKind.of(i.stringOrNull('kind')),
              id: i.string('id'),
              businessId: i.stringOr('business_id'),
              business: i.stringOr('business'),
              member: i.isTrue('member'),
              at: i.dateTime('at'),
              until: i.dateTimeOrNull('until'),
              title: i.stringOr('title'),
              state: i.stringOr('state'),
              amountMinor: i.intOrNull('amount_minor'),
              currency: i.stringOrNull('currency'),
              number: i.stringOrNull('number'),
              role: ClassRole.of(i.stringOrNull('role')),
              // a date without an hour: the business's day as written, never moved to another clock
              day: i.isTrue('all_day') ? DateTime.parse(i.string('day')) : null,
              about: switch (i.objectOrNull('about')?.stringOrNull('type')) {
                null => null,
                final type => EventType.fromDb(type),
              },
              place: i.stringOrNull('place'),
              own: i.isTrue('own'),
              invoiceId: i.stringOrNull('invoice_id'),
              billedAs: i.stringOrNull('billed_as'),
              key: i.string('key'),
            ),
      ],
      next: next == null ? null : (at: next.dateTime('at'), key: next.string('key')),
    );
  }
}
