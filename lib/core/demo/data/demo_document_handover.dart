// SPDX-License-Identifier: AGPL-3.0-or-later
//
// How the goods of a Demo quote or order change hands and where they go, with the server's rules (document_handover_clean,
// document_handover_defaults, document_addresses_set, document_delivery_address_missing, document_tax_place_warning): what
// a new document takes, the choice of an address, and the copy the document keeps.
import 'demo_orders_domain.dart' show DeliveryMode, DocumentHandover, OrderType, StandaloneLine;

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
  const DemoDocumentHandover({required this.goodsDelivered, required this.businessMode, required this.addressesOf});

  /// Whether the space delivers goods; else a new document says nothing of it.
  final bool Function() goodsDelivered;

  /// The way of handing over the space's settings give a new document.
  final DeliveryMode Function() businessMode;
  final DemoDocumentAddresses addressesOf;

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
}

/// Whether [addresses] are a copy the document took, not a choice: they hold the customer's own beside the delivery's.
bool _isTaken(Object? addresses) => addresses is Map && addresses.containsKey('invoice');

/// What a save sends of the header, without the addresses it only read and sends back.
Map<String, Object?> demoHandoverSent(Map<String, Object?> header) =>
    _isTaken(header[DocumentHandover.addressesKey]) ? ({...header}..remove(DocumentHandover.addressesKey)) : header;

/// Whether [lines] hold goods.
bool _holdsGoods(List<StandaloneLine> lines) => lines.any((l) => l.supply == 'goods');

/// Whether a document of [header] and [lines] delivers goods and says no address for them.
bool demoDeliveryAddressMissing(Map<String, Object?> header, List<StandaloneLine> lines) =>
    header[DocumentHandover.modeKey] == DeliveryMode.delivered.wire &&
    header[DocumentHandover.addressesKey] == null &&
    _holdsGoods(lines);

/// Whether the goods of a document of [header] and [lines] go to another country than its customer's.
bool demoTaxPlaceWarning(Map<String, Object?> header, List<StandaloneLine> lines) =>
    switch (header[DocumentHandover.addressesKey]) {
      {'invoice': {'country_code': final Object own}, 'delivery': {'country_code': final Object to}} =>
        own != to && _holdsGoods(lines),
      _ => false,
    };
