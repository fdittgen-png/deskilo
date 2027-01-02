// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3633 (studio S4, PR 4) -- what a person holds, read on the business's own client through the rows a person may read
// of their own (1073, 1079): their entitlements with their freezes and counted uses (each by its id, which the desk
// gives back), and their subscriptions with the months billed. A read is retried on a dropped connection.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show JsonReader;
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/data/retry.dart';
import '../domain/session_holdings.dart';

/// The most rows one read answers: a person's holdings, uses and billed months stay far below it.
const _rowCap = 1000;

DateTime _day(String text) {
  final d = DateTime.parse(text);
  return DateTime(d.year, d.month, d.day);
}

class SupabaseSessionHoldings implements SessionHoldingsPort {
  SupabaseSessionHoldings(this._client);

  final SupabaseClient _client;

  @override
  Future<SessionHoldings> holdingsOf(String workspaceId, String memberId) async {
    final held = await retryTransient(
      'session_entitlements_mine',
      () => _client
          .from('session_entitlements')
          .select(
            'id, product, sessions_left, valid_from, valid_until, state, '
            'session_entitlement_freezes(from_date, to_date), session_entitlement_uses(id, period_date, state)',
          )
          .eq('workspace_id', workspaceId)
          .eq('member_id', memberId)
          // #4718: the catalogue also holds the coworking carnets and shares, counted in half-days
          .eq('unit', 'session')
          .order('valid_from', ascending: false)
          .limit(_rowCap),
    );
    final subscriptions = await retryTransient(
      'session_subscriptions_mine',
      () => _client
          .from('session_subscriptions')
          .select('id, product, start_date, end_date, state, state_from, revision, session_subscription_periods(period)')
          .eq('workspace_id', workspaceId)
          .eq('member_id', memberId)
          .order('start_date', ascending: false)
          .limit(_rowCap),
    );
    return SessionHoldings(
      entitlements: [
        for (final row in held)
          ?HeldEntitlement.fromRow(
            row,
            freezes: [
              for (final f in (row['session_entitlement_freezes'] as List?) ?? const [])
                if (JsonReader.of(f, context: 'session_entitlement_freezes') case final r)
                  HeldFreeze(from: _day(r.string('from_date')), to: _day(r.string('to_date'))),
            ]..sort((a, b) => a.from.compareTo(b.from)),
            usedOn: [
              for (final u in (row['session_entitlement_uses'] as List?) ?? const [])
                if (JsonReader.of(u, context: 'session_entitlement_uses') case final r
                    when r.stringOr('state') == 'used')
                  _day(r.string('period_date')),
            ],
            // the desk gives one of these back by its id: the latest first, the one a person asks about
            uses: [
              for (final u in (row['session_entitlement_uses'] as List?) ?? const [])
                if (JsonReader.of(u, context: 'session_entitlement_uses') case final r
                    when r.stringOr('state') == 'used')
                  HeldUse(id: r.string('id'), day: _day(r.string('period_date'))),
            ]..sort((a, b) => b.day.compareTo(a.day)),
          ),
      ],
      subscriptions: [
        for (final row in subscriptions)
          ?HeldSubscription.fromRow(
            row,
            billed: {
              for (final p in (row['session_subscription_periods'] as List?) ?? const [])
                JsonReader.of(p, context: 'session_subscription_periods').string('period'),
            },
          ),
      ],
    );
  }
}
