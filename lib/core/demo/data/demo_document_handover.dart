// SPDX-License-Identifier: AGPL-3.0-or-later
//
// How the goods of a Demo quote or order change hands and where they go, with the server's rules (document_handover_clean,
// document_handover_defaults, document_addresses_set, document_delivery_address_missing): what
// a new document takes, the choice of an address, and the copy the document keeps; and the VAT number it names.
import '../../../features/money/domain/customer_vat_number.dart' show CustomerVatId, vatIdAmong;
import 'demo_orders_domain.dart'
    show DeliveryMode, DocumentHandover, GoodsSender, HandoverAddress, OrderType, StandaloneLine;

/// The addresses a Demo document takes for the customer [subjectId]: the saved one [addressId], the customer's own with
/// [own], or without a choice the default one, else its own; null when the customer has none, and [refused] when the one
/// chosen is not the customer's to use.
typedef DemoDocumentAddresses = ({Map<String, Object?>? addresses, bool refused}) Function(
  String workspaceId,
  String subjectId, {
  String? addressId,
  bool own,
});

/// Refuses a save that names the fact [fact], with the refusal of the document's kind.
typedef DemoHandoverRefusal = Never Function(String fact);

/// The rules of the handover, for the documents of one Demo space.
class DemoDocumentHandover {
  const DemoDocumentHandover({
    required this.goodsDelivered,
    required this.businessMode,
    required this.addressesOf,
    this.vatIdsOf = _noVatIds,
  });

  /// Whether the space delivers goods; else a new document says nothing of it.
  final bool Function() goodsDelivered;

  /// The way of handing over the space's settings give a new document.
  final DeliveryMode Function() businessMode;
  final DemoDocumentAddresses addressesOf;

  /// Every VAT number of a customer, of which a document can name one.
  final List<CustomerVatId> Function(String workspaceId, String subjectId) vatIdsOf;
  static List<CustomerVatId> _noVatIds(String _, String _) => const [];

  /// What a save [sent] of the header, the VAT number it names written as [subjectId] has it; another one is refused. A header
  /// that names none comes back as it is: the twin of document_vat_id_clean.
  Map<String, Object?> vatIdChecked(
    String workspaceId,
    String subjectId,
    Map<String, Object?> sent, {
    required DemoHandoverRefusal refuse,
  }) {
    final named = sent[DocumentHandover.vatIdKey];
    if (named == null) return sent;
    final has = vatIdAmong(vatIdsOf(workspaceId, subjectId), '$named') ?? refuse(DocumentHandover.vatIdKey);
    return {...sent, DocumentHandover.vatIdKey: has.vatId};
  }

  /// What a new document of the kind [type] takes when it names no way.
  Map<String, Object?> defaults([OrderType type = OrderType.sales]) => switch (type) {
    _ when !goodsDelivered() => const {},
    OrderType.returnOrder => const {},
    OrderType.retail => {DocumentHandover.modeKey: DeliveryMode.counter.wire},
    _ => {DocumentHandover.modeKey: businessMode().wire},
  };

  /// The header [header] as it is about to be stored for [subjectId], with the addresses it keeps.
  Map<String, Object?> stored(
    String workspaceId,
    String subjectId,
    Map<String, Object?> header, {
    required DemoHandoverRefusal refuse,
  }) {
    if (header[DocumentHandover.modeKey] case final mode? when DeliveryMode.of('$mode') == DeliveryMode.unknown) {
      refuse(DocumentHandover.modeKey);
    }
    if (header[DocumentHandover.termKey] != null) {
      final named = DocumentHandover.of(header).term;
      if (named == null) refuse(DocumentHandover.termKey);
      if (named.refused case final part?) refuse(part);
      header = {...header, DocumentHandover.termKey: named.toWire()};
    }
    header = _wayStored(header, refuse);
    final rest = {...header}..remove(DocumentHandover.addressesKey);
    if (header[DocumentHandover.modeKey] != DeliveryMode.delivered.wire) return rest;
    final held = header[DocumentHandover.addressesKey];
    if (_isTaken(held)) return header;
    final chosen = switch (held) { {'delivery': final Map<Object?, Object?> choice} => choice, _ => null };
    final found = addressesOf(
      workspaceId,
      subjectId,
      addressId: chosen?['address_id'] as String?,
      own: chosen?['source'] == 'customer',
    );
    if (found.refused) refuse(DocumentHandover.addressFact);
    return {...rest, DocumentHandover.addressesKey: ?found.addresses};
  }

