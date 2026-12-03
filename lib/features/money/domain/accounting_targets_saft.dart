// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #2379 — the SAF-T Financial targets: the general ledger of a local book
// as the OECD tree, restricted per country (saf_t_financial.dart; Romania's
// D406 in saf_t_financial_ro.dart), and
// Denmark's routes, where the duty is a registered bookkeeping system
// rather than a file.
import 'package:deskilo_tax_reference/deskilo_tax_reference.dart' show TaxReferenceSet;

import 'accounting_format.dart';

/// Skatteetaten's SAF-T Financial 1.30. Regulatory: written to the
/// published schema it is read against in CI, and refused while an account
/// or a tax code has no standard code of Norway's code lists.
const _saftNoFormat = AccountingFormat(
  id: 'saft_no',
  kind: ExportKind.saftFinancial,
  sources: SourceRequirements.postedOnlyWithOpening,
  claim: FormatClaim.regulatory,
  extension: 'xml',
  needsLegalId: true,
);

/// Luxembourg's FAIA 2.01, refused while an account has no standard
/// account or a party no postal address.
const _faiaLuFormat = AccountingFormat(
  id: 'faia_lu',
  kind: ExportKind.saftFinancial,
  sources: SourceRequirements.postedOnlyWithOpening,
  claim: FormatClaim.regulatory,
  extension: 'xml',
  needsLegalId: true,
);

/// #2379 — Erhvervsstyrelsen's SAF-T Financial 2.1, read against the
/// published schema in CI; refused while the company has no VAT
/// registration or bank account, or a party no street address. An
/// exchange file, not a regulatory one: Denmark's duty is a registered
/// bookkeeping system, which this file does not make DesKilo.
const _saftDkFormat = AccountingFormat(
  id: 'saft_dk',
  kind: ExportKind.saftFinancial,
  sources: SourceRequirements.postedOnlyWithOpening,
  claim: FormatClaim.exchange,
  extension: 'xml',
  needsLegalId: true,
);

/// #2379 — ANAF's D406 tree (Ro_SAFT 2.4.9), read against the published
/// schema in CI; refused while an account has no national chart account, a
/// rate no ANAF code, or the company no bank account. An exchange file,
/// not the return: the monthly D406 also carries the source documents,
/// which this file leaves empty, and goes through ANAF's own validator.
const _saftRoFormat = AccountingFormat(
  id: 'saft_ro',
  kind: ExportKind.saftFinancial,
  sources: SourceRequirements.postedOnlyWithOpening,
  claim: FormatClaim.exchange,
  extension: 'xml',
  needsLegalId: true,
);

/// #2379 — the BMF's SAF-T AT 1.01 (the OECD 1.0 tree), read against the
/// published schema in CI; refused while an account has no account of the
/// Austrian standard chart, or the header no profit basis, industry code or
/// house number. An exchange file for the tax audit's data provision (BAO
/// §§ 131, 132), handed over on request, not a return.
const _saftAtFormat = AccountingFormat(
  id: 'saft_at',
  kind: ExportKind.saftFinancial,
  sources: SourceRequirements.postedOnlyWithOpening,
  claim: FormatClaim.exchange,
  extension: 'xml',
  // needsLegalId stays off: the Steuernummer is asked at export, and a
  // sole proprietor has no company-register number.
);

/// The OECD 2.0 tree with the ledger, no national restriction: what an
/// auditor's or an accountant's software reads anywhere.
const _saftOecdFullFormat = AccountingFormat(
  id: 'saft_oecd_full',
  kind: ExportKind.saftFinancial,
  sources: SourceRequirements.postedOnlyWithOpening,
  claim: FormatClaim.exchange,
  extension: 'xml',
  needsLegalId: true,
);

const _ledgerOperations = {
  AccountingOperation.sale,
  AccountingOperation.credit,
  AccountingOperation.receipt,
  AccountingOperation.refund,
  AccountingOperation.writeOff,
  AccountingOperation.expense,
};

