// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #2385 — the accounting, audit and e-invoice files are legally
// consequential, so moving their money, date, percent and CSV-cell
// helpers into lib/core must not change one byte of what they write.
// `accounting_standards_test` and the e-invoice checks hold the
// semantics; these goldens hold the bytes.
//
// The goldens under goldens/exports/ were written by the builders as
// they stood BEFORE the helpers moved, from this very fixture. The
// fixture carries the awkward cases on purpose: quotes, a line break and
// a semicolon in a title, a comma in a name, a fractional rate (5.5 and
// 2.1), a credit note and a voided document. Regenerate ONLY when a file
// is meant to change:
//
//   flutter test test/features/money/export_bytes_golden_test.dart \
//       --dart-define=WRITE_GOLDEN=true
import 'dart:convert';
import 'dart:io';

import 'package:deskilo/core/jurisdiction/installed_invoice_rules.dart';
import 'package:deskilo/core/jurisdiction/installed_payment_slips.dart';
import 'package:deskilo/core/time/workspace_time.dart';
import 'package:deskilo/core/vat/tax_reference_active.dart';
import 'package:deskilo/features/money/domain/accountant_csv.dart';
import 'package:deskilo/features/money/domain/accounting_journals.dart';
import 'package:deskilo/features/money/domain/archive_bundle.dart';
import 'package:deskilo/features/money/domain/audit_trail.dart';
import 'package:deskilo/features/money/domain/invoice_line_text.dart';
import 'package:deskilo/features/money/domain/vat_report.dart';
import 'package:deskilo_accounting_interchange/deskilo_accounting_interchange.dart';
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/datev_collective.dart';
import 'support/sage_files.dart';
const _write = bool.fromEnvironment('WRITE_GOLDEN');
const _dir = 'test/features/money/goldens/exports';

Invoice _invoice({
  required String id,
  required String number,
  required DateTime issuedAt,
  required String title,
  required String memberName,
  required List<InvoiceLine> lines,
  required List<InvoiceVatTotal> vat,
  DateTime? voidedAt,
  String replacesNumber = '',
}) => Invoice(
  id: id,
  workspaceId: 'ws-1',
  memberId: 'm-$id',
  number: number,
  issuedAt: issuedAt,
  period: '2026-03',
  title: title,
  lines: lines,
  totalCents: lines.fold(0, (sum, line) => sum + line.amountCents),
  currency: 'EUR',
  memberName: memberName,
  memberAddress: '1 Rue Test, 34120 Pézenas',
  workspaceName: 'Pézenas "Lab"',
  workspaceAddress: '2 Place du Marché',
  issuerName: 'Owner, Ops',
  signature: '',
  voidedAt: voidedAt,
  voidedByName: voidedAt == null ? '' : 'Auditor',
  replacesNumber: replacesNumber,
  vatTotals: vat,
);

/// The number of the first invoice; a test below gives it one digit more.
var _first = 'INV-2026-0001';

/// What the files are made of: [_usual], unless a test gives others.
List<Invoice>? _given;
List<Invoice> get _invoices => _given ?? _usual;

List<Invoice> get _usual => [
  _invoice(
    id: 'i1',
    number: _first,
    issuedAt: DateTime.utc(2026, 3, 4, 10),
    title: 'Coworking "March"\nsecond line; part',
    memberName: 'Müller, Ana "AM"',
    lines: const [
      InvoiceLine(label: 'Desk', amountCents: 12000, vatPercent: 20),
      InvoiceLine(
        kind: 'service',
        label: 'Coffee',
        quantity: 5,
        amountCents: 1055,
        vatPercent: 5.5,
      ),
    ],
    vat: const [
      InvoiceVatTotal(
        percent: 20,
        category: 'S',
        grossCents: 12000,
        netCents: 10000,
        vatCents: 2000,
      ),
      InvoiceVatTotal(
        percent: 5.5,
        category: 'S',
        grossCents: 1055,
        netCents: 1000,
        vatCents: 55,
      ),
    ],
  ),
  _invoice(
    id: 'i2',
    number: 'INV-2026-0002',
    issuedAt: DateTime.utc(2026, 3, 20, 15, 30),
    title: 'Credit note',
    memberName: 'Müller, Ana "AM"',
    replacesNumber: _first,
    lines: const [
      InvoiceLine(label: 'Desk', amountCents: -3000, vatPercent: 20),
    ],
    vat: const [
      InvoiceVatTotal(
        percent: 20,
        category: 'S',
        grossCents: -3000,
        netCents: -2500,
        vatCents: -500,
      ),
    ],
  ),
  _invoice(
    id: 'i3',
    number: 'INV-2026-0003',
    issuedAt: DateTime.utc(2026, 3, 28, 8, 5),
    title: 'Press',
    memberName: 'Bob',
    voidedAt: DateTime.utc(2026, 3, 29, 9),
    lines: const [
      InvoiceLine(label: 'Paper', amountCents: 5000, vatPercent: 2.1),
    ],
    vat: const [
      InvoiceVatTotal(
        percent: 2.1,
        category: 'S',
        grossCents: 5000,
        netCents: 4897,
        vatCents: 103,
      ),
    ],
  ),
];

final _matches = {
  'i1': InvoiceMatch(
    invoiceId: 'i1',
    paidCents: 13055,
    resolution: 'exact',
    matchedAt: DateTime.utc(2026, 4, 2, 11),
  ),
};

const _seller = InvoiceParty(
  name: 'Space SAS',
  street: '2 Place du Marché',
  city: 'Pézenas',
  postalCode: '34120',
  country: 'FR',
  vatId: 'FR12812345678',
  legalId: '812345678',
  vatRegime: 'vat_registered',
);

