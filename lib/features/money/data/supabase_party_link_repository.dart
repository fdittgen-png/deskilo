// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4690 step 3 -- a teacher's or a supplier's link to the business it is, over the RPCs of 1108. A refusal reaches the
// caller as the server raised it: the command door (runCommand) reads its code, and nothing is retried here.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../domain/business_link.dart';
import '../domain/party_link.dart';

class SupabasePartyLinkRepository implements PartyLinkRepository {
  const SupabasePartyLinkRepository(this._client);

  final SupabaseClient _client;

  /// The calendar day under [key]; null when the server does not say it.
  static DateTime? _dayOrNull(JsonReader r, String key) => DateTime.tryParse(r.stringOrNull(key) ?? '');

  static PartyLink _linkOf(JsonReader r) => PartyLink(
    id: r.string('link_id'),
    kind: PartyLinkKind.fromWire(r.stringOrNull('subject_kind')),
    subjectId: r.string('subject_id'),
    targetWorkspaceId: r.string('target_workspace_id'),
    state: BillingPartyLinkState.fromWire(r.stringOrNull('state')),
    requestedAt: r.dateTime('requested_at'),
    decidedAt: r.dateTimeOrNull('decided_at'),
    revokedAt: r.dateTimeOrNull('revoked_at'),
    business: r.stringOr('business'),
    hoursShared: r.boolOr('hours_shared', fallback: false),
    hoursSharedFrom: _dayOrNull(r, 'hours_shared_from'),
    hoursMissing: HoursMissing.fromWire(r.stringOrNull('hours_missing')),
    autoAccept: LinkAutoAccept.of(r),
    told: switch (r.raw('tells_refusals')) {
      final bool on => (on: on, maySet: r.boolOr('can_tell_refusals', fallback: false)),
      _ => null,
    },
  );

  static AskedPartyLink _askedOf(JsonReader r) => AskedPartyLink(
    id: r.string('link_id'),
    kind: PartyLinkKind.fromWire(r.stringOrNull('subject_kind')),
    host: r.stringOr('host'),
    subject: r.stringOr('subject'),
    state: BillingPartyLinkState.fromWire(r.stringOrNull('state')),
    requestedAt: r.dateTime('requested_at'),
    match: linkMatchOf(r),
  );

  Future<List<T>> _rows<T>(String fn, Map<String, Object?> params, T Function(JsonReader) read) async {
    final rows = await _client.rpc<Object?>(fn, params: params);
    if (rows is! List) return const [];
    return [for (final row in rows) read(JsonReader.of(row, context: fn))];
  }

  @override
  Future<List<PartyLink>> linksOf(String workspaceId, PartyLinkKind kind) =>
      _rows('party_links_v1', {'p_workspace_id': workspaceId, 'p_kind': kind.wire}, _linkOf);

  @override
  Future<List<AskedPartyLink>> askedOf(String workspaceId) =>
      _rows('party_links_asked_v1', {'p_workspace_id': workspaceId}, _askedOf);

  @override
  Future<PartyLink> request(
    String workspaceId,
    PartyLinkKind kind,
    String subjectId,
    String code,
    String requestId,
  ) async {
    final answer = await _client.rpc<Object?>(
      'request_party_link_v1',
      params: {
        'p_workspace_id': workspaceId,
        'p_kind': kind.wire,
        'p_subject_id': subjectId,
        'p_code': code,
        'p_request_id': requestId,
      },
    );
    return _linkOf(JsonReader.of(answer, context: 'request_party_link_v1'));
  }

  @override
  Future<MirrorOutcome> decide(
    String linkId, {
    required bool accept,
    MirrorChoice mirror = const MirrorChoice.none(),
  }) async {
    const fn = 'decide_party_link_v1';
    final answer = await _client.rpc<Object?>(
      fn,
      params: {'p_link_id': linkId, 'p_accept': accept, 'p_mirror': mirror.wire},
    );
    return mirrorOutcomeOf(JsonReader.of(answer, context: fn));
  }

  @override
  Future<void> revoke(String linkId) => _client.rpc<Object?>('revoke_party_link_v1', params: {'p_link_id': linkId});

  @override
  Future<void> shareHours(String linkId, {required bool share, DateTime? from}) => _client.rpc<Object?>(
    'share_party_link_hours_v1',
    // the day only when one is named: the server decides the first day of a new share
    params: {'p_link_id': linkId, 'p_share': share, if (from != null) 'p_from': isoDay(from)},
  );

  static TeacherHours _hoursOf(JsonReader r) => TeacherHours(
    linkId: r.string('link_id'),
    teacher: r.stringOr('teacher'),
    sharedFrom: _dayOrNull(r, 'shared_from'),
    engagementMissing: !const {null, 'chosen_date'}.contains(r.stringOrNull('missing')),
    chosenDate: r.stringOrNull('missing') == 'chosen_date',
    classes: r.objects(
      'classes',
      (c) => (
        day: DateTime.parse(c.string('day')),
        startsAt: c.dateTime('starts_at'),
        endsAt: c.dateTime('ends_at'),
        minutes: c.integer('minutes'),
        service: c.stringOr('service'),
      ),
    ),
  );

  @override
  Future<List<TeacherHours>> hoursOf(String workspaceId, String hostWorkspaceId, DateTime from, DateTime to) => _rows(
    'party_link_hours_v1',
    {'p_workspace_id': workspaceId, 'p_host_workspace_id': hostWorkspaceId, 'p_from': isoDay(from), 'p_to': isoDay(to)},
    _hoursOf,
  );
}
