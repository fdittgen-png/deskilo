// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The connections with businesses on other servers, in memory: the Demo and the tests go through every step with the rules of
// the server and without a network. The other side is played by [partner], who never agrees by itself.
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import '../../codes/dk_code.dart';
import '../demo_table.dart';
import '../routing/demo_routing_features.dart';

/// The address of the Demo's own server, as its invitations name it.
const _here = 'demo.deskilo.example';

/// How long an invitation can be used, in days.
const _usableDays = 3;

/// [RemoteLinkRepository] over a list.
class FakeRemoteLinks implements RemoteLinkRepository {
  FakeRemoteLinks({
    required this.now,
    this.available = true,
    this.mayAgree = true,
    this.partnerSide = RemoteSide.seller,
    this.partner = const OtherBusiness(
      server: 'https://werkhof.example',
      name: 'Werkhof Freiburg GmbH',
      country: 'DE',
      taxNumber: 'DE811907980',
    ),
    List<RemoteLink> links = const [],
    List<OpenRemoteInvitation> invitations = const [],
    this.seededFor,
    this.isAdminOf,
  }) : links = DemoTable((l) => l.id, links),
       invitations = [...invitations];

  final DateTime Function() now;
  bool available;
  bool mayAgree;

  /// Who is behind an invitation that is opened, and the side that business is on.
  OtherBusiness partner;
  RemoteSide partnerSide;
  final DemoTable<RemoteLink> links;
  final List<OpenRemoteInvitation> invitations;

  /// What the next step is refused with; it is used once.
  PostgrestException? refuseNext;

  /// The business the given connections belong to; without it every business reads all of them.
  final String? seededFor;

  /// Whether the person agrees for a business; without it [mayAgree] holds everywhere.
  final Future<bool> Function(String workspaceId)? isAdminOf;

  /// The business each connection made here belongs to.
  final Map<String, String> _businessOf = {};

  final Map<String, RemoteInvitation> _byRequest = {};
  int _made = 0;

  /// Refuses once when [refuseNext] says so.
  void _check() {
    final refusal = refuseNext;
    refuseNext = null;
    if (refusal != null) throw refusal;
  }

  /// The refusal of the server with [code].
  static PostgrestException refusal(String code) => PostgrestException(message: 'refused', code: code);

  /// The place of [linkId] among [links].
  int _at(String linkId) {
    final at = links.indexOfId(linkId);
    if (at < 0) throw refusal(DkCode.dku04);
    return at;
  }

  @override
  Future<RemoteLinks> of(String workspaceId) async => RemoteLinks(
    available: available,
    mayAgree: await _agreesIn(workspaceId),
    links: [for (final l in links) if (_isOf(workspaceId, l.id)) l],
    invitations: [for (final i in invitations) if (_isOf(workspaceId, i.linkId)) i],
  );

  /// Whether the connection [linkId] belongs to [workspaceId].
  bool _isOf(String workspaceId, String linkId) =>
      seededFor == null || (_businessOf[linkId] ?? seededFor) == workspaceId;

  /// Whether the person agrees for [workspaceId].
  Future<bool> _agreesIn(String workspaceId) async => await isAdminOf?.call(workspaceId) ?? mayAgree;

  /// Puts an invitation down, in the place of the open one of the same record.
  RemoteInvitation _invitation(
    String linkId,
    RemoteSide side,
    String partyId,
    String requestId, {
    required bool renews,
  }) {
    if (_byRequest[requestId] case final before?) {
      return (linkId: before.linkId, text: null, expiresAt: before.expiresAt);
    }
    final expiresAt = now().add(const Duration(days: _usableDays));
    invitations
      ..removeWhere((i) => i.partyId == partyId)
      ..add(OpenRemoteInvitation(linkId: linkId, side: side, partyId: partyId, expiresAt: expiresAt, renews: renews));
    final text = 'deskilo://connect?server=$_here&link=$linkId#${'0a' * 32}';
    final made = (linkId: linkId, text: text, expiresAt: expiresAt);
    return _byRequest[requestId] = made;
  }

