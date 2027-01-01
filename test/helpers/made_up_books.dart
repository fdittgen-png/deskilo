// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The books and files that a made-up document is written into: the FEC, DATEV, Sage, SAF-T and the file for the accountant,
// each read back as plain amounts. A debit is above zero.
import 'dart:convert';

import 'package:deskilo/core/time/workspace_time.dart';
import 'package:deskilo/core/vat/tax_reference_active.dart';
import 'package:deskilo/features/money/domain/accountant_csv.dart';
import 'package:deskilo/features/money/domain/accounting_journals.dart';
import 'package:deskilo_accounting_interchange/deskilo_accounting_interchange.dart';
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:deskilo_tax_reference/deskilo_tax_reference.dart';
import 'package:xml/xml.dart';

import '../features/money/support/datev_collective.dart';
import 'made_up_documents.dart';

/// The rows of the accountant's file over [invoices], each cell under the name of its column.
Map<String, Map<String, String>> accountantRowsOf(
  List<Invoice> invoices,
  Map<String, InvoiceMatch> matches,
) {
  final cell = RegExp(r'(?:^|,)(?:"((?:[^"]|"")*)"|([^,]*))');
  final rows = [
    for (final line in const LineSplitter().convert(
      buildAccountantCsv(
        invoices: invoices,
        matches: matches,
        generatedAt: DateTime(2027),
        workspaceName: 'Test Business',
      ),
    ))
      if (!line.startsWith('#') && line.isNotEmpty)
        [
          for (final m in cell.allMatches(line))
            m.group(1)?.replaceAll('""', '"') ?? m.group(2) ?? '',
        ],
  ];
  return {
    for (final row in rows.skip(1))
      row.first: Map.fromIterables(rows.first, row),
  };
}

/// The rows of the tax reference that [country] can use. An account is looked up for every line of every document, and each
/// time in all rows of the set it is asked of.
TaxReferenceSet referenceOf(String country) => TaxReferenceSet([
  for (final row in ActiveTaxReference.current.rows)
    if (row.country == country || row.country == taxReferenceAnyCountry) row,
], origin: ActiveTaxReference.current.origin);

/// Decimal text in the smallest unit of a currency with [digits]: '-12.5' is -1250.
int minorOf(String text, int digits) {
  final [whole, ...part] = text
      .replaceFirst('-', '')
      .replaceFirst(',', '.')
      .split('.');
  final minor = int.parse(
    '$whole${(part.firstOrNull ?? '').padRight(digits, '0')}',
  );
  return text.startsWith('-') ? -minor : minor;
}

final madeUpFecAccounts = FecAccounts(
  reference: referenceOf('FR'),
  chartCountry: 'FR',
  journals: accountingJournalsOf(const {}),
);

/// What stands in the FEC: the entry, the account and the amount, a debit above zero.
Iterable<({String entry, String account, int cents})> fecRowsOf(
  MadeUpDocument document,
  List<Invoice> invoices,
  Map<String, InvoiceMatch> matches,
) => [
  for (final line
      in const LineSplitter()
          .convert(
            buildFecFile(
              FecRequest(
                currency: document.home.currency,
                invoices: invoices,
                matches: matches,
                company: document.seller,
                accounts: madeUpFecAccounts,
                lineText: (line) => line.label,
                reference: ActiveTaxReference.current,
                dayOf: WorkspaceTime.dateOf,
              ),
            ),
          )
          .skip(1))
    if (line.split('\t') case final cells)
      (
        entry: cells[fecColumns.indexOf('EcritureNum')],
        account: cells[fecColumns.indexOf('CompteNum')],
        cents:
            minorOf(cells[fecColumns.indexOf('Debit')], 2) -
            minorOf(cells[fecColumns.indexOf('Credit')], 2),
      ),
];

/// The sum of [cents] of [rows] by [key].
Map<K, int> sumsOf<T, K>(
  Iterable<T> rows,
  K Function(T) key,
  int Function(T) cents,
) {
  final sums = <K, int>{};
  for (final row in rows) {
    sums.update(
      key(row),
      (sum) => sum + cents(row),
      ifAbsent: () => cents(row),
    );
  }
  return sums;
}

final madeUpDatevAccounts = DatevAccounts(
  reference: referenceOf('DE'),
  chartCountry: 'DE',
);

/// The bookings of [invoices] and [matches].
List<DatevBooking> datevBookingsOf(
  MadeUpDocument document,
  List<Invoice> invoices,
  Map<String, InvoiceMatch> matches,
) => datevWriterOf(
  DatevRequest(
    currency: document.home.currency,
    invoices: invoices,
    matches: matches,
    accounts: madeUpDatevAccounts,
    from: DateTime(2026),
    to: DateTime(2026, 12, 31),
    generatedAt: DateTime(2027),
    consultantNumber: '1001',
    clientNumber: '1',
    detail: datevCollective,
    dayOf: WorkspaceTime.dateOf,
  ),
).bookings;

/// What [bookings] put on [account].
int datevOn(String account, Iterable<DatevBooking> bookings) =>
    bookings.fold<int>(
      0,
      (sum, b) =>
          sum +
          (b.debit == account ? b.cents : 0) -
          (b.credit == account ? b.cents : 0),
    );

final _sageReference = referenceOf('GB');
final madeUpSageAccounts = SageAccounts(reference: _sageReference);

SageAuditTrail sageOf(MadeUpDocument document) => sageRowsOfInvoices(
  invoices: document.issued,
  matches: document.matches,
  accounts: madeUpSageAccounts,
  customers: const SageCustomers(
    memberNumbers: {'customer': 'C1'},
    sellerCountry: 'GB',
  ),
  baseCurrency: document.home.currency,
  groupOf: (total) =>
      _sageReference.groupOfRate('GB', total.percent, total.category),
);

const madeUpSafTAccounts = SafTLedgerAccounts(
  customers: '411',
  revenue: '706',
  bank: '512',
  vat: '4457',
  writeOff: '654',
);

XmlDocument safTOf(
  MadeUpDocument document,
  List<Invoice> invoices,
  Map<String, InvoiceMatch> matches,
) => XmlDocument.parse(
  buildSafTFile(
    SafTRequest(
      invoices: invoices,
      matches: matches,
      company: document.seller,
      currency: document.home.currency,
      softwareVersion: '1',
      createdAt: DateTime(2027),
      lineText: (line) => line.label,
      profile: document.home == MadeUpHome.portugal
          ? SafTProfile.portugal
          : SafTProfile.generic,
      ledgerAccounts: madeUpSafTAccounts,
      reference: ActiveTaxReference.current,
    ),
  ),
);

/// The text of the first [name] in [node].
String textOf(XmlNode node, String name) =>
    node.findAllElements(name).first.innerText;

/// The amounts of every [name] in [node].
int amountOf(XmlNode node, String name) => node
    .findAllElements(name)
    .fold<int>(0, (sum, e) => sum + minorOf(e.innerText, 2));

/// What a line, a transaction or an invoice of the file puts on [account], a debit above zero.
int safTOn(String account, Iterable<XmlElement> lines) => lines
    .where((line) => textOf(line, 'AccountID') == account)
    .fold<int>(
      0,
      (sum, line) =>
          sum + amountOf(line, 'DebitAmount') - amountOf(line, 'CreditAmount'),
    );

Iterable<XmlElement> safTLedgerLines(XmlDocument file) => [
  for (final ledger in file.findAllElements('GeneralLedgerEntries')) ...[
    ...ledger.findAllElements('DebitLine'),
    ...ledger.findAllElements('CreditLine'),
  ],
];
