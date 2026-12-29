// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #2354 — the recapitulative statement (EU sales list) sums, per month and
// customer VAT number, only what was reverse-charged (category AE) on
// issued, not voided documents; desks at domestic VAT never appear.
import 'package:deskilo/core/vat/tax_reference_active.dart';
import 'package:deskilo/features/money/domain/recapitulative_statement.dart';
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:flutter_test/flutter_test.dart';

Invoice _invoice(
  String id,
  DateTime issued, {
  List<InvoiceVatTotal> vat = const [],
  String vatId = 'DE 123 456 789',
  String country = 'DE',
  bool voided = false,
  List<InvoiceLine> lines = const [],
  int total = 0,
}) => Invoice(
  id: id,
  workspaceId: 'ws-1',
  memberId: 'member-1',
  number: 'INV-$id',
  issuedAt: issued,
  period: '2026-09',
  title: 'INV-$id',
  lines: lines,
  totalCents: total,
  currency: 'EUR',
  memberName: 'Kunde',
  memberAddress: '',
  workspaceName: 'Demo',
  workspaceAddress: '',
  issuerName: '',
  signature: '',
  vatTotals: vat,
  voidedAt: voided ? issued : null,
  buyerParty: InvoiceParty(
    name: 'Kunde',
    company: 'Kunde GmbH',
    country: country,
    vatId: vatId,
  ),
);

const _ae1500 = InvoiceVatTotal(
  percent: 0,
  category: 'AE',
  grossCents: 1500,
  netCents: 1500,
  vatCents: 0,
);
const _s3500 = InvoiceVatTotal(
  percent: 20,
  category: 'S',
  grossCents: 3500,
  netCents: 2917,
  vatCents: 583,
);

/// A reverse-charged line of [cents], as the server freezes it: work on a building in [place], or a general service without one.
InvoiceLine _reverseCharged(int cents, {String? place}) => invoiceLineFromSnapshot({
  'kind': 'service',
  'label': 'Work',
  'quantity': 1,
  'amount_cents': cents,
  'vat_percent': 0,
  'vat_category': 'AE',
  'supply': place == null ? 'general' : 'property',
  'commercial': {
    'version': 1,
    'line_id': '00000000-0000-4000-8000-000000000001',
    'quantity': '1',
    'unit': {'code': 'hour', 'label': 'h', 'un_ece_code': 'HUR'},
    'unit_price': {'amount': '10', 'currency': 'EUR', 'basis': 'net', 'base_quantity': '1'},
    'supply': place == null ? 'general' : 'property',
    'tax_facts': <String, Object?>{},
    'amounts': {
      'currency': 'EUR',
      'net_minor': '$cents',
      'tax_minor': '0',
      'gross_minor': '$cents',
      'rule': 'half_up_per_line',
    },
    'place_country': ?place,
  },
});

/// A line of goods sold inside the Union for [cents], stated on [day], as the server freezes it.
InvoiceLine _unionGoods(int cents, {required String day}) => invoiceLineFromSnapshot({
  'kind': 'service',
  'label': 'Mugs',
  'quantity': 1,
  'amount_cents': cents,
  'vat_percent': 0,
  'vat_category': 'K',
  'commercial': {
    'version': 1,
    'line_id': '00000000-0000-4000-8000-000000000002',
    'quantity': cents < 0 ? '-1' : '1',
    'unit': {'code': 'piece', 'label': 'pc', 'un_ece_code': 'C62'},
    'unit_price': {'amount': '10', 'currency': 'EUR', 'basis': 'net', 'base_quantity': '1'},
    'supply': 'goods',
    'tax_facts': {
      'free_of_vat': {'kind': 'union', 'from': 'FR', 'to': 'DE', 'sender': 'business', 'delivered_on': day, 'day': day},
    },
    'amounts': {'currency': 'EUR', 'net_minor': '$cents', 'tax_minor': '0', 'gross_minor': '$cents'},
  },
});

/// The total of reverse-charged lines that come to [cents].
InvoiceVatTotal _reverseTotal(int cents) =>
    InvoiceVatTotal(percent: 0, category: 'AE', grossCents: cents, netCents: cents, vatCents: 0);

