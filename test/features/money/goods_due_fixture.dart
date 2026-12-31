// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The invoices of 903_goods_due_at_delivery.sql: goods and services of a French seller, their money and the
// numbers the server answers. The return, the books and the export are held to the same ones.
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';

/// What the server freezes on an invoice of a French seller whose tax waits for the money, goods apart.
const goodsApart = {'seller_country': 'FR', 'vat_exigibility': 'payment', 'vat_exigibility_goods': 'delivery'};

/// What it froze before goods had a day of their own.
const oneRule = {'seller_country': 'FR', 'vat_exigibility': 'payment'};

/// What it freezes for a French seller who chose invoices.
const byInvoices = {'seller_country': 'FR', 'vat_exigibility': 'invoice'};

/// A line of [gross] cents: goods or a service, delivered on [day], and what it says about a [deposit] or a [charge]. With
/// [abroad] it is part of work on a building in that country, taxed there.
InvoiceLine dueLine(
  String supply,
  int gross,
  double percent,
  String? day, {
  Map<String, Object?>? deposit,
  Map<String, Object?>? charge,
  String? abroad,
}) {
  final net = (gross / (1 + percent / 100)).round();
  return InvoiceLine(
    label: supply,
    amountCents: gross,
    vatPercent: percent,
    vatCategory: abroad != null ? 'AE' : percent == 0 ? 'O' : 'S',
    commercial: commercialLineFromSnapshot({
      'version': 1,
      'line_id': '$supply-$gross-$percent',
      'quantity': '1',
      'supply': supply,
      'unit': {'code': 'piece', 'un_ece_code': 'C62', 'label': 'piece'},
      'unit_price': {'amount': gross < 0 ? '-1' : '1', 'currency': 'EUR', 'basis': 'gross', 'base_quantity': '1'},
      'source_ref': ?(gross < 0 && (deposit == null || deposit['role'] == 'asked') ? {'kind': 'invoice', 'id': 'i'} : null),
      'tax_facts': {'tax_point': ?day},
      'amounts': {
        'currency': 'EUR',
        'net_minor': '$net',
        'tax_minor': '${gross - net}',
        'gross_minor': '$gross',
        'rule': 'half_up_per_line',
      },
      'deposit': ?deposit,
      'charge': ?charge,
      'place_country': ?abroad,
    }),
  );
}

/// The invoice [number] of [day] with [lines], as [legal] froze it.
Invoice dueInvoice(
  String number,
  DateTime day,
  List<InvoiceLine> lines, {
  Map<String, Object?> legal = goodsApart,
  String? credits,
  String currency = 'EUR',
}) {
  final rates = {for (final l in lines) l.vatPercent}.toList()..sort((a, b) => b.compareTo(a));
  return Invoice(
    id: number,
    workspaceId: 'ws',
    memberId: 'm',
    number: number,
    issuedAt: day,
    title: number,
    lines: lines,
    legalSnapshot: legal,
    creditOfInvoiceId: credits,
    vatTotals: [
      for (final r in rates)
        InvoiceVatTotal(
          percent: r,
          category: r == 0 ? 'O' : 'S',
          grossCents: _sum(lines, r, (l) => l.amountCents),
          netCents: _sum(lines, r, (l) => l.authoritativeNetCents),
          vatCents: _sum(lines, r, (l) => l.amountCents - l.authoritativeNetCents),
        ),
    ],
    totalCents: lines.fold(0, (s, l) => s + l.amountCents),
    currency: currency,
    memberName: 'M',
    memberAddress: '',
    workspaceName: 'W',
    workspaceAddress: '',
    issuerName: 'M',
    signature: 's',
  );
}

/// [of] summed over the lines at [percent].
int _sum(List<InvoiceLine> lines, double percent, int Function(InvoiceLine) of) =>
    lines.where((l) => l.vatPercent == percent).fold(0, (s, l) => s + of(l));

final _december = DateTime(2026, 12, 5);
const _day = '2026-12-05';

