// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The partners of a business that moved: businesses on other servers it is connected with. The server it left knows whom it told where
// the business is now; the new one knows who has agreed to it since.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show JsonReader;

/// How far one partner is.
enum PartnerNews {
  /// The old server told it.
  told('told'),

  /// The old server is still trying.
  onItsWay('on_its_way'),

  /// The old server could not tell it: a person does.
  notReached('not_reached'),

  /// It has not agreed to the new server; whether it was told, only the old one knows.
  waits('waits'),

  /// It agreed to the new server.
  agreed('agreed');

  const PartnerNews(this.wire);

  /// The word of the server.
  final String wire;
}

/// One partner of the business.
class BusinessPartner {
  const BusinessPartner({required this.linkId, required this.partyId, required this.supplier, required this.name, required this.news, this.toldAt});

  final String linkId;

  /// The supplier or the customer it is here.
  final String partyId;

  /// Whether it is a supplier here; else a customer.
  final bool supplier;
  final String name;
  final PartnerNews news;
  final DateTime? toldAt;

  /// The same partner with what the old server says of it: how far the news is, unless the partner has agreed already.
  BusinessPartner toldBy(BusinessPartner? there) => there == null || news == PartnerNews.agreed
      ? this
      : BusinessPartner(linkId: linkId, partyId: partyId, supplier: supplier, name: name, news: there.news, toldAt: there.toldAt);

  /// The same partner under the name [shown].
  BusinessPartner named(String shown) =>
      BusinessPartner(linkId: linkId, partyId: partyId, supplier: supplier, name: shown, news: news, toldAt: toldAt);
}

/// The whole answer for the owner.
class BusinessPartners {
  const BusinessPartners({required this.left, required this.partners, this.fromServer});

  /// Reads the answer of the server; a word a newer server knows counts as "waits".
  factory BusinessPartners.fromJson(Object? json) {
    const context = 'business_partners_v1';
    final r = JsonReader.of(json, context: context);
    return BusinessPartners(
      left: r.boolOr('left', fallback: false),
      fromServer: r.stringOrNull('from_server'),
      partners: [
        for (final one in r.list('partners'))
          if (JsonReader.of(one, context: context) case final p)
            BusinessPartner(
              linkId: p.string('link_id'),
              partyId: p.string('party_id'),
              supplier: p.string('side') == 'buyer',
              name: p.stringOrNull('name') ?? p.string('server'),
              news: PartnerNews.values.where((n) => n.wire == p.string('state')).firstOrNull ?? PartnerNews.waits,
              toldAt: p.dateTimeOrNull('told_at'),
            ),
      ],
    );
  }

  /// Whether the business has left this server.
  final bool left;

  /// The installation the business came from; null when it did not move here.
  final String? fromServer;
  final List<BusinessPartner> partners;

  /// The same partners, each with what the old server, which gave [there], says of it.
  BusinessPartners toldBy(BusinessPartners there) {
    final byLink = {for (final p in there.left ? there.partners : const <BusinessPartner>[]) p.linkId: p};
    return BusinessPartners(left: left, fromServer: fromServer, partners: [for (final p in partners) p.toldBy(byLink[p.linkId])]);
  }

  /// The same with each name as [shown] writes it.
  BusinessPartners named(String Function(BusinessPartner partner) shown) =>
      BusinessPartners(left: left, fromServer: fromServer, partners: [for (final p in partners) p.named(shown(p))]);
}
