// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What businesses on other servers say, as the pages show it while the app is filmed: invented names, addresses, numbers and
// texts in place of theirs. The states, the days, the ids and the fingerprints stay, because the pages work with them.
import '../../../core/privacy/recording_privacy.dart';
import '../domain/remote_link.dart';
import '../domain/remote_order.dart';

/// The invented address that stands for the server [real]: the same one every time, and another one for another server.
String _server(String real) => real.trim().isEmpty
    ? ''
    : 'https://${recordingReference(real).toLowerCase().replaceAll(' ', '-')}.example';

/// [real] invented as a text, or null when there was none.
String? _text(String? real) => real == null ? null : recordingReference(real);

/// [business] under the invented name of [key], the supplier or the customer it is here.
OtherBusiness _business(OtherBusiness business, String key) => OtherBusiness(
  server: _server(business.server),
  name: business.name == null ? null : recordingName(key, business.name!),
  country: business.country,
  taxNumber: _text(business.taxNumber),
  isTest: business.isTest,
);

/// [link] with an invented business in it, also in the new keys that wait.
RemoteLink _link(RemoteLink link) => RemoteLink(
  id: link.id,
  side: link.side,
  partyId: link.partyId,
  state: link.state,
  business: _business(link.business, link.partyId),
  seen: link.seen,
  renewal: switch (link.renewal) {
    final r? => RemoteRenewal(
      waitsForUs: r.waitsForUs,
      business: _business(r.business, link.partyId),
      serverChanged: r.serverChanged,
      seen: r.seen,
    ),
    null => null,
  },
  agreedAt: link.agreedAt,
  endedAt: link.endedAt,
  endedByUs: link.endedByUs,
  attention: link.attention,
  attentionAt: link.attentionAt,
  movedTo: link.movedTo == null ? null : _server(link.movedTo!),
  movedSaidAt: link.movedSaidAt,
  needsInvitation: link.needsInvitation,
);

/// Every connection of [links] with an invented business; the open invitations hold no word of the other side.
RemoteLinks recordingRemoteLinks(RemoteLinks links) => RemoteLinks(
  available: links.available,
  mayAgree: links.mayAgree,
  links: [for (final l in links.links) _link(l)],
  invitations: links.invitations,
);

/// The business behind an opened invitation, invented under its server, because it is no supplier or customer yet.
OpenedInvitation recordingOpenedInvitation(OpenedInvitation opened) => OpenedInvitation(
  side: opened.side,
  business: _business(opened.business, opened.business.server),
  renews: opened.renews,
  oldServer: opened.oldServer == null ? null : _server(opened.oldServer!),
);

/// [order] without a word the other business wrote: its name, its reason, and the texts and codes of the lines and choices.
RemoteOrder recordingRemoteOrder(RemoteOrder order) => RemoteOrder(
  id: order.id,
  side: order.side,
  state: order.state,
  sentAt: order.sentAt,
  documentId: order.documentId,
  partyId: order.partyId,
  business: recordingName(order.partyId, order.business),
  fingerprint: order.fingerprint,
  reason: order.reason,
  declinedBecause: recordingReference(order.declinedBecause),
  lines: [
    for (final l in order.lines)
      RemoteOrderLine(
        id: l.id,
        description: recordingReference(l.description),
        articleCode: recordingReference(l.articleCode),
        doubts: l.doubts,
        choice: switch (l.choice) {
          final c? => RemoteLineChoice(
            asWritten: c.asWritten,
            name: _text(c.name),
            variant: _text(c.variant),
            code: _text(c.code),
          ),
          null => null,
        },
      ),
  ],
  delivery: switch (order.delivery) {
    final to? => (
      name: recordingName(order.partyId, to.name),
      street: recordingReference(to.street),
      postalCode: recordingReference(to.postalCode),
      city: recordingReference(to.city),
      country: to.country,
    ),
    null => null,
  },
  actedAt: order.actedAt,
  seen: order.seen,
  partnerMoved: order.partnerMoved,
);
