// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The connection of a supplier or a customer with their business on another DesKilo server: what both sides say of
// themselves, where the connection stands, and the invitation it begins with. Nothing is matched by name or tax number;
// a person of each side looks and agrees. Pure: no provider, no context.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show JsonReader, JsonShapeException;
import 'package:meta/meta.dart';

/// Which side of the trade this business is on.
enum RemoteSide {
  /// This business buys: the other one is a supplier here.
  buyer,

  /// This business sells: the other one is a customer here.
  seller;

  /// The side the other business is on.
  RemoteSide get opposite => this == buyer ? seller : buyer;
}

/// Where a connection stands, as this business sees it.
enum RemoteLinkState {
  waitingUs('waiting_us'),
  waitingThem('waiting_them'),
  active('active'),
  pausedUs('paused_us'),
  pausedThem('paused_them'),
  ended('ended');

  const RemoteLinkState(this.wire);

  /// The server's word.
  final String wire;
}

/// The value of [all] the server calls [word]; throws on a word this app does not know.
T _known<T>(JsonReader r, String key, List<T> all, String Function(T) wireOf) {
  final word = r.string(key);
  for (final value in all) {
    if (wireOf(value) == word) return value;
  }
  throw JsonShapeException('remote_links_v1', key, '$T', word);
}

/// What a business on another server says of itself. It is shown to a person who compares it, never matched.
@immutable
class OtherBusiness {
  const OtherBusiness({required this.server, this.name, this.country, this.taxNumber, this.isTest = false});

  /// The part of a link, a renewal or an opened invitation that describes the other business.
  factory OtherBusiness.fromJson(JsonReader r, {bool isTest = false}) => OtherBusiness(
    server: r.string('server'),
    name: r.stringOrNull('name'),
    country: r.stringOrNull('country'),
    taxNumber: r.stringOrNull('tax_number'),
    isTest: switch (r.stringOrNull('environment')) {
      null => isTest,
      final environment => environment == 'test',
    },
  );

  /// The address of its server, as https:// and a name.
  final String server;
  final String? name;
  final String? country;
  final String? taxNumber;

  /// A test business, which connects with test businesses only.
  final bool isTest;

  /// The server without https://, as a person says it.
  String get serverName => server.replaceFirst('https://', '');
}

/// New keys under way for a connection both agreed to.
@immutable
class RemoteRenewal {
  const RemoteRenewal({required this.waitsForUs, required this.business, this.serverChanged = false, this.seen});

  factory RemoteRenewal.fromJson(JsonReader r, {required bool isTest}) => RemoteRenewal(
    waitsForUs: r.string('state') == 'waiting_us',
    business: OtherBusiness.fromJson(r, isTest: isTest),
    serverChanged: r.isTrue('server_changed'),
    seen: r.stringOrNull('seen'),
  );

  final bool waitsForUs;

  /// What the other business says of itself now; it counts once this side agreed.
  final OtherBusiness business;

  /// The other business has another server than the one the connection holds.
  final bool serverChanged;

  /// The fingerprint of what is shown; agreeing sends it back.
  final String? seen;
}

/// Why a message to the other business did not arrive: its server does not answer, or it did not take the message.
enum RemoteLinkTrouble { undelivered, refused }

/// One connection with a business on another server.
@immutable
class RemoteLink {
  const RemoteLink({
    required this.id,
    required this.side,
    required this.partyId,
    required this.state,
    required this.business,
    this.seen,
    this.renewal,
    this.agreedAt,
    this.endedAt,
    this.endedByUs = false,
    this.attention,
    this.attentionAt,
    this.movedTo,
    this.movedSaidAt,
    this.needsInvitation = false,
  });

