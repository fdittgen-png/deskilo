// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4165 / #4718 -- the standalone invoice's pure rules, as the server computes them (0820): a line frozen from exact
// decimals at its rate, half away from zero in the currency's minor unit; the preview's totals per rate; the VAT
// breakdown frozen with a document (1043); and a credit line taken from what is left of an invoice line.
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';

import 'demo_invoice_goods.dart';
import 'demo_standalone_domain.dart';

/// [quantity] of [itemId] in [unit], counted in the item's inventory unit when [goods] defines the conversion.
ExactQuantity _inventory(
  DemoInvoiceGoods? goods,
  String itemId,
  String unit,
  ExactQuantity quantity,
) => goods?.inInventoryUnit(itemId, unit, quantity) ?? quantity;

/// What line [n] of a draft lacks to be frozen, by the server's keys.
List<String> _lineMissing(
  int n,
  StandaloneLine l,
  DemoInvoiceGoods? goods,
  ({bool quantity, bool price, bool base}) parsed,
) {
  final missing = <String>[
    if (l.description.isEmpty) 'line_${n}_description',
    if (!parsed.quantity) 'line_${n}_quantity',
    if (!parsed.price) 'line_${n}_unit_price',
    if (!parsed.base) 'line_${n}_base_quantity',
    if (!l.sellsIsKnown) 'line_${n}_sells',
  ];
  final sells = l.supply == 'goods';
  if (sells && goods == null) {
    missing.add('line_${n}_goods_off');
  } else if (sells && (l.itemId == null || !goods!.sells(l.itemId!))) {
    missing.add('line_${n}_item');
  } else if (sells &&
      parsed.quantity &&
      goods!.inInventoryUnit(
            l.itemId!,
            l.unitCode,
            ExactQuantity.parse(l.quantity),
          ) ==
          null) {
    // a unit the item has no defined conversion from (0942: `unit`), never read as one
    missing.add('line_${n}_unit');
  } else if (!sells && l.supply != 'general' && l.supply != 'property') {
    missing.add('line_${n}_supply');
  }
  return missing;
}

/// How a line is taxed: the category its buyer or its building decides, empty for the seller's own VAT, and the country of a
/// building abroad, empty for none.
typedef DemoLineVat = ({String category, String place});

/// What [l] comes to in minor units of [currency] at [percent] VAT, before and with it: quantity times price over the base
/// quantity, half away from zero, and the VAT taken out of a price that includes it. Null where a number cannot be read.
({int net, int gross})? demoLineAmounts(StandaloneLine l, num percent, {required String currency}) {
  final q = parseCommercialDecimal(l.quantity, positive: false).value?.value;
  final price = parseCommercialDecimal(l.unitPrice, positive: false).value?.value;
  final base = parseCommercialDecimal(l.baseQuantity).value?.value;
  if (q == null || price == null || base == null) return null;
  final num = q.units * price.units * BigInt.from(10).pow(Currencies.minorDigits(currency)) * base.denominator;
  final den = q.denominator * price.denominator * base.units;
  final half = num.isNegative ? -den : den;
  final amount = ((num * BigInt.two + half) ~/ (den * BigInt.two)).toInt();
  if (!l.grossPrice) return (net: amount, gross: amount + (amount * percent / 100).round());
  return (net: (amount * 100.0 / (100 + percent)).round(), gross: amount);
}

/// Line [n] frozen at [rate] in [currency], or the facts it lacks; a category in [vat] the buyer decides (#4855: reverse
/// charge, export, exempt) freezes it at no tax, as the issuer does.
({Map<String, Object?>? line, List<String> missing}) demoStandaloneLine(
  int n,
  StandaloneLine l,
  double rate, {
  required String currency,
  required DemoInvoiceGoods? goods,
  DemoLineVat vat = (category: '', place: ''),
}) {
  final (:category, :place) = vat;
  final percent = category.isEmpty ? rate : 0.0;
  final qty = parseCommercialDecimal(l.quantity);
  final price = parseCommercialDecimal(l.unitPrice, positive: false);
  final base = parseCommercialDecimal(l.baseQuantity);
  final missing = _lineMissing(n, l, goods, (
    quantity: qty.value != null,
    price: price.value != null,
    base: base.value != null,
  ));
  if (missing.isNotEmpty) return (line: null, missing: missing);
  final (:net, :gross) = demoLineAmounts(l, percent, currency: currency)!;
  final sells = l.supply == 'goods';
  return (
    missing: const [],
    line: {
      'kind': sells ? 'goods' : 'service',
      'label': l.description,
      'quantity': 1,
      'amount_cents': gross,
      'vat_percent': percent,
      'vat_category': category.isEmpty ? 'S' : category,
      'supply': l.supply,
      if (l.textFacts != null) 'text': l.textFacts,
      if (sells) 'stock': {'item_id': l.itemId},
      'commercial': {
        'version': 1,
        'line_id': l.lineId,
        if (l.serviceId != null) 'service_id': l.serviceId,
        'sells': ?l.frozenSells,
        if (place.isNotEmpty) 'place_country': place,
        if (l.reservationChargeId != null) 'reservation_charge_id': l.reservationChargeId,
        'quantity': qty.value!.text,
        'unit': {
          'code': l.unitCode,
          'un_ece_code': l.unEceCode,
          'label': l.unitLabel,
        },
        'unit_price': {
          'amount': price.value!.text,
          'currency': currency,
          'basis': l.grossPrice ? 'gross' : 'net',
          'base_quantity': base.value!.text,
        },
        'supply': l.supply,
        'tax_facts': <String, Object?>{},
        'amounts': {
          'currency': currency,
          'net_minor': '$net',
          'tax_minor': '${gross - net}',
          'gross_minor': '$gross',
          'rule': 'half_up_per_line',
        },
      },
    },
  );
}

