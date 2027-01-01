// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #669 — the accounting and Steuerberater exports.
//
// These files are legally consequential: a wrong one is a false
// statement to a tax authority and gets unbound by hand. So most of what
// is pinned below is not "does it produce output" but **what does it
// claim, and does the claim survive contact with a reader**.
//
// The first group exists because of a real bug: DATEV shipped in #673 as
// a domain file with NO call site and no test. It produced perfect files
// that nobody could ask for. A format that is not reachable is not
// shipped, and that is now a test rather than a hope.
import 'dart:io';

import 'package:deskilo/core/time/workspace_time.dart';
import 'package:deskilo/core/vat/tax_reference_active.dart';
import 'package:deskilo/features/money/domain/accountant_csv.dart';
import 'package:deskilo/features/money/domain/accounting_capability.dart';
import 'package:deskilo/features/money/domain/accounting_export_formats.dart';
import 'package:deskilo/features/money/domain/accounting_format.dart';
import 'package:deskilo/features/money/domain/audit_trail.dart';
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/datev_collective.dart';
import 'support/sage_files.dart';

Invoice inv({
  String id = 'i1',
  String number = 'INV-1',
  DateTime? issuedAt,
  int totalCents = 12000,
  List<InvoiceVatTotal> vat = const [],
  DateTime? voidedAt,
  String voidedByName = '',
  String memberName = 'Alex Sample',
}) =>
    Invoice(
      id: id,
      workspaceId: 'ws',
      memberId: 'm-1',
      number: number,
      issuedAt: issuedAt ?? DateTime(2026, 3, 14),
      title: 'Coworking March',
      lines: [
        InvoiceLine(label: 'Desk', amountCents: totalCents, vatPercent: 20),
      ],
      totalCents: totalCents,
      currency: 'EUR',
      memberName: memberName,
      memberAddress: '',
      workspaceName: 'Pézenas',
      workspaceAddress: '',
      issuerName: 'Owner',
      signature: '',
      voidedAt: voidedAt,
      voidedByName: voidedByName,
      vatTotals: vat,
    );

final _vat20 = [
  const InvoiceVatTotal(
    percent: 20,
    category: 'S',
    grossCents: 12000,
    netCents: 10000,
    vatCents: 2000,
  ),
];

InvoiceMatch match({
  int paidCents = 12000,
  String status = 'confirmed',
  DateTime? at,
}) =>
    InvoiceMatch(
      invoiceId: 'i1',
      paidCents: paidCents,
      resolution: 'paid',
      status: status,
      matchedAt: at ?? DateTime(2026, 4, 2),
    );

