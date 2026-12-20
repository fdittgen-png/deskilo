// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #5116 -- the coverage of a country in THIS build: the installed lists say which modules exist, the connectors which
// national platform is reachable. Read from the registries that already exist; nothing is listed twice.
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart' show eInvoiceFormatFor;
import 'package:deskilo_tax_reference/deskilo_tax_reference.dart';
import 'package:meta/meta.dart';

import '../../../../core/country/country_seed.g.dart';
import '../../../../core/jurisdiction/installed_invoice_mentions.dart';
import '../../../../core/jurisdiction/installed_postal_layouts.dart';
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

/// The installed modules of [country].
@visibleForTesting
CountryModules installedModulesOf(String country) {
  final c = country.trim().toUpperCase();
  final writer = vatFilingOf(c)?.descriptor;
  final channel = EInvoiceProvider.nationalOf(c);
  return CountryModules(
    installed: installedModuleCountries.contains(c),
    vatWriter: writer?.moduleId,
    vatFormatVersion: writer?.formatVersion ?? '',
    channel: channel?.wire,
    channelFormat: channel == null ? null : eInvoiceFormatFor(provider: channel.wire, destination: 'platform').name,
    crossBorderChannel: EInvoiceProvider.offered.contains(EInvoiceProvider.peppol) ? EInvoiceProvider.peppol.wire : null,
  );
}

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
