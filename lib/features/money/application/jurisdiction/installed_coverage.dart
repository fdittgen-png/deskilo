// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #5116 -- the coverage of a country in THIS build: the installed lists say which modules exist, the connectors which
// national platform is reachable. Read from the registries that already exist; nothing is listed twice.
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart' show eInvoiceFormatFor;
import 'package:deskilo_jurisdiction_api/deskilo_jurisdiction_api.dart' show CapabilityDescriptor;
import 'package:deskilo_tax_reference/deskilo_tax_reference.dart';
import 'package:meta/meta.dart';

import '../../../../core/country/country_seed.g.dart';
import '../../../../core/jurisdiction/installed_accounting_formats.dart';
import '../../../../core/jurisdiction/installed_archives.dart';
import '../../../../core/jurisdiction/installed_bank_statements.dart';
import '../../../../core/jurisdiction/installed_invoice_mentions.dart';
import '../../../../core/jurisdiction/installed_payment_slips.dart';
import '../../../../core/jurisdiction/installed_postal_layouts.dart';
import '../../domain/counter_till.dart';
import '../../domain/country_coverage.dart';
import '../../domain/einvoice_providers.dart';
import 'installed_invoice_profiles.dart';
import 'installed_vat_filings.dart';

export '../../domain/country_coverage.dart';

/// The countries some installed module names (its descriptor's capability id).
@visibleForTesting
Set<String> get installedModuleCountries => {
  ...postalLayoutCountries,
  for (final f in installedVatFilings) f.descriptor.country,
  for (final m in installedInvoiceMentions) m.descriptor.country,
  for (final p in installedInvoiceProfiles) p.descriptor.country,
};

/// The installed modules of [country], with the catalogue data the operations no national module carries read (its
/// banking scheme and wallets). The holiday source is the reader's to pass ([CoverageEvidence.holidaySource]). Each field comes from the installed list or catalogue field that already carries it.
@visibleForTesting
CountryModules installedModulesOf(String country) {
  final c = country.trim().toUpperCase();
  final writer = vatFilingOf(c)?.descriptor;
  final channel = EInvoiceProvider.nationalOf(c);
  final catalogue = bundledCountries.where((k) => k.code == c).firstOrNull;
  final mentions = installedInvoiceMentions.where((m) => m.descriptor.country == c).firstOrNull?.descriptor;
  final export = accountingFormatOfCountry(c)?.descriptor;
  final archive = archiveOf(c);
  final slip = paymentSlipOf(c)?.descriptor;
  return CountryModules(
    installed: installedModuleCountries.contains(c),
    vatWriter: writer?.moduleId,
    vatFormatVersion: writer?.formatVersion ?? '',
    channel: channel?.wire,
    channelFormat: channel == null ? null : eInvoiceFormatFor(provider: channel.wire, destination: 'platform').name,
    crossBorderChannel: EInvoiceProvider.offered.contains(EInvoiceProvider.peppol) ? EInvoiceProvider.peppol.wire : null,
    bankingScheme: catalogue?.scheme.name,
    bankStatementRules: bankLabelPrefixesOf(c).isNotEmpty,
    invoiceMentions: mentions == null ? null : _named(mentions),
    postalLayout: postalLayoutCountries.contains(c),
    accountingFormat: export == null ? null : _named(export),
    archive: archive == null ? null : _named(archive.descriptor),
    readableHandover: archive?.readableHandover ?? false,
    paymentMeans: [if (slip != null) _named(slip), ...?catalogue?.wallets],
  );
}

/// A module as a cell names it: its id and the format version it writes.
String _named(CapabilityDescriptor d) => '${d.moduleId} ${d.formatVersion}';

/// [country]'s coverage in this build, over [reference] resolved to the day asked.
CountryCoverage installedCountryCoverage(
  String country,
  TaxReferenceSet reference, {
  CoverageEvidence evidence = const CoverageEvidence(),
}) {
  final c = country.trim().toUpperCase();
  return countryCoverage(
    country: c,
    inCatalogue: bundledCountries.any((k) => k.code == c),
    modules: installedModulesOf(c),
    reference: reference,
    evidence: evidence,
  );
}

/// The connector that carries [country]'s e-invoice transmission (its national one, or Peppol where it has
/// none) against the one this space stored: false while another, or none, is configured. It is the reading the
/// coverage takes as `channelConfigured`, so the connector settings, the setup and the send sheet agree on "needs
/// setup".
bool transmissionConnectorConfigured(String country, {required bool configured, required EInvoiceProvider provider}) {
  final modules = installedModulesOf(country);
  // A stored connector of another kind does not carry this country's obligation: a generic upload configured in
  // Italy still leaves the national platform to set up, so "configured" alone would hide the step.
  final expected = modules.channel ?? modules.crossBorderChannel;
  return configured && expected != null && provider.wire == expected;
}

/// [country]'s coverage on [day] (`YYYY-MM-DD`) with the stored connector read as [transmissionConnectorConfigured]
/// reads it: the cell the e-invoice sheet shows beside Send, so the sheet and the connector settings say the same.
CountryCoverage connectorCoverage(
  String country,
  TaxReferenceSet reference,
  String day, {
  required bool configured,
  required EInvoiceProvider provider,
}) => installedCountryCoverage(
  country,
  reference.on(day),
  evidence: CoverageEvidence(
    channelConfigured: transmissionConnectorConfigured(country, configured: configured, provider: provider),
  ),
);

/// The till's own answer (`counter_readiness_v1`) as the counter evidence, nothing added: its rows under the
/// declared regime. A row the registry does not have (`no_row`) is left out, so it reads unknown, never unavailable.
CoverageEvidence counterEvidenceOf(TillReadiness readiness) => CoverageEvidence(
  counter: {
    readiness.fiscalObligation: [
      for (final o in readiness.operations)
        if (TillUnavailableReason.fromWire(o.reason) != TillUnavailableReason.noRow) (operation: o.operation, supported: o.supported, confirmed: o.confirmed),
    ],
  },
);

/// The counter cell a declaration reads; null for a declaration this app does not know, which is shown as stored
/// elsewhere and never guessed into a regime.
CoverageOperation? counterOperationOf(String fiscalObligation) => switch (FiscalObligation.fromWire(fiscalObligation)) {
  FiscalObligation.none => CoverageOperation.counterSale,
  FiscalObligation.registerRequired => CoverageOperation.fiscalCounterSale,
  null => null,
};