  /// [header] with who sends the goods and where they go as the server keeps it, without what was left empty; a sender or a
  /// country it does not know is refused.
  static Map<String, Object?> _wayStored(Map<String, Object?> header, DemoHandoverRefusal refuse) {
    final way = header[DocumentHandover.wayKey];
    if (way == null) return header;
    if (way is! Map || way.keys.any((k) => k != 'sender' && k != 'to')) refuse(DocumentHandover.wayKey);
    final sender = '${way['sender'] ?? ''}';
    if (sender.isNotEmpty && !GoodsSender.values.any((s) => s.wire == sender)) {
      refuse('${DocumentHandover.wayKey}_sender');
    }
    final to = '${way['to'] ?? ''}'.trim().toUpperCase();
    if (to.isNotEmpty && !RegExp(r'^[A-Z]{2}$').hasMatch(to)) refuse('${DocumentHandover.wayKey}_to');
    return {
      ...header,
      DocumentHandover.wayKey: {if (sender.isNotEmpty) 'sender': sender, if (to.isNotEmpty) 'to': to},
    };
  }
}

/// The address each line of a document keeps: the copy it had unless another one was chosen, and none where no goods are
/// delivered.
extension DemoLineAddresses on DemoDocumentHandover {
  /// The lines [sent] of [document], which had the lines [before], with the addresses they keep. With [partyTyped] the
  /// customer's own address was typed with the document, so the copies of it are taken again.
  List<StandaloneLine> linesStored(
    ({String workspaceId, String subjectId, Map<String, Object?> header}) document,
    List<StandaloneLine> sent, {
    required List<StandaloneLine> before,
    required DemoHandoverRefusal refuse,
    bool partyTyped = false,
  }) => [
    for (final (i, line) in sent.indexed)
      line.withDeliveryAddress(switch (line.deliveryAddress) {
        final chosen?
            when document.header[DocumentHandover.modeKey] == DeliveryMode.delivered.wire && line.suppliesGoods =>
          chosen.taken && !(partyTyped && chosen.addressId == null)
              ? before.where((l) => l.lineId == line.lineId).firstOrNull?.deliveryAddress ?? chosen
              : _taken(document.workspaceId, document.subjectId, chosen.addressId) ??
                  refuse('line_${i + 1}_${DocumentHandover.addressFact}'),
        _ => null,
      }),
  ];

  /// The copy of the address [addressId] of [subjectId], or of its own; null when it is not the customer's or is empty.
  HandoverAddress? _taken(String workspaceId, String subjectId, String? addressId) {
    final found = addressesOf(workspaceId, subjectId, addressId: addressId, own: addressId == null);
    return found.refused ? null : HandoverAddress.ofLine(found.addresses?['delivery']);
  }
}

/// Whether [addresses] are a copy the document took, not a choice: they hold the customer's own beside the delivery's.
bool _isTaken(Object? addresses) => addresses is Map && addresses.containsKey('invoice');

/// The address of each of [lines] that says its own, in the shape of the server's `line_addresses`.
Map<String, Object?> demoLineAddressesJson(List<StandaloneLine> lines) => {
  for (final l in lines)
    if ((l.lineId, l.deliveryAddress) case (final id?, final address?))
      id: demoAddressJson(address),
};

/// The copy [address] of a document in the server's shape.
Map<String, Object?> demoAddressJson(HandoverAddress address) => {
  ...address.toWire(),
  'label': address.draft.label,
  'recipient': address.draft.recipient,
  'postal_code': address.draft.postalCode,
  'city': address.draft.city,
  'subdivision': address.draft.subdivision,
  'country_code': address.draft.countryCode,
  'phone': address.draft.phone,
  'note': address.draft.note,
};

/// What a save sends of the header, without the addresses it only read and sends back.
Map<String, Object?> demoHandoverSent(Map<String, Object?> header) =>
    _isTaken(header[DocumentHandover.addressesKey]) ? ({...header}..remove(DocumentHandover.addressesKey)) : header;

/// Whether a document of [header] and [lines] delivers goods and says no address for them.
bool demoDeliveryAddressMissing(Map<String, Object?> header, List<StandaloneLine> lines) =>
    header[DocumentHandover.modeKey] == DeliveryMode.delivered.wire &&
    header[DocumentHandover.addressesKey] == null &&
    lines.any((l) => l.suppliesGoods && l.deliveryAddress == null);
