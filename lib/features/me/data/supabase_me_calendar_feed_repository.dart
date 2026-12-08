// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4735 M2 -- the person's calendar address on the server: me_calendar_feed_v1 / _rotate_v1 / _set_v1 / _revoke_v1
// (1132), each for the person signed in only.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show JsonReader;
import 'package:supabase_flutter/supabase_flutter.dart';

import '../domain/me_calendar_feed.dart';

class SupabaseMeCalendarFeedRepository implements MeCalendarFeedRepository {
  const SupabaseMeCalendarFeedRepository(this._client);

  final SupabaseClient _client;

  Future<MeCalendarFeed> _call(
    String fn, [
    Map<String, Object?>? params,
  ]) async {
    final answer = await _client.rpc<Object?>(fn, params: params);
    final r = JsonReader.of(answer, context: 'my calendar address');
    if (!r.isTrue('active')) return MeCalendarFeed.none;
    return MeCalendarFeed(
      active: true,
      detail: MeCalendarFeedDetail.of(r.stringOrNull('detail')),
      busyLabel: r.stringOr('busy_label'),
      madeAt: r.dateTimeOrNull('made_at'),
      token: r.stringOrNull('token'),
    );
  }

  @override
  Future<MeCalendarFeed> read() => _call('me_calendar_feed_v1');

  @override
  Future<MeCalendarFeed> rotate({
    MeCalendarFeedDetail? detail,
    String? busyLabel,
  }) => _call('me_calendar_feed_rotate_v1', {
    'p_detail': detail?.wire,
    'p_busy_label': busyLabel,
  });

  @override
  Future<MeCalendarFeed> show(
    MeCalendarFeedDetail detail, {
    String? busyLabel,
  }) => _call('me_calendar_feed_set_v1', {
    'p_detail': detail.wire,
    'p_busy_label': busyLabel,
  });

  @override
  Future<MeCalendarFeed> revoke() => _call('me_calendar_feed_revoke_v1');
}