/// The SAF-T Financial targets, the national ones first.
const List<AccountingTarget> safTFinancialTargets = [
  AccountingTarget(
    id: 'saft_no',
    vendor: 'Skatteetaten',
    authority: true,
    product: 'SAF-T Financial',
    edition: '1.30',
    countries: {'NO'},
    transport: AccountingTransport.file,
    payload: AccountingPayload.journal,
    operations: _ledgerOperations,
    taxCodeModel: TaxCodeModel.perRate,
    format: _saftNoFormat,
  ),
  AccountingTarget(
    id: 'faia_lu',
    vendor: "Administration de l'enregistrement",
    authority: true,
    product: 'FAIA',
    edition: '2.01',
    countries: {'LU'},
    transport: AccountingTransport.file,
    payload: AccountingPayload.journal,
    operations: _ledgerOperations,
    taxCodeModel: TaxCodeModel.perRate,
    format: _faiaLuFormat,
  ),
  AccountingTarget(
    id: accountingTargetJpkPoland,
    vendor: 'Polish Ministry of Finance',
    authority: true,
    product: 'JPK_KR_PD',
    edition: '(1) v1-1',
    countries: {'PL'},
    transport: AccountingTransport.file,
    payload: AccountingPayload.journal,
    operations: _ledgerOperations,
    taxCodeModel: TaxCodeModel.perRate,
  ),
  AccountingTarget(
    id: 'saft_ro',
    vendor: 'ANAF',
    authority: true,
    product: 'SAF-T (D406)',
    edition: '2.4.9',
    countries: {'RO'},
    transport: AccountingTransport.file,
    payload: AccountingPayload.journal,
    operations: _ledgerOperations,
    taxCodeModel: TaxCodeModel.perRate,
    format: _saftRoFormat,
  ),
  AccountingTarget(
    id: 'saft_at',
    vendor: 'BMF',
    authority: true,
    product: 'SAF-T AT',
    edition: '1.01',
    countries: {'AT'},
    transport: AccountingTransport.file,
    payload: AccountingPayload.journal,
    operations: _ledgerOperations,
    taxCodeModel: TaxCodeModel.perRate,
    format: _saftAtFormat,
  ),
  // Denmark (Bogføringsloven 2022): the duty is to keep the books in a
  // registered digital bookkeeping system; DesKilo is not one. The two
  // lawful routes are delivering to a registered system and the
  // Erhvervsstyrelsen's SAF-T DK standard export (#2379: the file, 2.1).
  AccountingTarget(
    id: 'denmark_registered_system',
    vendor: 'Erhvervsstyrelsen',
    authority: true,
    product: 'Registered digital bookkeeping system',
    edition: 'Bogføringsloven 2022',
    countries: {'DK'},
    transport: AccountingTransport.api,
    payload: AccountingPayload.documents,
    operations: _ledgerOperations,
    taxCodeModel: TaxCodeModel.perRate,
  ),
  AccountingTarget(
    id: 'saft_dk',
    vendor: 'Erhvervsstyrelsen',
    authority: true,
    product: 'SAF-T DK',
    edition: '2.1',
    countries: {'DK'},
    transport: AccountingTransport.file,
    payload: AccountingPayload.journal,
    operations: _ledgerOperations,
    taxCodeModel: TaxCodeModel.perRate,
    format: _saftDkFormat,
  ),
  // The registered systems a Danish space delivers to: candidates, each
  // waiting for its API agreement.
  AccountingTarget(
    id: 'economic_api',
    vendor: 'Visma',
    product: 'e-conomic',
    edition: 'REST API',
    countries: {'DK'},
    transport: AccountingTransport.api,
    payload: AccountingPayload.documents,
    operations: _ledgerOperations,
    taxCodeModel: TaxCodeModel.perRate,
  ),
  AccountingTarget(
    id: 'dinero_api',
    vendor: 'Visma',
    product: 'Dinero',
    edition: 'API',
    countries: {'DK'},
    transport: AccountingTransport.api,
    payload: AccountingPayload.documents,
    operations: _ledgerOperations,
    taxCodeModel: TaxCodeModel.perRate,
  ),
  AccountingTarget(
    id: 'billy_api',
    vendor: 'Billy',
    product: 'Billy',
    edition: 'API v2',
    countries: {'DK'},
    transport: AccountingTransport.api,
    payload: AccountingPayload.documents,
    operations: _ledgerOperations,
    taxCodeModel: TaxCodeModel.perRate,
  ),
  AccountingTarget(
    id: 'saft_oecd_full',
    vendor: 'OECD',
    authority: true,
    product: 'SAF-T',
    edition: '2.0, general ledger from the posting engine',
    countries: <String>{},
    transport: AccountingTransport.file,
    payload: AccountingPayload.journal,
    operations: _ledgerOperations,
    taxCodeModel: TaxCodeModel.perRate,
    format: _saftOecdFullFormat,
  ),
];

/// #2379 — the registered bookkeeping systems a space of [country] may
/// deliver to, by product name, when its law asks for a registered system
/// rather than a file (Denmark); empty everywhere else. The export sheet
/// says so first.
List<String> registeredSystemsFor(
  String country, {
  required TaxReferenceSet reference,
}) =>
    safTFinancialTargets.any(
      (t) =>
          t.id == 'denmark_registered_system' &&
          t.offeredIn(country, reference: reference),
    )
    ? [
        for (final t in safTFinancialTargets)
          if (_registeredSystems.contains(t.id) &&
              t.offeredIn(country, reference: reference))
            t.product,
      ]
    : const [];

/// The registered systems among the targets.
const _registeredSystems = {'economic_api', 'dinero_api', 'billy_api'};

/// #4582 -- which country's file a SAF-T Financial format writes, read once
/// from its id so a screen names it by a switch the compiler checks; a format
/// from the future reads as [unknown].
enum SaftFinancialFile {
  norway,
  luxembourg,
  austria,
  oecdFull,
  denmark,
  romania,
  unknown;

  static SaftFinancialFile of(String formatId) => switch (formatId) {
    'saft_no' => norway,
    'faia_lu' => luxembourg,
    'saft_at' => austria,
    'saft_oecd_full' => oecdFull,
    'saft_dk' => denmark,
    'saft_ro' => romania,
    _ => unknown,
  };
}

/// #4418 -- the id of Poland's JPK_KR_PD target: its file names no parties.
const accountingTargetJpkPoland = 'jpk_kr_pl';