/// The invoices of the fixture that a French seller issues.
final dueInvoices = [
  dueInvoice('GOODS', _december, [dueLine('goods', 373680, 20, _day)]),
  dueInvoice('SERVICE', _december, [dueLine('general', 120000, 20, _day)]),
  dueInvoice('MIXED', _december, [dueLine('goods', 60000, 20, _day), dueLine('general', 60000, 20, _day)]),
  dueInvoice('DEPOSIT', DateTime(2026, 11, 10), [
    dueLine('goods', 112104, 20, '2026-11-10', deposit: {'role': 'asked', 'for': 'goods'}),
  ]),
  // the line that takes the deposit off is a copy of the deposit's, its day too
  dueInvoice('FINAL', _december, [
    dueLine('goods', 373680, 20, _day),
    dueLine('goods', -112104, 20, '2026-11-10', deposit: {'role': 'deducted', 'for': 'goods'}),
  ]),
  dueInvoice('RATES', _december, [
    dueLine('goods', 12000, 20, _day),
    dueLine('goods', 10550, 5.5, _day),
    dueLine('general', 24000, 20, _day),
    dueLine('general', 11000, 10, _day),
  ]),
  dueInvoice('GOODS-CN', DateTime(2027, 1, 8), [dueLine('goods', -373680, 20, _day)], credits: 'GOODS'),
  dueInvoice('BEFORE', _december, [dueLine('goods', 120000, 20, _day)], legal: oneRule),
  dueInvoice('BEFORE-CN', DateTime(2027, 1, 8), [dueLine('goods', -120000, 20, _day)], legal: oneRule, credits: 'BEFORE'),
  dueInvoice('GIVEN-UP', _december, [dueLine('goods', 60000, 20, _day), dueLine('general', 60000, 20, _day)]),
  dueInvoice('EARLIER', _december, [dueLine('goods', 60000, 20, '2026-11-28')]),
  dueInvoice('OPTION', _december, [dueLine('goods', 60000, 20, _day), dueLine('general', 60000, 20, _day)], legal: byInvoices),
  dueInvoice('NO-VAT', _december, [dueLine('goods', 60000, 0, _day), dueLine('general', 60000, 0, _day)]),
];

/// The money of the fixture; the rest of GIVEN-UP is written off in February.
final dueMatches = {
  for (final (id, cents, on, writtenOff) in [
    ('SERVICE', 120000, DateTime(2027, 1, 10), null),
    ('MIXED', 60000, DateTime(2027, 1, 10), null),
    ('DEPOSIT', 112104, DateTime(2026, 11, 20), null),
    ('FINAL', 261576, DateTime(2027, 1, 10), null),
    ('RATES', 30000, DateTime(2027, 1, 10), null),
    ('GIVEN-UP', 60000, DateTime(2027, 1, 10), DateTime(2027, 2)),
    ('NO-VAT', 120000, DateTime(2027, 1, 10), null),
  ])
    id: InvoiceMatch(
      invoiceId: id,
      paidCents: cents,
      resolution: 'under_accepted',
      matchedAt: on,
      writeoffAt: writtenOff,
    ),
};

/// What 903 proves of the server: "month tax" of each month an invoice is due in, '-' for one that is not due.
const dueOnServer = {
  'GOODS': '2026-12 62280',
  'SERVICE': '2027-01 20000',
  'MIXED': '2026-12 10000, 2027-01 5000',
  'DEPOSIT': '2026-11 18684',
  'FINAL': '2026-12 43596',
  'RATES': '2026-12 2550, 2027-01 2606',
  'GOODS-CN': '2027-01 -62280',
  'BEFORE': '-',
  'BEFORE-CN': '-',
  'GIVEN-UP': '2026-12 10000, 2027-01 5000',
  'EARLIER': '2026-11 10000',
  'OPTION': '2026-12 20000',
  'NO-VAT': '2026-12 0, 2027-01 0',
};

/// The day of an instant of the fixture, which has no time zone.
DateTime dueDay(DateTime at) => DateTime(at.year, at.month, at.day);

/// [cents] of each day added up per month, written as [dueOnServer] writes them.
String byMonth(Iterable<(DateTime, int)> cents) {
  final months = <String, int>{};
  for (final (on, c) in cents) {
    final month = '${on.year}-${'${on.month}'.padLeft(2, '0')}';
    months[month] = (months[month] ?? 0) + c;
  }
  final ordered = months.keys.toList()..sort();
  return ordered.isEmpty ? '-' : ordered.map((m) => '$m ${months[m]}').join(', ');
}
