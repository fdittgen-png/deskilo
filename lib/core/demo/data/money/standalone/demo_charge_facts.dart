// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What an invoice of the Demo says of its delivery charges, by the server's rules (`invoice_charge_fact`,
// `invoice_charges_settled`): each names its code and whether it goes with the goods of the same invoice.
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart' show uncl5305ReverseCharge;
import 'package:meta/meta.dart';

import 'demo_standalone_domain.dart';

/// The `charge` of the invoice line made from [line], one of the typed [lines]; null for a line that is no charge. It goes with
/// the goods only where the document has some: beside services alone it is one more service.
@visibleForTesting
Map<String, Object?>? demoChargeFact(StandaloneLine line, Iterable<StandaloneLine> lines) {
  final charge = line.charge;
  if (charge == null || line.supply != 'general') return null;
  final follows = charge.goesWith != ChargeGoesWith.service && lines.any((l) => l.suppliesGoods);
  return {'code': charge.code, 'with': (follows ? ChargeGoesWith.goods : ChargeGoesWith.service).wire};
}

/// The [frozen] line made from [line], one of the typed [lines], with what it says of its charge; one that is no charge as it is.
Map<String, Object?> demoWithCharge(Map<String, Object?> frozen, StandaloneLine line, Iterable<StandaloneLine> lines) {
  final charge = demoChargeFact(line, lines);
  if (charge == null) return frozen;
  return {
    ...frozen,
    'commercial': {...(frozen['commercial']! as Map).cast<String, Object?>(), 'charge': charge},
  };
}

/// Whether the frozen [line] of a quote is a charge that goes with the goods, as its typed line among [typed] says.
bool demoChargeOfGoods(Map<Object?, Object?> line, List<StandaloneLine> typed) {
  final own = typed.where((t) => t.lineId != null && t.lineId == line['line_id']).firstOrNull;
  return own != null && demoChargeFact(own, typed)?['with'] == ChargeGoesWith.goods.wire;
}

/// The frozen [lines] of an invoice that takes off the [deposit] lines. Its charges are services after all where all its goods are
/// materials of work on a building abroad, and where the deposit does not say that its charges counted as goods: it would be
/// taken off another kind than it was asked for.
List<Map<String, Object?>> demoChargesSettled(List<Map<String, Object?>> lines, List<Map<String, Object?>> deposit) {
  Map<Object?, Object?> facts(Map<String, Object?> l) => l['commercial']! as Map;
  // as `InvoiceLine.isWorkAbroad` reads a line
  bool abroad(Map<String, Object?> l) =>
      const {uncl5305ReverseCharge, 'G'}.contains(l['vat_category']) && '${facts(l)['place_country'] ?? ''}'.isNotEmpty;
  final goods = lines.any((l) => facts(l)['supply'] == 'goods' && !abroad(l));
  final counted = deposit.every((l) => (facts(l)['deposit'] as Map?)?['charges'] == ChargeGoesWith.goods.wire);
  if (goods && counted) return lines;
  return [
    for (final l in lines)
      if (facts(l)['charge'] case final Map<Object?, Object?> charge)
        {
          ...l,
          'commercial': {
            ...facts(l).cast<String, Object?>(),
            'charge': {...charge.cast<String, Object?>(), 'with': ChargeGoesWith.service.wire},
          },
        }
      else
        l,
  ];
}
