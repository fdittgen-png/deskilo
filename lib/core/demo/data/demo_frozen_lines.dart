// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4166, #4623 -- a line of a Demo quote or order as the issuer freezes it when the document is sent or confirmed, and
// the total of such lines. Split from fake_customer_orders.dart, which exports it; both Demo fakes freeze with it.
import '../../../features/money/domain/standalone_invoice.dart';

/// A line of a Demo quote or order as the issuer freezes it when the document
/// is sent or confirmed: the invoice line snapshot (`label`, the exact facts in
/// `commercial`), never the input. Its amounts are worked out at the Demo
/// seller's one rate, half up per line; nothing here is a second tax engine.
/// [l] frozen at [vatPercent] in [currency].
Map<String, Object?> demoFrozenLine(
  StandaloneLine l, {
  required int vatPercent,
  required String currency,
}) {
  final quantity = double.tryParse(l.quantity) ?? 0;
  final price = double.tryParse(l.unitPrice) ?? 0;
  final net = (quantity * price * 100).round();
  final tax = (net * vatPercent / 100).round();
  return {
    'kind': 'service',
    'label': l.description,
    'supply': l.supply,
    'quantity': 1,
    'vat_percent': vatPercent,
    'amount_cents': net + tax,
    'vat_category': 'S',
    'commercial': {
      'version': 1,
      'line_id': l.lineId,
      if (l.serviceId != null) 'service_id': l.serviceId,
      'quantity': l.quantity,
      'unit': {'code': l.unitCode, 'label': l.unitLabel, 'un_ece_code': l.unEceCode},
      'supply': l.supply,
      'unit_price': {
        'amount': l.unitPrice,
        'currency': currency,
        'basis': l.grossPrice ? 'gross' : 'net',
        'base_quantity': l.baseQuantity,
      },
      'tax_facts': {'category': 'S', 'vat_percent': vatPercent},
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

/// The total of frozen lines: the sum of their amounts.
int demoFrozenTotal(List<Map<String, Object?>> frozen) =>
    frozen.fold<int>(0, (sum, l) => sum + (l['amount_cents']! as int));