void main() {
  test('work on a building abroad is not on the list, the general service beside it is', () {
    final lines = recapitulativeStatement(
      [
        _invoice('mixed', DateTime(2026, 9, 3), vat: [_reverseTotal(2500)], lines: [_reverseCharged(1500), _reverseCharged(1000, place: 'DE')]),
        _invoice('building', DateTime(2026, 9, 4), vat: [_reverseTotal(4000)], lines: [_reverseCharged(4000, place: 'AT')]),
      ],
      from: DateTime(2026, 9),
      to: DateTime(2026, 10),
      reference: ActiveTaxReference.current,
    );
    expect(lines.single.netCents, 1500);
    expect(lines.single.invoices, 1);
  });

  test('the country of the building survives the reading and the writing of a line', () {
    final line = _reverseCharged(1000, place: 'DE').commercial! as CommercialLineV1;
    expect(line.placeCountry, 'DE');
    expect(line.toJson()['place_country'], 'DE');
    final without = _reverseCharged(1000).commercial! as CommercialLineV1;
    expect(without.toJson(), isNot(contains('place_country')));
  });

  final from = DateTime(2026, 9);
  final to = DateTime(2026, 10);

  test('goods stand beside services, each on its own day, and a credit note takes off in its own month', () {
    final invoices = [
      // issued in October, stated on the last day September allows
      _invoice('late', DateTime(2026, 10, 20), lines: [_unionGoods(3000, day: '2026-09-15')]),
      _invoice('both', DateTime(2026, 9, 20), vat: [_reverseTotal(2000)], lines: [_reverseCharged(2000), _unionGoods(1000, day: '2026-09-20'), _unionGoods(500, day: '2026-09-20')]),
      _invoice('back', DateTime(2026, 9, 25), total: -400, lines: [_unionGoods(-400, day: '2026-08-10')]),
      _invoice('gone', DateTime(2026, 9, 26), voided: true, lines: [_unionGoods(9000, day: '2026-09-26')]),
      _invoice('next', DateTime(2026, 9, 27), lines: [_unionGoods(7000, day: '2026-10-01')]),
    ];
    List<Object> of(DateTime from, DateTime to) => [
      for (final l in recapitulativeStatement(invoices, from: from, to: to, reference: ActiveTaxReference.current))
        (l.period, l.kind, l.netCents, l.invoices),
    ];
    expect(of(from, to), [('2026-09', RecapitulativeKind.goods, 4100, 3), ('2026-09', RecapitulativeKind.services, 2000, 1)]);
    expect(of(to, DateTime(2026, 11)), [('2026-10', RecapitulativeKind.goods, 7000, 1)]);
  });

  test('the CSV says goods or services in its last column', () {
    final csv = recapitulativeCsv(recapitulativeStatement(
      [_invoice('g', DateTime(2026, 9, 3), lines: [_unionGoods(1505, day: '2026-09-03')])],
      from: from, to: to, reference: ActiveTaxReference.current));
    expect(csv, endsWith('2026-09,DE,123456789,Kunde GmbH,15.05,1,goods\r\n'));
  });

  test('only reverse-charged amounts, per month and customer number', () {
    final lines = recapitulativeStatement(
      [
        _invoice('1', DateTime(2026, 9, 3), vat: const [_s3500, _ae1500]),
        _invoice(
          '2',
          DateTime(2026, 9, 20),
          vat: const [_ae1500],
          vatId: 'DE123456789',
        ),
        _invoice('3', DateTime(2026, 9, 21), vat: const [_s3500]),
        _invoice(
          '4',
          DateTime(2026, 9, 22),
          vat: const [_ae1500],
          voided: true,
        ),
        _invoice('5', DateTime(2026, 10), vat: const [_ae1500]),
      ],
      from: from,
      to: to, reference: ActiveTaxReference.current,
    );
    expect(lines, hasLength(1));
    expect(lines.single.period, '2026-09');
    expect(lines.single.country, 'DE');
    expect(lines.single.vatNumber, '123456789');
    expect(lines.single.customer, 'Kunde GmbH');
    expect(lines.single.netCents, 3000);
    expect(lines.single.invoices, 2);
  });

  test('Greece is EL in the list, whatever the country code says', () {
    final lines = recapitulativeStatement(
      [
        _invoice(
          '1',
          DateTime(2026, 9, 3),
          vat: const [_ae1500],
          vatId: '094014201',
          country: 'GR',
        ),
      ],
      from: from,
      to: to, reference: ActiveTaxReference.current,
    );
    expect(lines.single.country, 'EL');
  });

  test('the CSV has fixed headers and a dotted amount', () {
    final csv = recapitulativeCsv(const [
      RecapitulativeLine(
        period: '2026-09',
        country: 'DE',
        vatNumber: '123456789',
        customer: 'Kunde, GmbH',
        netCents: -1505,
        invoices: 1,
      ),
    ]);
    expect(
      csv,
      'period,country,vat_number,customer,amount,documents,kind\r\n'
      '2026-09,DE,123456789,"Kunde, GmbH",-15.05,1,services\r\n',
    );
  });

  test('a customer\'s name stays text in the CSV, and the amount a number', () {
    String row(String customer) => recapitulativeCsv([
      RecapitulativeLine(
        period: '2026-09',
        country: 'DE',
        vatNumber: '123456789',
        customer: customer,
        netCents: -1505,
        invoices: 1,
      ),
    ]).split('\r\n')[1];
    String written(String cell) => '2026-09,DE,123456789,$cell,-15.05,1,services';
    expect(row('=Kunde'), written("'=Kunde"));
    expect(row('@Kunde'), written("'@Kunde"));
    expect(row('+Kunde, GmbH'), written('"\'+Kunde, GmbH"'));
    expect(row('+49 30 123456'), written('+49 30 123456'));
    expect(row('Kunde'), written('Kunde'));
  });

  test('a customer\'s name with a separator in it stays text in the CSV', () {
    String cell(String customer) {
      final csv = recapitulativeCsv([
        RecapitulativeLine(
          period: '2026-09',
          country: 'DE',
          vatNumber: '123456789',
          customer: customer,
          netCents: -1505,
          invoices: 1,
        ),
      ]);
      const before = '2026-09,DE,123456789,';
      return csv.substring(csv.indexOf(before) + before.length, csv.length - ',-15.05,1,services\r\n'.length);
    }

    expect(cell('Anna;=1+1'), "Anna;'=1+1");
    expect(cell('Anna; "=1+1'), '"Anna; ""\'=1+1"');
    expect(cell('Anna\r=1+1'), '"Anna\r\'=1+1"');
    expect(cell('Anna\n@x'), '"Anna\n\'@x"');
    for (final same in ['Anna; Berta', '+33 6 12 34 56 78', 'Jean-Pierre', 'a - b']) {
      expect(cell(same), same);
    }
  });
}
