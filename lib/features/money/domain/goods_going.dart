// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Where the goods of a quote or an order go while its form is filled in: what the server will copy when the document is
// saved (document_addresses_set, document_line_destination), read from the choices as they stand.
import 'customer_address.dart';
import 'document_handover.dart';
import 'goods_abroad.dart';
import 'standalone_line.dart';

/// Where the goods of each goods line of [lines] go. [handover] is the document's choice, [mode] how its goods change hands,
/// also when it does not say so itself, and [addresses] the customer's saved ones. Goods that are not delivered change hands
/// in the country they leave, unless the document says where the customer takes them.
List<GoodsGoing> goodsGoing(
  Iterable<StandaloneLine> lines, {
  required DocumentHandover handover,
  required DeliveryMode? mode,
  required List<CustomerAddress> addresses,
  required GoodsAbroadFacts facts,
}) {
  final collected = handover.collectedTo;
  final here = (to: collected.isEmpty ? facts.fromCountry : collected, addressId: null);
  // with no address chosen the server takes the one marked for deliveries, else the customer's own
  final chosen =
      handover.delivery ??
      HandoverAddress(addressId: addresses.where((a) => !a.archived && a.draft.defaultForDelivery).firstOrNull?.id);
  return [
    for (final line in lines)
      if (line.suppliesGoods)
        if (mode == DeliveryMode.delivered) _to(line.deliveryAddress ?? chosen, addresses, facts.customerCountry) else here,
  ];
}

/// Where goods for [address] go. A country that was missing when the address was taken is read again, as the server does.
GoodsGoing _to(HandoverAddress address, List<CustomerAddress> addresses, String customerCountry) {
  final id = address.addressId;
  if (address.taken && !address.countryAssumed && address.draft.countryCode.isNotEmpty) {
    return (to: address.draft.countryCode, addressId: id);
  }
  if (id == null) return (to: customerCountry, addressId: null);
  // an archived address stays with a document that took it, and is given to no other
  final saved = addresses.where((a) => a.id == id && (address.taken || !a.archived)).firstOrNull;
  return (to: saved?.draft.countryCode, addressId: id);
}