/// The preview of the frozen [lines]: the lines, their totals per rate and category, the total.
Map<String, Object?> demoStandalonePreview(
  List<Map<String, Object?>> lines,
  String currency,
) {
  final byRate = <(double, String), List<int>>{};
  for (final l in lines) {
    final a = (l['commercial']! as Map)['amounts']! as Map;
    final s = byRate.putIfAbsent(
      ((l['vat_percent']! as num).toDouble(), l['vat_category']! as String),
      () => [0, 0],
    );
    s[0] += int.parse(a['net_minor']! as String);
    s[1] += int.parse(a['gross_minor']! as String);
  }
  return {
    'lines': lines,
    'vat_totals': [
      for (final e in byRate.entries)
        {
          'percent': e.key.$1,
          'category': e.key.$2,
          'net_cents': e.value[0],
          'gross_cents': e.value[1],
          'vat_cents': e.value[1] - e.value[0],
        },
    ],
    'total_cents': lines.fold<int>(
      0,
      (s, l) => s + (l['amount_cents']! as int),
    ),
    'currency': currency,
  };
}

/// The goods lines of [lines]: their number on the invoice, the item and the exact quantity, counted in the item's
/// inventory unit: a carton of 12 leaves 12 pieces (0942 stock_to_inventory).
List<DemoSoldLine> demoSoldLines(
  List<StandaloneLine> lines,
  DemoInvoiceGoods? goods,
) => [
  for (final (i, l) in lines.indexed)
    if (l.supply == 'goods' && l.itemId != null)
      (
        n: i + 1,
        itemId: l.itemId!,
        quantity: _inventory(
          goods,
          l.itemId!,
          l.unitCode,
          ExactQuantity.parse(l.quantity),
        ),
      ),
];

/// The VAT breakdown the server freezes with a document: its lines' frozen amounts summed per rate and category,
/// the highest rate first (1043:327-340).
List<InvoiceVatTotal> demoVatTotalsOf(List<InvoiceLine> lines) {
  final by = <(double, String), List<int>>{};
  for (final l in lines) {
    final a = (l.commercial! as CommercialLineV1).amounts;
    final s = by.putIfAbsent((l.vatPercent, l.vatCategory), () => [0, 0]);
    s[0] += a.netMinor;
    s[1] += a.grossMinor;
  }
  final keys = by.keys.toList()
    ..sort(
      (x, y) => y.$1 != x.$1 ? y.$1.compareTo(x.$1) : x.$2.compareTo(y.$2),
    );
  return [
    for (final k in keys)
      InvoiceVatTotal(
        percent: k.$1,
        category: k.$2,
        netCents: by[k]![0],
        grossCents: by[k]![1],
        vatCents: by[k]![1] - by[k]![0],
      ),
  ];
}

/// What a requested quantity lacks for [line]: `quantity` (not a positive decimal), `quantity_over`, or null.
String? demoCreditProblem(CreditableLine line, String quantity) =>
    switch (creditQuantityProblem(line, quantity)) {
      CreditQuantityProblem.overLeft => 'quantity_over',
      null when quantity.trim().isNotEmpty => null,
      _ => 'quantity',
    };

/// The gross the live credit notes among [invoices] already took from [line] (positive).
int demoCreditedGross(CreditableLine line, Iterable<Invoice> invoices) {
  final c = line.line.commercial! as CommercialLineV1;
  var taken = 0;
  for (final credit in invoices.where(
    (i) => i.creditOfInvoiceId != null && !i.isVoided,
  )) {
    for (final l in credit.lines) {
      if (l.commercial case final CommercialLineV1 cl
          when cl.creditsLineId == c.lineId) {
        taken -= l.amountCents;
      }
    }
  }
  return taken;
}

/// The credit line: the invoice line at [quantity], negated; the last of a line takes exactly what is left of it,
/// [creditedGross] being what the earlier credits took.
InvoiceLine demoCreditLine(
  CreditableLine line,
  ExactQuantity quantity,
  String requestId,
  int Function() creditedGross,
) {
  final c = line.line.commercial! as CommercialLineV1;
  final whole = ExactQuantity.parse(c.quantity.text);
  final gross = quantity == line.left
      ? c.amounts.grossMinor - creditedGross()
      : (c.amounts.grossMinor * quantity.micro.toInt() / whole.micro.toInt())
            .round();
  final net =
      (gross *
              c.amounts.netMinor /
              (c.amounts.grossMinor == 0 ? 1 : c.amounts.grossMinor))
          .round();
  return line.line.copyWith(
    amountCents: -gross,
    commercial: CommercialLineV1(
      lineId: 'demo-credit-$requestId-${c.lineId}',
      creditsLineId: c.lineId,
      quantity: parseCommercialDecimal(quantity.text).value!,
      unit: c.unit,
      unitPrice: c.unitPrice,
      supply: c.supply,
      amounts: CommercialAmounts(
        currency: c.amounts.currency,
        netMinor: -net,
        taxMinor: net - gross,
        grossMinor: -gross,
        rule: c.amounts.rule,
      ),
      itemId: c.itemId,
      deposit: c.deposit,
    ),
  );
}
