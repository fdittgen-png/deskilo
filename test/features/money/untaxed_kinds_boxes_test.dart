// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Each kind of sale without VAT stands in the box its form names: Germany, France and Switzerland, and work on buildings abroad in the
// United Kingdom and Italy. The documents, their payments and the parts the server makes of them are those of
// supabase/tests/database/1475_untaxed_kinds_by_country.sql, read from that file.
import 'dart:io';

import 'package:deskilo/core/vat/tax_reference_active.dart';
import 'package:deskilo/features/money/domain/vat_filing_files.dart';
import 'package:deskilo/features/money/domain/vat_return_documents.dart';
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:deskilo_vat_declaration/deskilo_vat_declaration.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:xml/xml.dart';

import '../../helpers/building_abroad_documents.dart';
import 'support/filing_product.dart';

final _server = File('supabase/tests/database/1475_untaxed_kinds_by_country.sql').readAsStringSync();

/// A line as the server's test writes it: category, what is sold, cents before VAT, rate, country of the building, day of the goods.
InvoiceLine _line(String words) {
  final [category, supply, cents, percent, place, ...delivered] = words.split(' ');
  final net = int.parse(cents);
  final rate = num.parse(percent);
  final gross = (net * (1 + rate / 100)).round();
  return invoiceLineFromSnapshot({
    'kind': 'service',
    'quantity': 1,
    'label': supply,
    'amount_cents': gross,
    'vat_percent': rate,
    'vat_category': category,
    if (supply == 'deposit') 'deposit': {'role': 'asked', 'for': 'general'},
    'commercial': {
      'version': 1,
      'line_id': '00000000-0000-4000-8000-000000000001',
      if (net < 0) 'credits_line_id': '00000000-0000-4000-8000-000000000001',
      'position': 1,
      'description': supply,
      'quantity': '1',
      'unit': {'code': 'hour', 'label': 'h', 'un_ece_code': 'HUR'},
      'unit_price': {'amount': (net.abs() / 100).toStringAsFixed(2), 'currency': 'EUR', 'basis': 'net', 'base_quantity': '1'},
      'supply': supply == 'deposit' ? 'general' : supply,
      'tax_facts': <String, Object?>{'tax_point': ?delivered.firstOrNull},
      'amounts': {'currency': 'EUR', 'net_minor': '$net', 'tax_minor': '${gross - net}', 'gross_minor': '$gross', 'rule': 'half_up_per_line'},
      if (place != '-') 'place_country': place,
      if (supply == 'deposit') 'deposit': {'role': 'asked', 'for': 'general'},
    },
  });
}

/// The document [number] of [day] a business in [seller] made for a customer in [buyer].
Invoice _document(String seller, String number, String day, String buyer, String lines, {bool goodsApart = false}) {
  final sold = [for (final l in lines.split(', ')) _line(l)];
  final total = sold.fold(0, (sum, l) => sum + l.amountCents);
  return Invoice(
    id: number,
    workspaceId: 'ws-1',
    memberId: 'member-1',
    number: number,
    issuedAt: DateTime.parse(day),
    title: number,
    lines: sold,
    totalCents: total,
    currency: 'EUR',
    memberName: 'Party $buyer',
    memberAddress: '',
    workspaceName: 'Party $seller',
    workspaceAddress: '',
    issuerName: 'Ana',
    signature: 'a' * 64,
    sellerParty: abroadParty(seller),
    buyerParty: abroadParty(buyer),
    legalSnapshot: {
      'seller_country': seller,
      if (goodsApart) ...{'vat_exigibility': 'payment', goodsExigibilityKey: goodsAtDelivery},
    },
  );
}

/// The documents every business has in the first quarter, for the one in [seller].
List<Invoice> _quarter(String seller) => [
  for (final m in RegExp(r"^  \('([A-Z-]+)', '([\d-]+)', '(..?)', '([^']+)'\)[,;]$", multiLine: true).allMatches(_server))
    _document(seller, m[1]!, m[2]!, m[3] == '=' ? seller : m[3]!, m[4]!),
];

