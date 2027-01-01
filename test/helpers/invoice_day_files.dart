// SPDX-License-Identifier: AGPL-3.0-or-later
//
// One invoice of each of two businesses, issued (and cancelled) at a moment whose day where the business is differs from
// the day in UTC, one on either side of it, and the day each written file names for it.
//
// It is also a program without Flutter: started with a time zone of its own it prints those days as JSON, which is how a
// test asks for them on a device in another zone (a process cannot change the zone it runs in).
import 'dart:convert';
import 'dart:io';

import 'package:deskilo/core/jurisdiction/installed_invoice_rules.dart';
import 'package:deskilo/core/jurisdiction/installed_payment_slips.dart';
import 'package:deskilo/core/time/business_day.dart';
import 'package:deskilo/core/vat/tax_reference_active.dart';
import 'package:deskilo/features/money/domain/accountant_csv.dart';
import 'package:deskilo/features/money/domain/archive_bundle.dart';
import 'package:deskilo/features/money/domain/export_year.dart';
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:deskilo_tax_reference/deskilo_tax_reference.dart';

/// A business, the moment it issued its invoice at, and the day that moment has there.
typedef InvoiceDayCase = ({String business, String zone, String issuedAt, String day, String printed});

const invoiceDayCases = <InvoiceDayCase>[
  // half past midnight on New Year's Day in Paris; still the old year in UTC
  (business: 'paris', zone: 'Europe/Paris', issuedAt: '2026-12-31T23:30:00+00:00', day: '2027-01-01', printed: 'Jan 1, 2027'),
  // ten in the evening on New Year's Eve in New York; the new year in UTC
  (business: 'new-york', zone: 'America/New_York', issuedAt: '2027-01-01T03:00:00+00:00', day: '2026-12-31', printed: 'Dec 31, 2026'),
];

const _seller = {
  'name': 'Atelier du Port', 'country': 'FR', 'legal_id': '123456789', 'vat_id': 'FR12123456789',
  'vat_regime': 'vat_registered', 'street': '1 rue', 'city': 'Pézenas', 'postal_code': '34120',
};
const _buyer = {'name': 'Ana Martin', 'country': 'FR', 'street': '2 rue', 'city': 'Pézenas', 'postal_code': '34120'};

/// The invoice of [c] as the server answers it; [cancelled] at the moment it was issued.
Map<String, Object?> invoiceDayRow(InvoiceDayCase c, {bool cancelled = false}) => {
  'id': 'i-${c.business}', 'workspace_id': c.business, 'member_id': 'm-1', 'number': 'INV-1',
  'issued_at': c.issuedAt, 'period': '2026-12', 'title': '2026-12', 'kind': 'full',
  'lines': [
    {'kind': 'service', 'label': 'Desk', 'amount_cents': 1200, 'vat_percent': 20, 'vat_category': 'S'},
  ],
  'total_cents': 1200, 'currency': 'EUR', 'member_name': 'Ana Martin', 'member_address': '2 rue, Pézenas',
  'workspace_name': 'Atelier du Port', 'workspace_address': '1 rue, Pézenas', 'issuer_name': 'F', 'signature': 'f' * 64,
  'vat_totals': [
    {'percent': 20, 'category': 'S', 'gross_cents': 1200, 'net_cents': 1000, 'vat_cents': 200},
  ],
  'parties': {'seller': _seller, 'buyer': _buyer},
  if (cancelled) ...{'voided_at': c.issuedAt, 'voided_by_name': 'F'},
};

/// The invoice of [c] on the clock of the business that issued it, as every read of the app puts it.
Invoice invoiceOfDayCase(InvoiceDayCase c, {bool cancelled = false}) => Invoice.fromRow(
  invoiceDayRow(c, cancelled: cancelled),
  clock: (at) => onBusinessClock(at, c.zone),
);

/// What the files written of [invoice] name as its day: the two e-invoices, the accountant's list, the register, and the
/// years whose export holds it.
Map<String, String> daysInFilesOf(Invoice invoice) {
  final eInvoice = EInvoiceInput(
    paymentReferenceRules: installedPaymentReferenceRules,
    nationalRules: installedNationalInvoiceRules,
    invoice: invoice,
    seller: invoice.sellerParty!,
    buyer: invoice.buyerParty!,
    lineText: (l) => l.label,
    reference: ActiveTaxReference.current,
  );
  String first(String pattern, String text) => RegExp(pattern).firstMatch(text)!.group(1)!;
  return {
    'ubl': first('<cbc:IssueDate>([^<]*)<', buildInvoiceUbl(eInvoice)),
    'cii': first('<ram:IssueDateTime><udt:DateTimeString[^>]*>([^<]*)<', buildInvoiceCii(eInvoice).replaceAll(RegExp(r'>\s+<'), '><')),
    'accountant list': _accountantCell(invoice, 'issued_on'),
    'register': first(r'(\d{4}-\d{2}-\d{2})', buildInvoiceRegisterCsv([invoice]).split('\n')[1]),
    'years': [
      for (final year in [2026, 2027])
        if (exportYearScope(year, invoices: [invoice], ledger: const [], repartitions: const []).invoices.isNotEmpty) year,
    ].join(' '),
  };
}

/// What the accountant's list names as the day [invoice] was cancelled.
String cancelledDayInListOf(Invoice invoice) => _accountantCell(invoice, 'voided_on');

/// The cell of [column] in the one line of the accountant's list; no cell up to the days holds a comma.
String _accountantCell(Invoice invoice, String column) => const LineSplitter()
    .convert(buildAccountantCsv(
      invoices: [invoice],
      matches: const {},
      generatedAt: DateTime.utc(2027, 1, 5),
      workspaceName: 'Atelier du Port',
    ))
    .last
    .split(',')[accountantCsvColumns.indexOf(column)];

void main() {
  ActiveTaxReference.install(TaxReferenceSet.parse(
    jsonDecode(File('assets/instance/tax_reference.json').readAsStringSync()),
    origin: TaxReferenceOrigin.bundle,
  ));
  stdout.writeln(jsonEncode({
    // the hour this device shows for noon UTC, so that the caller sees which zone was really asked
    'noon': DateTime.utc(2027, 1, 1, 12).toLocal().hour,
    for (final c in invoiceDayCases)
      c.business: {...daysInFilesOf(invoiceOfDayCase(c)), 'cancelled': cancelledDayInListOf(invoiceOfDayCase(c, cancelled: true))},
  }));
}
