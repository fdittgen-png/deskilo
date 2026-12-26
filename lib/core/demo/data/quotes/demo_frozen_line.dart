// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4166 -- a line of a Demo quote or order frozen as the issuer freezes it (moved out of fake_customer_orders.dart).
import 'demo_quotes_domain.dart' show StandaloneLine;

/// A line of a Demo quote or order as the issuer freezes it when the document
/// is sent or confirmed: the invoice line snapshot (`label`, the exact facts in
/// `commercial`), never the input. Its amounts are worked out at the Demo
/// seller's one rate, half up per line; nothing here is a second tax engine.
/// [l] frozen at [vatPercent] in [currency]; a [category] the buyer decides (#4855: reverse charge, export, exempt)
/// freezes it at no tax, as the issuer does.
Map<String, Object?> demoFrozenLine(
  StandaloneLine l, {
  required int vatPercent,
  required String currency,
  String category = '',
}) {
  final quantity = double.tryParse(l.quantity) ?? 0;
  final price = double.tryParse(l.unitPrice) ?? 0;
  final net = (quantity * price * 100).round();
  final percent = category.isEmpty ? vatPercent : 0;
  final tax = (net * percent / 100).round();
  final frozenCategory = category.isEmpty ? 'S' : category;
  return {
    'kind': 'service',
    'label': l.description,
    'supply': l.supply,
    // the item it sells, beside the commercial facts as the server keeps it
    if (l.itemId != null) 'stock': {'item_id': l.itemId, 'variant_id': ?l.variantId},
    'quantity': 1,
    'vat_percent': percent,
    'amount_cents': net + tax,
    'vat_category': frozenCategory,
    'commercial': {
      'version': 1,
      'line_id': l.lineId,
      if (l.serviceId != null) 'service_id': l.serviceId,
      'sells': ?l.frozenSells,
      'quantity': l.quantity,
      'unit': {'code': l.unitCode, 'label': l.unitLabel, 'un_ece_code': l.unEceCode},
      'supply': l.supply,
      'unit_price': {
        'amount': l.unitPrice,
        'currency': currency,
        'basis': l.grossPrice ? 'gross' : 'net',
        'base_quantity': l.baseQuantity,
      },
      'tax_facts': {'category': frozenCategory, 'vat_percent': percent},
      'amounts': {
        'currency': currency,
        'net_minor': '$net',
        'tax_minor': '$tax',
        'gross_minor': '${net + tax}',
        'rule': 'half_up_per_line',
      },
    },
  };
}

/// The VAT of frozen lines per rate and category, as the issuer freezes it.
List<Map<String, Object?>> demoFrozenVatTotals(List<Map<String, Object?>> frozen) {
  final groups = <(num, String), ({int net, int gross})>{};
  for (final l in frozen) {
    final amounts = (l['commercial']! as Map)['amounts']! as Map;
    final key = (l['vat_percent']! as num, l['vat_category']! as String);
    final sum = groups[key] ?? (net: 0, gross: 0);
    groups[key] = (
      net: sum.net + int.parse(amounts['net_minor']! as String),
      gross: sum.gross + int.parse(amounts['gross_minor']! as String),
    );
  }
  return [
    for (final MapEntry(key: (percent, category), value: sum) in groups.entries)
      {
        'percent': percent,
        'category': category,
        'net_cents': sum.net,
        'gross_cents': sum.gross,
        'vat_cents': sum.gross - sum.net,
      },
  ];
}

/// The total of frozen lines: the sum of their amounts.
int demoFrozenTotal(List<Map<String, Object?>> frozen) =>
    frozen.fold<int>(0, (sum, l) => sum + (l['amount_cents']! as int));
