// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Invariant: a trail reads on one clock, the one of the business. What happened to an invoice reaches it in three forms: the
// invoice with the clock of its business, a payment or a file handed out as the moment the server keeps, a transfer as a
// calendar day. In the audit trail and in the package of the tax office each has the day and the time it had where the
// business is, written in one form, in the order it happened, whatever zone the device is in. A day stays that day.
import 'dart:convert';

import 'package:deskilo/core/time/business_day.dart';
import 'package:deskilo/features/money/domain/audit_trail.dart';
import 'package:deskilo/features/money/domain/gobd_package.dart';
import 'package:deskilo/features/money/domain/till_second_person.dart';
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/invoice_day_files.dart';

/// A business, its invoice, and how the clock there reads: the [day] of the moment of issue and its [hour].
typedef _Case = ({InvoiceDayCase invoice, String hour});

final _cases = <_Case>[
  (invoice: invoiceDayCases.first, hour: '00'), // Paris, half past midnight on New Year's Day
  (invoice: invoiceDayCases.last, hour: '22'), // New York, ten in the evening on New Year's Eve
  // the clock of a business on Greenwich time, which is also the device's where the tests usually run
  (
    invoice: (business: 'abidjan', zone: 'Africa/Abidjan', issuedAt: '2026-12-31T23:30:00+00:00', day: '2026-12-31', printed: ''),
    hour: '23',
  ),
];

/// [minutes] after the invoice of [c] was issued, as the server answers a moment.
DateTime _after(InvoiceDayCase c, int minutes) => DateTime.parse(c.issuedAt).add(Duration(minutes: minutes));

List<LedgerEntry> _ledger(InvoiceDayCase c) => [
  for (final (id, createdAt, occurredOn) in [
    // a transfer of the day of the invoice, recorded later: a day and no hour
    ('a day', _after(c, 9), DateTime.parse(c.day)),
    ('a moment', _after(c, 5), null),
  ])
    LedgerEntry(
      id: id, memberId: 'm-1', kind: LedgerKind.credit, category: LedgerCategory.adjustment, amountCents: 1, description: '',
      period: '2026-12', createdAt: createdAt, occurredOn: occurredOn,
    ),
];

InvoiceMatch _match(InvoiceDayCase c) => InvoiceMatch(
  invoiceId: 'i-${c.business}', paidCents: 1200, resolution: 'exact', matchedAt: _after(c, 1), writeoffAt: _after(c, 2),
);

/// The same money given back in two parts: the books read the day of a part on the calendar of the business.
InvoiceMatch _inParts(InvoiceDayCase c) => InvoiceMatch(
  invoiceId: 'i-${c.business}', paidCents: 1200, resolution: 'refund', matchedAt: _after(c, 1),
  refunds: [
    for (final cents in [700, 500])
      CreditNoteRefund(invoiceId: 'i-${c.business}', amountCents: cents, paidAt: businessDateOf(_after(c, 1), c.zone), way: RefundWay.transfer),
  ],
);

List<AuditEvent> _trail(InvoiceDayCase c, InvoiceMatch match) => buildAuditEvents(
  invoices: [invoiceOfDayCase(c, cancelled: true)],
  matches: {match.invoiceId: match},
  timezone: c.zone,
  ledger: _ledger(c),
  acts: (
    exports: [
      BookExport(
        id: 'x', formatId: 'fec', from: DateTime(2026), to: DateTime(2026, 12, 31), sha256: 'f', byteCount: 1, rowCount: 1,
        documentCount: 1, closedPeriod: false, exportedAt: _after(c, 3),
      ),
    ],
    decidedAlone: [
      TillDecidedAlone(
        at: _after(c, 4), action: TillSecondPersonAction.refund, reference: 'T-1', amountMinor: 1, currency: 'EUR', memberId: 'm-1',
      ),
    ],
    memberNames: const {},
  ),
);

/// The rows of [file] in the package of the tax office, cell by cell.
List<List<String>> _rows(InvoiceDayCase c, InvoiceMatch match, String file) {
  final package = buildGobdPackage(GobdRequest(
    supplierName: 'Atelier du Port', supplierLocation: 'Pézenas', currency: 'EUR',
    dayOf: (at) => businessDateOf(at, c.zone),
    from: DateTime(2026), to: DateTime(2027, 12, 31),
    invoices: [invoiceOfDayCase(c, cancelled: true)], matches: {match.invoiceId: match}, ledger: _ledger(c),
    auditEvents: _trail(c, match),
  ));
  return [
    for (final line in const LineSplitter().convert(utf8.decode(package[file]!)))
      [for (final cell in line.split(';')) cell.replaceAll('"', '')],
  ];
}

void main() {
  for (final (invoice: c, :hour) in _cases) {
    group('a business in ${c.zone}', () {
      final dmy = c.day.split('-').reversed.join('.');
      final first = c.issuedAt.substring(14, 16) == '30' ? 30 : 0;
      String at(int minutes) => '${c.day}T$hour:${'${first + minutes}'.padLeft(2, '0')}:00.000';
      final happened = [
        ('adjustment', '${c.day}T00:00:00.000'),
        ('invoice', at(0)),
        ('void', at(0)),
        ('payment', at(1)),
        ('writeoff', at(2)),
        ('export', at(3)),
        ('decided_alone', at(4)),
        ('adjustment', at(5)),
      ];

      test('the package of the tax office tells every event on the clock of the business, in one form', () {
        expect(
          [for (final row in _rows(c, _match(c), 'pruefpfad.csv')) (row[1], row[3], row[2])],
          [for (final (kind, time) in happened) (dmy, kind, time)],
        );
      });

      test('the audit trail names the same days, in the same order', () {
        final csv = buildAuditTrailCsv(
          events: _trail(c, _match(c)), generatedAt: DateTime.utc(2027, 1, 5), workspaceName: 'Atelier du Port',
          currencyCode: 'EUR',
        );
        expect(
          [for (final line in const LineSplitter().convert(csv).where((l) => l.startsWith('20'))) line.split(',').take(2).join(' ')],
          [for (final (kind, _) in happened) '${c.day} $kind'],
        );
      });

      test('a part given back and a transfer keep the day they have, in the trail and in the lists beside it', () {
        final parts = _trail(c, _inParts(c)).where((e) => e.kind == 'payment');
        expect([for (final e in parts) isoDay(e.at)], [c.day, c.day]);
        expect([for (final row in _rows(c, _inParts(c), 'teilzahlungen.csv')) row[2]], [dmy, dmy]);
        expect([for (final row in _rows(c, _match(c), 'kontobewegungen.csv')) (row[7], row[8])], [(dmy, dmy), (dmy, dmy)]);
      });
    });
  }
}
