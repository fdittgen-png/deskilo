// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Where the goods of a document go line by line, and the deliveries that makes of them: one delivery goes to one address.
// The server decides again (goods_delivery_destination) and refuses a delivery to two.
import 'document_handover.dart';
import 'goods_delivery.dart' show DeliverableLine;
import 'standalone_invoice.dart' show StandaloneLine;

/// The address each goods line of [lines] goes to, by its identity: its own, else the one of the document ([handover]).
/// A line is missing when no address is said, as in a document whose goods are not delivered.
Map<String, HandoverAddress> lineDestinations(DocumentHandover handover, Iterable<StandaloneLine> lines) => {
  if (handover.mode == DeliveryMode.delivered)
    for (final l in lines)
      if (l.lineId case final id? when l.suppliesGoods) id: ?(l.deliveryAddress ?? handover.delivery),
};

/// The lines that leave together, and the address they go to; null when none is said.
typedef DeliveryGroup = ({HandoverAddress? to, List<DeliverableLine> lines});

/// The lines [open] by the place they go to ([destinations]), in the order the places first come up.
List<DeliveryGroup> deliveryGroups(List<DeliverableLine> open, Map<String, HandoverAddress> destinations) {
  final byPlace = <String?, DeliveryGroup>{};
  for (final line in open) {
    final to = destinations[line.lineId];
    (byPlace[to?.place] ??= (to: to, lines: [])).lines.add(line);
  }
  return byPlace.values.toList();
}