const _buyer = InvoiceParty(
  name: 'Müller, Ana "AM"',
  street: '1 Rue Test',
  city: 'Pézenas',
  postalCode: '34120',
  country: 'FR',
);

String _lineText(InvoiceLine line) =>
    invoiceLineText(const ReportStrings(), line);

Map<String, String Function()> _files() => {
  'fec.txt': () => buildFecFile(FecRequest(dayOf: WorkspaceTime.dateOf,
      currency: 'EUR',
    invoices: _invoices,
    matches: _matches,
    company: _seller,
    accounts: FecAccounts(reference: ActiveTaxReference.current, chartCountry: 'FR', journals: accountingJournalsOf(const {})),
    lineText: _lineText, reference: ActiveTaxReference.current,
  )),
  'datev.csv': () => buildDatevFile(DatevRequest(currency: 'EUR', detail: datevCollective, 
    invoices: _invoices,
    matches: _matches,
    accounts: DatevAccounts( reference: ActiveTaxReference.current, chartCountry: 'DE'),
    from: DateTime.utc(2026),
    to: DateTime.utc(2026, 12, 31),
    generatedAt: DateTime.utc(2026, 5, 1, 9, 7, 3),
    consultantNumber: '1234567',
    clientNumber: '54321', dayOf: WorkspaceTime.dateOf)),
  'sage.csv': () => sageOfInvoices(_invoices, _matches, country: 'FR'),
  'accountant.csv': () => buildAccountantCsv(
    invoices: _invoices,
    matches: _matches,
    generatedAt: DateTime.utc(2026, 5, 1, 9),
    workspaceName: 'Pézenas "Lab"',
  ),
  'audit_trail.csv': () => buildAuditTrailCsv(
    events: buildAuditEvents(invoices: _invoices, matches: _matches, timezone: 'Europe/Paris'),
    generatedAt: DateTime.utc(2026, 5, 1, 9),
    workspaceName: 'Pézenas Lab',
    currencyCode: 'EUR',
  ),
  'saf_t.xml': () => buildSafTFile(SafTRequest(
    invoices: _invoices,
    matches: _matches,
    company: _seller,
    currency: 'EUR',
    softwareVersion: '1.0.0',
    createdAt: DateTime.utc(2026, 5, 1, 9),
    lineText: _lineText, reference: ActiveTaxReference.current,
  )),
  'invoice_ubl.xml': () => buildInvoiceUbl(EInvoiceInput(paymentReferenceRules: installedPaymentReferenceRules, nationalRules: installedNationalInvoiceRules, invoice: _invoices.first,
    seller: _seller,
    buyer: _buyer,
    lineText: _lineText,
    iban: 'FR7630006000011234567890189', reference: ActiveTaxReference.current)),
  'invoice_cii.xml': () => buildInvoiceCii(EInvoiceInput(paymentReferenceRules: installedPaymentReferenceRules, nationalRules: installedNationalInvoiceRules, invoice: _invoices.first,
    seller: _seller,
    buyer: _buyer,
    lineText: _lineText,
    iban: 'FR7630006000011234567890189',
    dueDate: DateTime.utc(2026, 4, 3), reference: ActiveTaxReference.current)),
  'vat_report.csv': () => vatReportCsv(
    buildVatReport(
      _invoices,
      start: DateTime.utc(2026, 3),
      end: DateTime.utc(2026, 4),
      zeroCategory: 'O', reference: ActiveTaxReference.current, dayOf: WorkspaceTime.dateOf,),
    currency: 'EUR',
  ),
  'invoice_register.csv': () =>
      buildInvoiceRegisterCsv(_invoices, integrity: const {'i1': 'ok'}),
};

void main() {
  setUp(() => WorkspaceTime.install('Europe/Paris'));
  tearDown(WorkspaceTime.reset);

  for (final MapEntry(key: name, value: build) in _files().entries) {
    test('$name is byte-identical to its golden', () {
      final file = File('$_dir/$name');
      // Bytes, not a decoded string: a decoder drops DATEV's BOM.
      final bytes = utf8.encode(build());
      if (_write) {
        file
          ..createSync(recursive: true)
          ..writeAsBytesSync(bytes);
      }
      expect(bytes, file.readAsBytesSync());
    });

    test('$name takes a number of five digits as it is', () {
      const longer = 'INV-2026-10001';
      final before = build();
      final short = _first;
      addTearDown(() => _first = short);
      _first = longer;
      // a payment reference is made of the number, with check digits of its own
      String withoutReference(String text) => text.replaceAll(RegExp(r'RF\d{2}INV\d+'), 'RF');
      expect(withoutReference(build()), withoutReference(before.replaceAll(short, longer)));
      expect(build(), contains(longer));
    });
  }

  // the two that put the documents in an order of their own; the others keep the order they are given
  for (final name in ['accountant.csv', 'vat_report.csv']) {
    test('$name writes the invoices of one moment in the order of their numbers: 10000 after 9999', () {
      addTearDown(() => _given = null);
      final one = _usual.first;
      _given = [
        for (final (id, number) in [('a', 'INV-2026-10001'), ('b', 'INV-2026-9999'), ('c', 'INV-2026-10000')])
          _invoice(
            id: id,
            number: number,
            issuedAt: one.issuedAt,
            title: one.title,
            memberName: one.memberName,
            lines: one.lines,
            vat: one.vatTotals,
          ),
      ];
      final file = _files()[name]!();
      final places = [for (final number in ['INV-2026-9999', 'INV-2026-10000', 'INV-2026-10001']) file.indexOf(number)];
      expect(places, everyElement(isNonNegative));
      expect(places, [...places]..sort(), reason: 'the places of the three numbers in the file');
    });
  }
}