void main() {
  group('every format is REACHABLE — the #673 lesson', () {
    // DATEV was built, committed, and called by nothing. It is easy to
    // repeat: a domain file compiles and its tests pass whether or not
    // anything invokes it.
    // The run and the format families it dispatches to: German (DATEV,
    // GoBD), Swiss, Sage, and (#4746) FEC, SAF-T, the accountant handoff,
    // the archive and the e-reporting, each in its own unit.
    final export = [
      'lib/features/money/presentation/accounting_export_run.dart',
      'lib/features/money/presentation/accounting_export_fec.dart',
      'lib/features/money/presentation/accounting_export_saft_audit.dart',
      'lib/features/money/presentation/accounting_export_accountant.dart',
      'lib/features/money/presentation/accounting_export_archive.dart',
      'lib/features/money/presentation/accounting_export_e_reporting.dart',
      'lib/features/money/presentation/accounting_export_german.dart',
      'lib/features/money/presentation/accounting_export_swiss.dart',
      'lib/features/money/presentation/accounting_export_sage.dart',
    ].map((p) => File(p).readAsStringSync()).join();

    test('the export switch handles every registry format', () {
      // #3334 -- the run dispatches on the writer family a format is
      // registered with: a format without a registration, or whose family the
      // run does not handle, is dead code.
      for (final format in accountingTargets.map((t) => t.format).nonNulls) {
        final kind = exportFormatOf(format.id)?.kind;
        expect(kind, isNotNull,
            reason: '${format.id} is in the registry but not registered');
        expect(export, contains('ExportKind.${kind!.name}'),
            reason: '${format.id} is in the registry but nothing exports '
                'it — that is how DATEV shipped as dead code');
      }
    });

    test('every format has a builder wired to it', () {
      for (final entry in {
        'fec': 'buildFecFile',
        'saft': 'buildSafTFile',
        'saft_pt': 'buildSafTFile',
        'datev': 'buildDatevPackage',
        'gobd': 'buildGobdPackage',
        'sage50': 'sageFile',
        'ch_kmu': 'swissJournalFile',
        'banana_transactions': 'swissJournalFile',
        'accountant_csv': 'buildAccountantCsv',
        'audit_trail': 'buildAuditTrailCsv',
      }.entries) {
        expect(export, contains(entry.value),
            reason: '${entry.key} names no builder');
      }
    });

    test('the sheet renders a row per format, keyed by its id', () {
      final sheet = File('lib/features/money/presentation/widgets/'
              'accounting_export_sheet.dart')
          .readAsStringSync();
      expect(sheet, contains("ValueKey('accounting-export-\${format.id}')"),
          reason: 'keying off the registry is what keeps the sheet and '
              'the switch from drifting apart');
    });
  });

  group('a country is offered what it can actually use', () {
    test('France gets the FEC, Germany does not', () {
      expect(formatsFor('FR', reference: ActiveTaxReference.current).map((f) => f.id), contains('fec'));
      expect(formatsFor('DE', reference: ActiveTaxReference.current).map((f) => f.id), isNot(contains('fec')));
    });

    test('Germany and Austria get DATEV; Switzerland does NOT', () {
      // DATEV is a German-market product. A Swiss fiduciary does not run
      // it, and offering it there is a dead end dressed as a feature.
      expect(formatsFor('DE', reference: ActiveTaxReference.current).map((f) => f.id), contains('datev'));
      expect(formatsFor('AT', reference: ActiveTaxReference.current).map((f) => f.id), contains('datev'));
      expect(formatsFor('CH', reference: ActiveTaxReference.current).map((f) => f.id), isNot(contains('datev')));
    });

    test('Switzerland gets the KMU journal, nobody else does (#2360)', () {
      expect(formatsFor('CH', reference: ActiveTaxReference.current).map((f) => f.id), contains('ch_kmu'));
      expect(formatsFor('DE', reference: ActiveTaxReference.current).map((f) => f.id), isNot(contains('ch_kmu')));
      expect(
        formatsFor('CH', reference: ActiveTaxReference.current).firstWhere((f) => f.id == 'ch_kmu').claim,
        FormatClaim.exchange,
        reason: 'a fiduciary reviews and posts it; no authority reads it',
      );
    });

    test('Switzerland is offered the Swiss journal, Banana and bexio, and no '
        'DATEV, FEC or Sage 50 UK (#2377)', () {
      final files = formatsFor('CH', reference: ActiveTaxReference.current).map((f) => f.id);
      expect(files, containsAll(['ch_kmu', 'banana_transactions']));
      expect(files, isNot(anyOf(contains('datev'), contains('fec'),
          contains('sage50'))));
      final targets = {for (final t in targetsFor('CH', reference: ActiveTaxReference.current)) t.id: t};
      expect(targets['bexio_api']!.transport, AccountingTransport.api);
      expect(targets['bexio_api']!.capability.producible, isTrue);
      for (final id in ['datev', 'fec', 'sage50', 'pennylane_api']) {
        expect(targets, isNot(contains(id)), reason: id);
      }
      for (final id in [
        'abacus_abaconnect',
        'sage50_extra_ch',
        'infoniqa_one',
        'klara',
        'run_my_accounts',
      ]) {
        expect(targets[id]!.capability.state,
            QualificationState.specificationNeeded, reason: id);
        expect(targets[id]!.capability.producible, isFalse, reason: id);
      }
      for (final country in ['DE', 'FR', 'GB']) {
        expect(targetsFor(country, reference: ActiveTaxReference.current).map((t) => t.id),
            isNot(anyOf(contains('banana_transactions'), contains('bexio_api'))),
            reason: country);
      }
    });

    test('Portugal gets its own SAF-T', () {
      expect(formatsFor('PT', reference: ActiveTaxReference.current).map((f) => f.id), contains('saft_pt'));
      expect(formatsFor('FR', reference: ActiveTaxReference.current).map((f) => f.id), isNot(contains('saft_pt')));
    });

    test('every supported country gets at least one usable export', () {
      // The ten with no mandate would otherwise reach an empty sheet.
      for (final country in [
        'FR', 'DE', 'BE', 'ES', 'IT', 'LU', 'CH', 'AT',
        'NL', 'PT', 'GB', 'NO', 'US', 'CA',
      ]) {
        expect(formatsFor(country, reference: ActiveTaxReference.current), isNotEmpty, reason: country);
        expect(formatsFor(country, reference: ActiveTaxReference.current).map((f) => f.id),
            contains('accountant_csv'),
            reason: '$country must always have the honest fallback');
      }
    });

    test('the regulatory file comes FIRST where there is one', () {
      // Someone under audit is looking for one specific file.
      expect(formatsFor('FR', reference: ActiveTaxReference.current).first.id, 'fec');
      expect(formatsFor('PT', reference: ActiveTaxReference.current).first.id, 'saft_pt');
      expect(formatsFor('NO', reference: ActiveTaxReference.current).first.id, 'saft_no');
      expect(formatsFor('LU', reference: ActiveTaxReference.current).first.id, 'faia_lu');
    });
  });

  group('no format claims more than it can support', () {
    test('only files an authority actually asks for are regulatory', () {
      final regulatory = [
        for (final f in accountingTargets.map((t) => t.format).nonNulls)
          if (f.claim == FormatClaim.regulatory) f.id,
      ];
      // #2379 — the SAF-T Financial of Norway and Luxembourg, written to
      // their authorities' published schemas.
      expect(regulatory,
          unorderedEquals(['fec', 'saft_pt', 'saft_no', 'faia_lu']),
          reason: 'widening this set needs the authority\'s own spec — '
              'DATEV and Sage are read by a PERSON who posts them, which '
              'is why they can be produced without a ledger at all');
    });

    test('Portugal declares the certification gap', () {
      // The spec is met and the software is not certified. Both are
      // true, and an owner who reads only the first has been misled by
      // omission.
      expect(safTPtFormat.uncertifiedSoftware, isTrue);
      final sheet = File('lib/features/money/presentation/widgets/'
              'accounting_export_sheet.dart')
          .readAsStringSync();
      expect(sheet, contains('uncertifiedSoftware'));
      expect(sheet, contains("ValueKey('accounting-export-uncertified')"));
    });

    test('the generic SAF-T calls itself a subset, not a filing', () {
      expect(safTFormat.claim, FormatClaim.subset);
    });

    test('the audit trail is never named an audit FILE', () {
      // A national audit file is a regulated artefact with a schema and
      // a validator. Calling this one would be the overclaim the whole
      // registry exists to prevent.
      final source =
          File('lib/features/money/domain/audit_trail.dart').readAsStringSync();
      expect(auditTrailFormat.claim, isNot(FormatClaim.regulatory));
      final csv = buildAuditTrailCsv(
        events: const [],
        generatedAt: DateTime(2026, 5),
        workspaceName: 'Pézenas',
        currencyCode: 'EUR',
      );
      expect(csv, contains('not a regulated audit file'));
      expect(source, contains('CALLED A TRAIL, NEVER AN "AUDIT FILE"'));
    });
  });

  group('DATEV gets the traps right', () {
    String build({DateTime? issuedAt}) => buildDatevFile(DatevRequest(currency: 'EUR', detail: datevCollective, 
          invoices: [inv(issuedAt: issuedAt, vat: _vat20)],
          matches: {'i1': match()},
          accounts: DatevAccounts( reference: ActiveTaxReference.current, chartCountry: 'DE'),
          from: DateTime(2026),
          to: DateTime(2026, 12, 31),
          generatedAt: DateTime(2026, 5, 1, 9),
          consultantNumber: '1234567',
          clientNumber: '54321', dayOf: WorkspaceTime.dateOf));

    test('Belegdatum is DDMM — a full date lands in the wrong period', () {
      // The year comes from the header's fiscal-year start. This is the
      // failure that is SILENT, which is why it is pinned.
      expect(build(issuedAt: DateTime(2026, 3, 14)), contains(';1403;'));
      expect(build(issuedAt: DateTime(2026, 3, 14)),
          isNot(contains('2026-03-14')));
    });

    test('amounts are positive and the direction is the S/H flag', () {
      final file = build();
      expect(file, contains('120,00;"S"'),
          reason: 'comma decimal, positive, direction in the flag');
      expect(file, isNot(contains('-120,00')));
    });

    test('Festschreibung is 0 — locking books is the accountant\'s call',
        () {
      // Field 20 of the header.
      final header = build().split('\r\n').first.split(';');
      expect(header[20], '0');
    });

    test('a voided invoice is not booked', () {
      final file = buildDatevFile(DatevRequest(currency: 'EUR', detail: datevCollective, 
        invoices: [inv(voidedAt: DateTime(2026, 3, 20), vat: _vat20)],
        matches: const {},
        accounts: DatevAccounts( reference: ActiveTaxReference.current, chartCountry: 'DE'),
        from: DateTime(2026),
        to: DateTime(2026, 12, 31),
        generatedAt: DateTime(2026, 5),
        consultantNumber: '1',
        clientNumber: '2', dayOf: WorkspaceTime.dateOf));
      expect(file, isNot(contains('INV-1')));
    });

    test('a PENDING settlement is not booked', () {
      // Booking it would put money in the ledger the workspace has not
      // agreed it received (0067).
      final file = buildDatevFile(DatevRequest(currency: 'EUR', detail: datevCollective, 
        invoices: [inv(vat: _vat20)],
        matches: {'i1': match(status: 'pending')},
        accounts: DatevAccounts( reference: ActiveTaxReference.current, chartCountry: 'DE'),
        from: DateTime(2026),
        to: DateTime(2026, 12, 31),
        generatedAt: DateTime(2026, 5),
        consultantNumber: '1',
        clientNumber: '2', dayOf: WorkspaceTime.dateOf));
      expect('Zahlung'.allMatches(file).length, 0);
    });
  });

  group('Sage gets the traps right', () {
    String build({List<InvoiceVatTotal> vat = const []}) =>
        sageOfInvoices([inv(vat: vat)], {'i1': match()});

    test('an invoice is SI and its receipt is SR', () {
      // Getting SI/SC or SI/SR backwards does not error — it moves the
      // debtor balance the wrong way, silently.
      final rows = build(vat: _vat20).trim().split('\r\n');
      expect(rows[1], startsWith('SI,'));
      expect(rows[2], startsWith('SR,'));
    });

    test('net and tax are SEPARATE — Sage derives neither', () {
      // Handing it the gross as Net would overstate turnover by the tax
      // on every line.
      final row = build(vat: _vat20).trim().split('\r\n')[1];
      expect(row, contains('100.00'));
      expect(row, contains('20.00'));
      expect(row, isNot(contains('120.00')));
    });

    test('dates are DD/MM/YYYY — Sage is a UK product', () {
      // An ISO date imports as a different day for the first twelve of
      // every month.
      expect(build(vat: _vat20), contains('14/03/2026'));
    });

    test('a receipt carries NO tax, or the VAT return doubles it', () {
      final receipt = build(vat: _vat20).trim().split('\r\n')[2];
      expect(receipt, contains(SageAccounts(reference: ActiveTaxReference.current).noTax));
      expect(receipt.split(',')[9], '0.00');
    });

    test('an untaxed invoice is out of scope (T9), not zero-rated (T0)', () {
      // A zero-RATED supply still belongs on the VAT return; an
      // out-of-scope one does not.
      expect(build(), contains(SageAccounts(reference: ActiveTaxReference.current).noTax));
      expect(build(), isNot(contains(',T0,')));
    });
  });

  group('Sage 50 UK: credit notes and one code per rate (#2359)', () {
    List<String> rows(Invoice invoice) =>
        sageOfInvoices([invoice], const {}).trim().split('\r\n');

    test('a credit note is an SC with positive amounts, never a negative SI',
        () {
      final credit = inv(totalCents: -12000, vat: [
        const InvoiceVatTotal(
          percent: 20,
          category: 'S',
          grossCents: -12000,
          netCents: -10000,
          vatCents: -2000,
        ),
      ]);
      final row = rows(credit)[1].split(',');
      expect(row[0], 'SC');
      expect(row[7], '100.00');
      expect(row[8], 'T1');
      expect(row[9], '20.00');
    });

    test('T1 standard, T5 reduced, T0 zero-rated, T2 exempt: a row per rate',
        () {
      const parts = [
        InvoiceVatTotal(
            percent: 20, category: 'S', grossCents: 12000, netCents: 10000, vatCents: 2000),
        InvoiceVatTotal(
            percent: 5, category: 'S', grossCents: 10500, netCents: 10000, vatCents: 500),
        InvoiceVatTotal(
            percent: 0, category: 'Z', grossCents: 3000, netCents: 3000, vatCents: 0),
        InvoiceVatTotal(
            percent: 0, category: 'E', grossCents: 4000, netCents: 4000, vatCents: 0),
      ];
      final lines = rows(inv(totalCents: 29500, vat: parts)).skip(1).toList();
      expect(lines.map((l) => l.split(',')[8]), ['T1', 'T5', 'T0', 'T2']);
      expect(lines.map((l) => l.split(',')[0]).toSet(), {'SI'});
      expect(lines.map((l) => l.split(',')[7]),
          ['100.00', '100.00', '30.00', '40.00']);
    });
  });

  group('the honest CSV keeps what the mapped formats must drop', () {
    String build({Invoice? invoice, InvoiceMatch? m}) => buildAccountantCsv(
          invoices: [invoice ?? inv(vat: _vat20)],
          matches: m == null ? const {} : {'i1': m},
          generatedAt: DateTime(2026, 5),
          workspaceName: 'Pézenas',
        );

    test('it says in its own header that it is not a journal', () {
      expect(build(), contains('NOT a journal'));
    });

    test('a voided invoice STAYS — a missing number is what gets asked '
        'about', () {
      final csv = build(
        invoice: inv(
          voidedAt: DateTime(2026, 3, 20),
          voidedByName: 'Owner',
          vat: _vat20,
        ),
      );
      expect(csv, contains('INV-1'));
      expect(csv, contains('voided'));
      expect(csv, contains('Owner'));
    });

    test('a PENDING settlement is shown, not filtered', () {
      // There is no ledger here to protect, and hiding it would leave an
      // invoice looking unpaid while someone is mid-validation.
      expect(build(m: match(status: 'pending')), contains('pending'));
    });
  });

  group('the audit trail is a trail', () {
    test('a void is its OWN event, on its own date', () {
      // Folding it into the invoice row would put a cancellation on the
      // issue date and lose the gap between them — the interesting part.
      final events = buildAuditEvents(
        timezone: 'Europe/Paris',
        invoices: [
          inv(voidedAt: DateTime(2026, 3, 20), voidedByName: 'Owner'),
        ],
        matches: const {},
      );
      expect(events.map((e) => e.kind), containsAll(['invoice', 'void']));
      final voided = events.firstWhere((e) => e.kind == 'void');
      expect(voided.at, DateTime(2026, 3, 20));
      expect(voided.actor, 'Owner');
      expect(voided.amountCents, isNegative,
          reason: 'it takes back exactly what the invoice charged');
    });

    test('events come out chronological', () {
      final events = buildAuditEvents(
        timezone: 'Europe/Paris',
        invoices: [
          inv(issuedAt: DateTime(2026, 3, 14)),
          inv(id: 'i2', number: 'INV-2', issuedAt: DateTime(2026, 1, 9)),
        ],
        matches: {'i1': match(at: DateTime(2026, 4, 2))},
      );
      final dates = events.map((e) => e.at).toList();
      expect(dates, orderedEquals([...dates]..sort()));
      expect(events.first.reference, 'INV-2');
    });

    test('a settlement never precedes the invoice it settles', () {
      final events = buildAuditEvents(
        timezone: 'Europe/Paris',
        invoices: [inv()],
        matches: {'i1': match(at: DateTime(2026, 4, 2))},
      );
      final invoiceAt = events.firstWhere((e) => e.kind == 'invoice').at;
      final paidAt = events.firstWhere((e) => e.kind == 'payment').at;
      expect(paidAt.isAfter(invoiceAt), isTrue);
    });

    test('a name with a comma cannot shift the columns', () {
      final csv = buildAuditTrailCsv(
        events: buildAuditEvents(
          timezone: 'Europe/Paris',
          invoices: [inv(memberName: 'Sample, Alex')],
          matches: const {},
        ),
        generatedAt: DateTime(2026, 5),
        workspaceName: 'Pézenas',
        currencyCode: 'EUR',
      );
      expect(csv, contains('"Sample, Alex"'));
    });
  });

  group('SAF-T postings: real double entry, honestly scoped', () {
    // The claim I had to correct twice. The app cannot STORE arbitrary
    // ledger transactions — but it has derived the sales-cycle postings
    // deterministically since 0074, which is exactly what the FEC does.
    // So the file can carry them. What it cannot claim is that they are
    // the entity's BOOKS: no rent, no payroll, no bank charges, no
    // equipment ever passes through this system.
    const accounts = SafTLedgerAccounts(
      customers: '411000',
      revenue: '706000',
      bank: '512000',
      vat: '445710',
    );

    String build({SafTLedgerAccounts? ledger}) => buildSafTFile(SafTRequest(
          invoices: [inv(vat: _vat20)],
          matches: {'i1': match()},
          company: const InvoiceParty(name: 'Pézenas', country: 'FR'),
          currency: 'EUR',
          softwareVersion: '1.0.0',
          createdAt: DateTime(2026, 5),
          lineText: (line) => line.label,
          ledgerAccounts: ledger, reference: ActiveTaxReference.current,
        ));

    test('no mapping means NO section — never invented numbers', () {
      // The ELEMENT, not the word: the header comment names it precisely
      // to say it is absent.
      expect(build(), isNot(contains('<GeneralLedgerEntries>')));
      expect(build(), contains('omitted on purpose'));
    });

    test('with a mapping the postings appear and BALANCE', () {
      final xml = build(ledger: accounts);
      expect(xml, contains('<GeneralLedgerEntries>'));
      // 120.00 invoice + 120.00 settlement on each side.
      expect(xml, contains('<TotalDebit>240.00</TotalDebit>'));
      expect(xml, contains('<TotalCredit>240.00</TotalCredit>'));
    });

    test('the invoice books gross to customers, net + VAT to revenue', () {
      final xml = build(ledger: accounts);
      expect(xml, contains('<AccountID>411000</AccountID>'));
      expect(xml, contains('<DebitAmount>120.00</DebitAmount>'));
      expect(xml, contains('<CreditAmount>100.00</CreditAmount>'));
      expect(xml, contains('<CreditAmount>20.00</CreditAmount>'),
          reason: 'the tax sits in its own account, one pair per rate — '
              'that is what lets a mixed-rate month reconcile');
    });

    test('the header REFUSES to let postings read as complete books', () {
      // The whole reason this can ship: the file says what it is.
      final xml = build(ledger: accounts);
      expect(xml, contains('SALES CYCLE ONLY'));
      expect(xml, contains('NOT the complete books'));
      expect(xml, contains('payroll'),
          reason: 'naming what is missing beats saying "partial"');
    });

    test('Portugal is never offered postings', () {
      // Under TaxAccountingBasis 'F' the ledger sections are not part of
      // the declaration at all, so adding them would break the very
      // thing that makes that file valid.
      final export =
          File('lib/features/money/presentation/accounting_export_saft_audit.dart')
              .readAsStringSync();
      expect(export, contains('if (!portugal)'));
    });
  });
}