/// The documents of one country alone, dated by their money and their goods.
final _own = {
  for (final m in RegExp(r"^select pg_temp\.invoice\('(\w\w)', '([^']+)', '([\d-]+)', '(\w\w)', '([^']+)', '([^']+)'\);$", multiLine: true).allMatches(_server))
    (m[1]!, m[2]!): _document(m[1]!, m[2]!, m[3]!, m[4]!, m[5]!, goodsApart: m[6]!.contains('delivery')),
};

/// The payments of [number] of the business in [country], as the server's test records them.
List<TaxPointPayment> _paid(String country, String number) => [
  for (final m in RegExp("\\('$country', '$number', (\\d+), '([\\d-]+)'\\)").allMatches(_server))
    TaxPointPayment(DateTime.parse(m[2]!), int.parse(m[1]!)),
];

/// The tax points of [invoices] of a business in [country], for the return of [of] ('' tells no kinds apart).
List<VatTaxPointAmount> _ledger(Iterable<Invoice> invoices, String country, {String? of}) {
  final instalments = {
    for (final i in invoices)
      if (_paid(country, i.number).isNotEmpty) i.id: _paid(country, i.number),
  };
  return vatTaxPointLedger(
    invoices,
    matches: {
      for (final MapEntry(key: id, value: paid) in instalments.entries)
        id: InvoiceMatch(invoiceId: id, paidCents: paid.fold(0, (s, p) => s + p.cents), resolution: 'exact', matchedAt: paid.last.on),
    },
    instalments: instalments,
    basis: vatTaxPointBasis(country, VatTaxPointOption.invoice, reference: ActiveTaxReference.current).forReturnOf(of ?? country),
    reference: ActiveTaxReference.current,
    dayOf: (at) => DateTime(at.year, at.month, at.day),
  );
}

/// The return of the first quarter of the business in [country].
List<VatDeclarationLine> _return(String country, {String? of}) =>
    vatDeclarationLinesOf(_ledger(_quarter(country), country, of: of), DateTime(2026), DateTime(2026, 3, 31));

/// [lines] as a prepared return.
VatDeclaration _declaration(List<VatDeclarationLine> lines) => VatDeclaration(
  id: 'd',
  workspaceId: 'ws-1',
  periodStart: DateTime(2026),
  periodEnd: DateTime(2026, 3, 31),
  status: 'prepared',
  lines: lines,
  totalNetCents: 0,
  totalVatCents: 0,
  currency: 'EUR',
  invoiceCount: 1,
  createdAt: DateTime.utc(2026, 4),
);

/// The boxes of the form of [country] that hold a base, with the documents behind each, credit notes left out where their sale is there.
Map<String, String> _table(String country) => {
  for (final b in vatBoxDocuments(_declaration(_return(country)), _ledger(_quarter(country), country), country: country, reference: ActiveTaxReference.current))
    if (b.box.hasBase && b.box.netCents != 0) b.box.code: _held(b.box.netCents, _sales(b.documents)),
};

/// What a box holds: its [net] and the numbers of the [sales] behind it, in the order of their names.
String _held(int net, Iterable<String> sales) => '$net ${(sales.toList()..sort()).join(' ')}';

/// The numbers of [documents]; each sale must stand with its credit note, which is then not named.
Set<String> _sales(Iterable<VatTaxPointAmount> documents) {
  final all = {for (final a in documents) a.invoiceId};
  final sales = {for (final n in all) if (!n.endsWith('-C')) n};
  expect(all, {for (final n in sales) ...{n, '$n-C'}}, reason: 'each sale with its credit note');
  return sales;
}

/// The net of each box of the form of [country] for [lines].
Map<String, int> _boxes(String country, List<VatDeclarationLine> lines) => {
  for (final b in vatFormBoxes(country, lines, periodEnd: DateTime(2026, 3, 31), reference: ActiveTaxReference.current)) b.code: b.netCents,
};

/// The return line of [net] without VAT in [category], as the server stores it.
VatDeclarationLine _stored(String category, int net) =>
    VatDeclarationLine(percent: 0, category: category, grossCents: net, netCents: net, vatCents: 0, invoiceCount: 1);

