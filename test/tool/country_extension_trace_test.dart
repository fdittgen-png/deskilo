// SPDX-License-Identifier: AGPL-3.0-or-later
//
// One country that exists only in this test, ZZ, traced through the steps of
// docs/guides/ADDING_A_COUNTRY.md: its shared reference data is configuration
// that changes the coverage without code; a regional exception is one more
// reference row; the EN 16931 standard writes its e-invoice with no module of
// its own; one custom contribution (a VAT filing writer) is registered in a
// test composition, where a second provider or another contract version is
// refused; and its removal refuses the operation again while what was
// written and sent before stays readable and the removal check says what it
// could not see.
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:deskilo/core/jurisdiction/installed_invoice_rules.dart';
import 'package:deskilo/core/jurisdiction/installed_payment_slips.dart';
import 'package:deskilo/core/jurisdiction/jurisdiction_resolver.dart';
import 'package:deskilo/core/vat/tax_reference_active.dart';
import 'package:deskilo/features/money/application/channel_einvoice_xml.dart';
import 'package:deskilo/features/money/application/jurisdiction/installed_coverage.dart';
import 'package:deskilo/features/money/application/jurisdiction/installed_invoice_profiles.dart';
import 'package:deskilo/features/money/application/jurisdiction/installed_vat_filings.dart';
import 'package:deskilo/features/money/application/save_vat_filing_file.dart';
import 'package:deskilo/features/money/domain/einvoice_gateway.dart';
import 'package:deskilo/features/money/domain/invoice_line_text.dart';
import 'package:deskilo/features/money/domain/vat_filing_files.dart';
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:deskilo_jurisdiction_api/deskilo_jurisdiction_api.dart';
import 'package:deskilo_tax_reference/deskilo_tax_reference.dart';
import 'package:deskilo_vat_declaration/deskilo_vat_declaration.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../tool/jurisdiction_removal/removal_check.dart';
import '../core/jurisdiction/support/fake_vat_filing.dart';
import '../lint/lint_sources.dart';

/// The test country: a user-assigned ISO code no catalogue will ever list.
const _zz = 'ZZ';

/// A reference row of [_zz] in force since 2020, as the store keeps it.
TaxReferenceRow _row(String key, TaxValue value) => TaxReferenceRow(
  country: _zz,
  key: key,
  validFrom: '2020-01-01',
  value: value,
  source: 'test',
  confirmed: false,
);

/// The standard rate of [_zz]: one row of shared reference data.
const _standard = RateValue(
  label: 'standard',
  percent: 15,
  group: 'standard',
  category: 'S',
);

/// The coverage of [_zz] as the read model derives it from what is passed:
/// catalogue membership, installed modules and the reference rows.
CountryCoverage _coverage({
  bool inCatalogue = true,
  CountryModules modules = const CountryModules(installed: true),
  List<TaxReferenceRow> rows = const [],
  Map<CoverageOperation, EvidenceStanding> standings = const {},
}) => countryCoverage(
  country: _zz,
  inCatalogue: inCatalogue,
  modules: modules,
  reference: TaxReferenceSet(rows),
  evidence: CoverageEvidence(standings: standings),
);

/// The modules [_zz] has once its VAT writer of [installed] is registered,
/// read from the composition the way the installed coverage reads it.
CountryModules _modulesWith(List<VatFilingContribution> installed) {
  final writer = switch (resolveCapability(
    JurisdictionOperation.vatFiling,
    const LegalContext(countryCode: _zz),
    installed,
  )) {
    Resolved(:final contribution) => contribution.descriptor,
    Refused() => null,
  };
  return CountryModules(
    installed: true,
    vatWriter: writer?.moduleId,
    vatFormatVersion: writer?.formatVersion ?? '',
  );
}

/// The business in [_zz] that files.
const _party = VatFilingParty(
  countryCode: _zz,
  name: 'Fakeland Space',
  street: '1 Test Road',
  postalCode: '0000',
  city: 'Testville',
  vatId: 'ZZ123',
  legalId: '',
);