  factory RemoteLink.fromJson(Object? json) {
    final r = JsonReader.of(json, context: 'remote_links_v1');
    final business = OtherBusiness.fromJson(r);
    final renewal = r.objectOrNull('renewal');
    return RemoteLink(
      id: r.string('link_id'),
      side: _known(r, 'side', RemoteSide.values, (s) => s.name),
      partyId: r.string('party_id'),
      state: _known(r, 'state', RemoteLinkState.values, (s) => s.wire),
      business: business,
      seen: r.stringOrNull('seen'),
      renewal: renewal == null ? null : RemoteRenewal.fromJson(renewal, isTest: business.isTest),
      agreedAt: r.dateTimeOrNull('agreed_at'),
      endedAt: r.dateTimeOrNull('ended_at'),
      endedByUs: r.isTrue('ended_by_us'),
      attention: switch (r.stringOrNull('attention')) {
        null => null,
        'undelivered' => RemoteLinkTrouble.undelivered,
        // whatever the other server answered instead of taking the message
        _ => RemoteLinkTrouble.refused,
      },
      attentionAt: r.dateTimeOrNull('attention_at'),
      movedTo: r.stringOrNull('moved_to'),
      movedSaidAt: r.dateTimeOrNull('moved_said_at'),
      needsInvitation: r.isTrue('needs_invitation'),
    );
  }

  final String id;
  final RemoteSide side;

  /// The supplier or the customer here that the other business is.
  final String partyId;
  final RemoteLinkState state;
  final OtherBusiness business;

  /// The fingerprint of what is shown while this side has to agree.
  final String? seen;
  final RemoteRenewal? renewal;
  final DateTime? agreedAt;
  final DateTime? endedAt;
  final bool endedByUs;

  /// Why a message did not arrive; null when all did.
  final RemoteLinkTrouble? attention;
  final DateTime? attentionAt;

  /// Where the other business says it is now; null when it said nothing. Text to read: nothing is sent there before both agreed again.
  final String? movedTo;
  final DateTime? movedSaidAt;

  /// Both agreed once, but the keys are not on this server: this business came from another one, or came back.
  final bool needsInvitation;

  bool get isLive => state != RemoteLinkState.ended;

  /// This business agrees or not: to the connection, or to its new keys.
  bool get waitsForUs => (state == RemoteLinkState.waitingUs && !needsInvitation) || (isLive && (renewal?.waitsForUs ?? false));

  /// What stands in the card a person agrees to, and its fingerprint: the new keys' when those wait.
  ({OtherBusiness business, String? seen}) get toAgree => switch (renewal) {
    RemoteRenewal(waitsForUs: true, :final business, :final seen) => (business: business, seen: seen),
    _ => (business: business, seen: seen),
  };

  /// Both agreed once, and it has not ended: it can be paused and given new keys.
  bool get isAgreed => switch (state) {
    RemoteLinkState.active || RemoteLinkState.pausedUs || RemoteLinkState.pausedThem => true,
    _ => false,
  };
}

/// An invitation nobody used yet. Its text is not here: it was shown once.
@immutable
class OpenRemoteInvitation {
  const OpenRemoteInvitation({
    required this.linkId,
    required this.side,
    required this.partyId,
    required this.expiresAt,
    this.renews = false,
  });

  factory OpenRemoteInvitation.fromJson(Object? json) {
    final r = JsonReader.of(json, context: 'remote_links_v1');
    return OpenRemoteInvitation(
      linkId: r.string('link_id'),
      side: _known(r, 'side', RemoteSide.values, (s) => s.name),
      partyId: r.string('party_id'),
      expiresAt: r.dateTime('expires_at'),
      renews: r.isTrue('renews'),
    );
  }

  final String linkId;
  final RemoteSide side;
  final String partyId;
  final DateTime expiresAt;

  /// It gives new keys to a connection that is there.
  final bool renews;
}

/// Every connection of a business with others on other servers, and its open invitations.
@immutable
class RemoteLinks {
  const RemoteLinks({this.available = false, this.mayAgree = false, this.links = const [], this.invitations = const []});

  factory RemoteLinks.fromJson(Object? json) {
    final r = JsonReader.of(json, context: 'remote_links_v1');
    return RemoteLinks(
      available: r.isTrue('available'),
      mayAgree: r.isTrue('may_agree'),
      links: [for (final l in r.list('links')) RemoteLink.fromJson(l)],
      invitations: [for (final i in r.list('invitations')) OpenRemoteInvitation.fromJson(i)],
    );
  }

  /// The function is on, the server knows its own address and names at least one other.
  final bool available;

  /// The person is an admin here, who alone agrees.
  final bool mayAgree;
  final List<RemoteLink> links;
  final List<OpenRemoteInvitation> invitations;