  /// An id no other connection of this list has.
  String _newId() => '00000000-0000-4000-8000-${(900000 + ++_made).toString().padLeft(12, '0')}';

  @override
  Future<RemoteInvitation> invite(String workspaceId, RemoteSide side, String partyId, String requestId) async {
    _check();
    if (links.any((l) => l.isLive && l.partyId == partyId)) throw refusal(DkCode.dkr11);
    final id = _newId();
    _businessOf[id] = workspaceId;
    return _invitation(id, side, partyId, requestId, renews: false);
  }

  @override
  Future<RemoteInvitation> renew(String linkId, String requestId) async {
    _check();
    final link = links[_at(linkId)];
    if (!link.isAgreed && !link.needsInvitation) throw refusal(DkCode.dkr12);
    return _invitation(linkId, link.side, link.partyId, requestId, renews: true);
  }

  @override
  Future<OpenedInvitation> open(String workspaceId, String text) async {
    _check();
    return OpenedInvitation(side: partnerSide.opposite, business: partner);
  }

  @override
  Future<void> accept(String workspaceId, String text, RemoteSide side, String partyId, String requestId) async {
    _check();
    if (!await _agreesIn(workspaceId)) throw refusal(DkCode.dkn01);
    if (links.any((l) => l.isLive && l.partyId == partyId)) throw refusal(DkCode.dkr11);
    final id = _newId();
    _businessOf[id] = workspaceId;
    links.add(RemoteLink(
      id: id,
      side: side,
      partyId: partyId,
      state: RemoteLinkState.waitingThem,
      business: partner,
      agreedAt: now(),
    ));
  }

  @override
  Future<void> agree(String linkId, String seen) async {
    _check();
    final at = _at(linkId);
    final link = links[at];
    if (!await _agreesIn(_businessOf[linkId] ?? seededFor ?? '')) throw refusal(DkCode.dkn01);
    if (!link.waitsForUs) return;
    final asked = link.toAgree;
    if (asked.seen != seen) throw refusal(DkCode.dkr14);
    links[at] = _with(link, state: RemoteLinkState.active, business: asked.business);
  }

  @override
  Future<void> setState(String linkId, RemoteLinkWish wish) async {
    _check();
    final at = _at(linkId);
    final link = links[at];
    if (wish != RemoteLinkWish.ended && !link.isAgreed) throw refusal(DkCode.dkr12);
    links[at] = _with(link, renewal: link.renewal, state: switch (wish) {
      RemoteLinkWish.active => RemoteLinkState.active,
      RemoteLinkWish.paused => RemoteLinkState.pausedUs,
      RemoteLinkWish.ended => RemoteLinkState.ended,
    });
  }

  @override
  Future<void> withdraw(String linkId) async {
    _check();
    invitations.removeWhere((i) => i.linkId == linkId);
  }

  /// [link] in another state; a message that did not arrive belongs to what was before new keys or the end.
  RemoteLink _with(
    RemoteLink link, {
    required RemoteLinkState state,
    OtherBusiness? business,
    RemoteRenewal? renewal,
  }) =>
      RemoteLink(
        id: link.id,
        side: link.side,
        partyId: link.partyId,
        state: state,
        business: business ?? link.business,
        renewal: state == RemoteLinkState.ended ? null : renewal,
        agreedAt: link.agreedAt ?? now(),
        endedAt: state == RemoteLinkState.ended ? now() : null,
        endedByUs: state == RemoteLinkState.ended,
        attention: business == null ? link.attention : null,
        attentionAt: business == null ? link.attentionAt : null,
        // agreed again: it is where it says
        movedTo: business == null ? link.movedTo : null,
        movedSaidAt: business == null ? link.movedSaidAt : null,
        needsInvitation: business == null && link.needsInvitation,
      );
}