/// A prepared March declaration of [_party] with one line at the standard rate.
VatDeclaration _declaration() => VatDeclaration(
  id: 'd',
  workspaceId: 'w',
  periodStart: DateTime(2026, 3),
  periodEnd: DateTime(2026, 3, 31),
  status: 'prepared',
  lines: const [
    VatDeclarationLine(
      percent: 15,
      grossCents: 11500,
      netCents: 10000,
      vatCents: 1500,
      invoiceCount: 1,
    ),
  ],
  totalNetCents: 0,
  totalVatCents: 0,
  currency: 'EUR',
  invoiceCount: 1,
  createdAt: DateTime.utc(2026, 4),
);

/// Saves the declaration through the host's own seam with [installed] as the
/// composition, and returns the bytes the file saver received.
Future<Uint8List> _saveWith(List<VatFilingContribution> installed) async {
  Uint8List? saved;
  final save = SaveVatFilingFile(
    // The file saver keeps the bytes instead of writing a file.
    ({required Uint8List bytes, required String fileName}) async {
      saved = bytes;
      return fileName;
    },
    () => DateTime.utc(2026, 4, 2),
    party: _party,
    installed: installed,
    reference: ActiveTaxReference.current,
  );
  await save(_declaration(), facts: const VatFilingFacts(taxNumber: 'TN-1'));
  return saved!;
}

/// An invoice issued by a seller in [_zz] to a buyer in [_zz].
EInvoiceInput _invoiceInput() {
  const seller = InvoiceParty(
    name: 'Fakeland Space',
    street: '1 Test Road',
    city: 'Testville',
    postalCode: '0000',
    country: _zz,
    vatId: 'ZZ123',
    vatRegime: 'vat_registered',
  );
  const buyer = InvoiceParty(
    name: 'Studio Test',
    street: '2 Test Road',
    city: 'Testville',
    postalCode: '0001',
    country: _zz,
    vatId: 'ZZ456',
  );
  final invoice = Invoice(
    id: 'inv-zz',
    workspaceId: 'w',
    memberId: 'm',
    number: 'ZZ-2026/0001',
    issuedAt: DateTime(2026, 9, 30),
    period: '2026-09',
    title: '2026-09',
    lines: const [
      InvoiceLine(
        kind: 'subscription',
        label: '50',
        amountCents: 11500,
        vatPercent: 15,
        vatCategory: 'S',
      ),
    ],
    vatTotals: const [
      InvoiceVatTotal(
        percent: 15,
        category: 'S',
        grossCents: 11500,
        netCents: 10000,
        vatCents: 1500,
      ),
    ],
    totalCents: 11500,
    currency: 'EUR',
    memberName: 'Studio Test',
    memberAddress: '',
    workspaceName: 'Fakeland Space',
    workspaceAddress: '',
    issuerName: 'Test',
    signature: 'f' * 64,
  );
  return EInvoiceInput(
    paymentReferenceRules: installedPaymentReferenceRules,
    nationalRules: installedNationalInvoiceRules,
    invoice: invoice,
    seller: seller,
    buyer: buyer,
    lineText: (line) => invoiceLineText(const ReportStrings(), line),
    reference: ActiveTaxReference.current,
  );
}