  /// What stands on the record [partyId]: its live connection, else the last one that ended.
  RemoteLink? linkOf(String partyId) {
    final own = [for (final l in links) if (l.partyId == partyId) l];
    return own.where((l) => l.isLive).firstOrNull ?? own.lastOrNull;
  }

  /// The open invitation of the record [partyId].
  OpenRemoteInvitation? invitationOf(String partyId) =>
      invitations.where((i) => i.partyId == partyId).firstOrNull;

  /// Whether somebody here still has to ask where the business of [link] is now: until its new invitation was opened.
  bool asksWhereItIs(RemoteLink link) => link.isLive && link.movedTo != null && link.renewal == null;

  /// Whether somebody here still has to make the invitation [link] needs. Who agrees makes it, as the server counts it.
  bool asksForInvitation(RemoteLink link) =>
      link.isLive && link.needsInvitation && link.renewal == null && mayAgree && !invitations.any((i) => i.linkId == link.id);

  /// The connections something is to be done for here: agree, invite again, ask a business that moved, or look at a message that did
  /// not arrive.
  List<RemoteLink> get waiting => [
    for (final l in links)
      if (l.waitsForUs || (l.isLive && l.attention != null) || asksWhereItIs(l) || asksForInvitation(l)) l,
  ];
}

/// A new invitation; [text] is null when the same request was answered before, because it is shown once.
typedef RemoteInvitation = ({String linkId, String? text, DateTime expiresAt});

/// What the other server says of the invitation a person opened.
@immutable
class OpenedInvitation {
  const OpenedInvitation({required this.side, required this.business, this.renews = false, this.oldServer});

  /// The answer of the server function to an invitation that was opened.
  factory OpenedInvitation.fromJson(Object? json) {
    final r = JsonReader.of(json, context: 'business-outbox');
    final renews = r.objectOrNull('renews');
    return OpenedInvitation(
      // the other business says its own side; this one is on the opposite
      side: _known(r, 'side', RemoteSide.values, (s) => s.name).opposite,
      business: OtherBusiness.fromJson(r),
      renews: renews != null,
      oldServer: renews != null && renews.isTrue('server_changed') ? renews.stringOrNull('server') : null,
    );
  }

  /// The side this business is on.
  final RemoteSide side;
  final OtherBusiness business;

  /// It gives new keys to a connection this business has.
  final bool renews;

  /// The address the connection holds until now, when the invitation comes from another.
  final String? oldServer;
}

/// Whether [text] looks like an invitation to connect. Only the server reads it in full; this keeps a foreign code out.
bool isRemoteInvitation(String text) => _invitation.hasMatch(text.trim());

/// The id of the connection the invitation [text] is for; null when it is none.
String? remoteInvitationLink(String text) =>
    isRemoteInvitation(text) ? RegExp('link=([0-9a-f-]{36})').firstMatch(text)?.group(1) : null;

final _invitation = RegExp(r'^deskilo://connect\?server=[a-z0-9.-]+&link=[0-9a-f-]{36}#[0-9a-f]{64}$');

/// Where the connections of a business are read and changed. The Demo and the tests answer it from memory.
abstract interface class RemoteLinkRepository {
  Future<RemoteLinks> of(String workspaceId);

  /// Makes an invitation for the record [partyId]; an earlier open one of it can no longer be used.
  Future<RemoteInvitation> invite(String workspaceId, RemoteSide side, String partyId, String requestId);

  /// Shows the business behind the invitation [text]; nothing is agreed to.
  Future<OpenedInvitation> open(String workspaceId, String text);

  /// Agrees to the invitation [text] for the record [partyId]; answers where the connection stands.
  Future<void> accept(String workspaceId, String text, RemoteSide side, String partyId, String requestId);

  /// Agrees as the inviting side to what was shown, named by its fingerprint [seen].
  Future<void> agree(String linkId, String seen);

  /// Pauses, resumes or ends a connection: 'active', 'paused' or 'ended'.
  Future<void> setState(String linkId, RemoteLinkWish wish);

  /// Makes the invitation that gives a connection new keys.
  Future<RemoteInvitation> renew(String linkId, String requestId);

  /// Takes the open invitation of [linkId] back.
  Future<void> withdraw(String linkId);
}

/// What a person asks of a connection both agreed to.
enum RemoteLinkWish { active, paused, ended }