/// The electronic file of [country] for [lines].
String _file(String country, String vatId, List<VatDeclarationLine> lines) => productFile(
  _declaration(lines),
  VatFilingParty(countryCode: country, name: 'Party', street: 'Street 1', postalCode: '10115', city: 'City', vatId: vatId, legalId: country == 'FR' ? '30326504500014' : ''),
  facts: const VatFilingFacts(taxNumber: '21/815/08150'),
  now: DateTime.utc(2026, 4, 2),
).text;

/// What a box holds that counts every document of the first quarter.
const _all = '131400 BUILDING BUILDING-OUT EXEMPT GOODS-OUT GOODS-UNION HOME SERVICE-OUT SERVICE-UNION ZERO';

void main() {
  test('Germany: each kind stands in its Kennzahl with the documents behind it', () {
    expect(_table('DE'), {
      'Kz 43': '36000 GOODS-OUT',
      'Kz 41': '13500 GOODS-UNION',
      'Kz 21': '10800 SERVICE-UNION',
      'Kz 45': '55800 BUILDING BUILDING-OUT SERVICE-OUT',
      'Kz 60': '8100 HOME',
      'Kz 48': '4500 EXEMPT',
      'Kz 87': '2700 ZERO',
    });
  });

  test('France: each kind stands in its line with the documents behind it', () {
    expect(_table('FR'), {
      'E1': '36000 GOODS-OUT',
      'F2': '13500 GOODS-UNION',
      'E2': '81900 BUILDING BUILDING-OUT EXEMPT HOME SERVICE-OUT SERVICE-UNION ZERO',
    });
  });

  test('Switzerland: each kind stands in its Ziffer, and work abroad in the turnover and its deductions', () {
    final table = _table('CH');
    expect({for (final code in ['200', '220', '221', '230']) code: table[code]}, {
      '200': _all,
      '220': '38700 GOODS-OUT ZERO',
      '221': '88200 BUILDING BUILDING-OUT GOODS-UNION HOME SERVICE-OUT SERVICE-UNION',
      '230': '4500 EXEMPT',
    });
    final boxes = _boxes('CH', _return('CH'));
    expect((boxes['289'], boxes['299']), (131400, 0));
  });

  test('the United Kingdom and Italy count work on buildings abroad in their total', () {
    expect(_table('GB'), {'Box 6': _all});
    expect(_table('IT'), {'VP2': _all});
  });

  test('the return of the app is the one of the server', () {
    final expected = {
      for (final m in RegExp(r"pg_temp\.returned\('(\w\w)', '2026-01-01', '2026-03-31'\), '([^']+)'").allMatches(_server)) m[1]!: m[2]!,
    };
    expect(expected.keys, ['DE', 'FR', 'CH', 'GB', 'IT']);
    expect(_quarter('DE'), hasLength(18));
    expect({
      for (final country in expected.keys) country: [for (final l in _return(country)) '${l.category} ${l.netCents}'].join(', '),
    }, expected);
  });

  test('goods on their day and the rest with the money: the parts are those of the server', () {
    final expected = {
      for (final m in RegExp(r"pg_temp\.parts\('(\w\w)', '([^']+)'\), '([^']+)'").allMatches(_server)) (m[1]!, m[2]!): m[3]!,
    };
    expect(expected.keys.toSet(), _own.keys.toSet());
    expect({
      for (final key in expected.keys) key: _parts(_own[key]!, key.$1),
    }, expected);
  });

  test('the kinds never change what a document comes to on a day at a rate', () {
    Map<String, (int, int)> sums(String country, String of) {
      final out = <String, (int, int)>{};
      final own = [for (final MapEntry(:key, :value) in _own.entries) if (key.$1 == country) value];
      for (final a in _ledger([..._quarter(country), ...own], country, of: of)) {
        final key = '${a.invoiceId} ${a.on} ${a.percent}';
        final (gross, net) = out[key] ?? (0, 0);
        out[key] = (gross + a.grossCents, net + a.netCents);
      }
      return out;
    }

    for (final country in ['DE', 'FR', 'CH', 'GB', 'IT']) {
      expect(sums(country, country), sums(country, ''), reason: country);
    }
  });

  test('ELSTER writes each Kennzahl of the form', () {
    final xml = XmlDocument.parse(_file('DE', 'DE123456789', _return('DE')));
    String? kz(String key) => xml.descendantElements.where((e) => e.name.local == key).firstOrNull?.innerText;
    expect({for (final key in ['Kz41', 'Kz43', 'Kz45', 'Kz21', 'Kz48', 'Kz60', 'Kz87']) key: kz(key)}, {
      'Kz41': '135',
      'Kz43': '360',
      'Kz45': '558',
      'Kz21': '108',
      'Kz48': '45',
      'Kz60': '81',
      'Kz87': '27',
    });
  });

  test('the CA3 file writes each line of the form with its code', () {
    final text = _file('FR', 'FR40303265045', _return('FR'));
    for (final (code, key, euros) in [('E1', '0032', 360), ('F2', '0034', 135), ('E2', '0033', 819)]) {
      expect(text, matches(RegExp("LIN\\+\\d+\\+\\+$code:$key:ZZ'\\nMOA\\+125:$euros'")), reason: code);
    }
  });

  test('the Swiss file places each kind as the form does, and leaves out work stored in no box', () {
    Map<String, String?> turnover(List<VatDeclarationLine> lines) {
      final xml = XmlDocument.parse(_file('CH', 'CHE-109.322.551 MWST', lines));
      String? at(String name) => xml.descendantElements.where((e) => e.name.local == name).firstOrNull?.innerText;
      expect(at('suppliesPerTaxRate'), isNull, reason: 'nothing here is taxed');
      return {
        for (final name in ['totalConsideration', 'suppliesToForeignCountries', 'suppliesAbroad', 'suppliesExemptFromTax']) name: at(name),
      };
    }

    expect(turnover(_return('CH')), {
      'totalConsideration': '1314.00',
      'suppliesToForeignCountries': '387.00',
      'suppliesAbroad': '882.00',
      'suppliesExemptFromTax': '45.00',
    });
    expect(turnover([_stored('G', 5000), _stored('abroad', 33300)]), {
      'totalConsideration': '50.00',
      'suppliesToForeignCountries': '50.00',
      'suppliesAbroad': null,
      'suppliesExemptFromTax': null,
    });
  });

  test('a return stored before the kinds were apart keeps its boxes', () {
    Map<String, int> boxes(String country) => {
      for (final MapEntry(:key, :value)
          in _boxes(country, [_stored('AE', 32400), _stored('G', 58500), _stored('O', 100), _stored('Z', 2700), _stored('E', 4500), _stored('abroad', 33300)]).entries)
        if (value != 0) key: value,
    };
    expect(boxes('DE'), {'Kz 21': 32400, 'Kz 45': 58600, 'Kz 43': 2700, 'Kz 48': 4500});
    expect(boxes('FR'), {'E1': 58500, 'E2': 39700});
    expect(boxes('CH'), {'200': 98200, '220': 61200, '221': 32500, '230': 4500, '289': 98200});
    expect(boxes('GB'), {'Box 6': 98200});
    expect(boxes('IT'), {'VP2': 98200});
  });

  test('the forms of the other countries tell nothing apart, Canada with them', () {
    expect([for (final c in ['AT', 'BE', 'CA', 'CH', 'DE', 'ES', 'FR', 'GB', 'IE', 'IT', 'PL', 'RO', 'US']) if (vatUntaxedKindNamesOf(c) != null) c], [
      'CH',
      'DE',
      'ES',
      'FR',
      'GB',
      'IT',
    ]);
  });
}

/// The parts of [invoice] of a business in [country] in the words of the server's test.
String _parts(Invoice invoice, String country) {
  final parts = _ledger([invoice], country)
    ..sort((a, b) {
      if (a.on != b.on) return a.on.compareTo(b.on);
      return a.percent != b.percent ? b.percent.compareTo(a.percent) : a.returnCategory.compareTo(b.returnCategory);
    });
  return [
    for (final a in parts)
      '${a.on.toIso8601String().substring(0, 10)} ${a.percent.round()} '
          '${a.returnCategory.isEmpty ? 'S' : a.returnCategory} ${a.grossCents} ${a.netCents}',
  ].join(', ');
}