void main() {
  group('shared reference data is configuration', () {
    test('a country outside the catalogue is unknown in every operation', () {
      final c = _coverage(inCatalogue: false);
      expect(c.cells.values.map((v) => v.status).toSet(), {
        CoverageStatus.unknown,
      });
    });

    test('in the catalogue with no module, it is catalogue only', () {
      final c = _coverage(
        modules: const CountryModules(),
        rows: [_row('standard', _standard)],
      );
      // Only what a national module carries can be "catalogue only"; banking, holidays and payments are read from
      // the catalogue's data or a source serving every country, so this bare fixture leaves them to that reading.
      final national = CoverageOperation.values.where((op) => op.national);
      expect(national.map((op) => c[op].status).toSet(), {
        CoverageStatus.catalogueOnly,
      });
      final derived = CoverageOperation.values.where((op) => !op.national);
      expect(
        derived.map((op) => c[op].status),
        everyElement(isNot(CoverageStatus.catalogueOnly)),
      );
    });

    test('its VAT rates, data and not code, turn an unknown filing into an '
        'unavailable one', () {
      expect(
        _coverage()[CoverageOperation.vatFiling].status,
        CoverageStatus.unknown,
      );
      final withRates = _coverage(rows: [_row('standard', _standard)]);
      expect(
        withRates[CoverageOperation.vatFiling].status,
        CoverageStatus.unavailable,
      );
      expect(withRates.reference, ReferenceConfirmation.none);
    });
  });

  group('an optional regional exception is one reference row', () {
    const split = RateComponentValue(
      percent: 15,
      components: [
        RateComponent(scheme: 'VAT', authority: 'national', percent: 10),
        RateComponent(scheme: 'RST', authority: 'ZZ-A', percent: 5),
      ],
    );

    test('a split of the combined rate adds up to the tax and moves no '
        'total', () {
      final reference = TaxReferenceSet([
        _row('standard', _standard),
        _row('15', split),
      ]);
      final parts = vatComponentsOf(_zz, 15, 10000, 1500, reference: reference);
      expect([for (final p in parts) p.taxCents], [1000, 500]);
      expect(
        vatComponentsOf('FR', 15, 10000, 1500, reference: reference),
        isEmpty,
      );
    });

    test('a second, different split of the same rate on a common day is '
        'refused before it is written', () {
      final reference = TaxReferenceSet([_row('15', split)]);
      expect(
        reference.rateComponentConflict(
          country: _zz,
          key: '15-b',
          percent: 15,
          components: const [
            RateComponent(scheme: 'VAT', authority: 'national', percent: 15),
          ],
          validFrom: '2026-01-01',
        ),
        isNotNull,
      );
    });
  });

  test('an existing standards implementation writes its e-invoice with no '
      'module of its own', () {
    final cell = _coverage()[CoverageOperation.einvoiceGeneration];
    expect(cell.detail, EInvoiceFormat.en16931Ubl.name);
    final xml = buildChannelEInvoiceXml(
      EInvoiceFormat.en16931Ubl,
      _invoiceInput(),
      profiles: installedInvoiceProfiles,
    );
    expect(xml, startsWith('<?xml'));
    expect(xml, contains('ZZ-2026/0001'));
  });

  group('one custom contribution', () {
    final composition = [
      ...installedVatFilings,
      const FakeVatFilingContribution(_zz),
    ];

    test('registered in a composition, it is what the coverage and the host '
        'resolve', () async {
      final cell = _coverage(
        modules: _modulesWith(composition),
        rows: [_row('standard', _standard)],
      )[CoverageOperation.vatFiling];
      expect(
        cell,
        const CoverageCell(
          CoverageStatus.testOnly,
          'fake.zz.vat_filing fake-text',
        ),
      );
      expect(
        utf8.decode(await _saveWith(composition)),
        'FAKE ZZ 2026-03-01 1 TN-1\n',
      );
    });

    test('a recorded proof whose component moved reads stale, never '
        'qualified', () {
      final cell = _coverage(
        modules: _modulesWith(composition),
        standings: const {CoverageOperation.vatFiling: EvidenceStanding.stale},
      )[CoverageOperation.vatFiling];
      expect(cell.status, CoverageStatus.stale);
    });

    test('a second provider of the same capability is refused', () {
      final twice = [...composition, const FakeVatFilingContribution(_zz)];
      final r = resolveCapability(
        JurisdictionOperation.vatFiling,
        const LegalContext(countryCode: _zz),
        twice,
      );
      expect((r as Refused).kind, RefusalKind.conflictingJurisdiction);
    });

    test('a contribution written against another contract is refused', () {
      final r = resolveCapability(
        JurisdictionOperation.vatFiling,
        const LegalContext(countryCode: _zz),
        [
          ...installedVatFilings,
          const FakeVatFilingContribution(_zz, contractVersion: '0'),
        ],
      );
      expect((r as Refused).kind, RefusalKind.contractMismatch);
    });
  });

  group('its removal', () {
    test('the operation is refused again, and the coverage says so', () {
      final r = resolveCapability(
        JurisdictionOperation.vatFiling,
        const LegalContext(countryCode: _zz),
        installedVatFilings,
      );
      expect((r as Refused).kind, RefusalKind.unknownJurisdiction);
      expect(
        _coverage(
          modules: _modulesWith(installedVatFilings),
          rows: [_row('standard', _standard)],
        )[CoverageOperation.vatFiling].status,
        CoverageStatus.unavailable,
      );
    });

    test('a file written before still names the module and versions that '
        'wrote it', () {
      final provenance = const FakeVatFilingContribution(_zz).descriptor
          .toProvenance();
      expect(provenance, {
        'module_id': 'fake.zz.vat_filing',
        'implementation_version': '1',
        'contract_version': jurisdictionContractVersion,
        'format_version': 'fake-text',
        'capability_id': 'vat_filing.ZZ',
      });
    });

    test('a transmission through a connector no longer offered is still read, '
        'with its receipt and document hash', () {
      final t = InvoiceTransmission.fromRow({
        'invoice_id': 'inv-zz',
        'id': 'tx-zz',
        'phase': 'settled',
        'status': 'accepted',
        'sent_at': '2026-05-01T09:00:00Z',
        'provider': 'zz_platform',
        'format': 'zzXml',
        'document_hash': 'a' * 64,
        'receipt': {'notification': 'OK'},
      });
      expect(t.provider, EInvoiceProvider.unknown);
      expect(t.format, 'zzXml');
      expect(t.documentHash, 'a' * 64);
      expect(t.receipt['notification'], 'OK');
    });

    group('the removal check', () {
      late String root;

      setUp(() {
        root = createTemporaryFixture('country_trace').directory.path;
        void write(String path, String text) => File('$root/$path')
          ..createSync(recursive: true)
          ..writeAsStringSync(text);
        write(
          'packages/deskilo_jurisdiction_zz/pubspec.yaml',
          'name: deskilo_jurisdiction_zz\n',
        );
        write(
          'lib/installed_vat_filings.dart',
          "import 'package:deskilo_jurisdiction_zz/zz.dart';\n",
        );
      });

      tearDown(() => directoryAt(root).deleteSync(recursive: true));

      test('a module only the composition names is removable in source, but '
          'not proven without the installation facts', () {
        final report = removalCheck(root, 'deskilo_jurisdiction_zz');
        expect(report.removable, isTrue);
        expect(report.proven, isFalse);
      });

      test('an unsettled transmission anywhere in the installation blocks '
          'it', () {
        final report = removalCheck(
          root,
          'deskilo_jurisdiction_zz',
          facts: RemovalFacts.fromJson({
            'scope': 'installation',
            'workspaces': [
              {
                'workspace_id': 'w-1',
                'unsettled_transmissions': [
                  {'transmission_id': 'tx-zz'},
                ],
              },
            ],
          }),
        );
        expect(report.removable, isFalse);
        expect(report.blockers.map((b) => '$b'), [
          'pendingSubmission: tx-zz (space w-1)',
        ]);
      });

      test('another file importing the module blocks it', () {
        File('$root/lib/money.dart').writeAsStringSync(
          "import 'package:deskilo_jurisdiction_zz/zz.dart';\n",
        );
        final report = removalCheck(root, 'deskilo_jurisdiction_zz');
        expect(report.blockers.map((b) => '$b'), [
          'dependentSource: lib/money.dart',
        ]);
      });
    });
  });
}
