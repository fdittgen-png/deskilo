// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #2477 -- how the tax reference screen names a value and a domain.
import 'package:deskilo_tax_reference/deskilo_tax_reference.dart';
import 'package:flutter/material.dart';

import '../../../../core/country/postal_geography.dart';
import '../../../../core/i18n/app_format.dart';
import '../../../../core/i18n/rate_format.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../l10n/app_localizations.dart';
import 'tax_reference_component_fields.dart';

/// A one-line reading of a value, for lists, in the reader's [format] (#5227: a threshold as money of its currency).
String taxValueSummary(AppLocalizations l10n, TaxValue v, AppFormat format) => _summary(l10n, v, format, format.locale);

String _summary(AppLocalizations l10n, TaxValue v, AppFormat format, String locale) => switch (v) {
  RateValue() => '${v.label} (${ratePercentText(v.percent, locale: locale)})',
  EuMemberValue() => v.aliasOf,
  ExemptionTextValue() => v.text,
  VatIdPatternValue() => v.pattern,
  CatalogueNoteValue() => v.text,
  GroupExampleValue() => l10n.labelWithValue(v.group, v.text),
  ThresholdValue() => '${format.money(v.cents, currency: v.currency)} (${v.effect})',
  TaxPointValue() => v.standard,
  MandateValue() => l10n.labelWithValue(v.duty, v.from),
  IssuingGateValue() => v.issues ? v.currency : '-',
  FormBoxValue() => v.label,
  AccountMapValue() =>
    l10n.labelWithValue(v.role, v.account.isNotEmpty ? v.account : v.taxCode),
  SalesTaxValue() => '${v.state} ${ratePercentText(v.percent, locale: locale)}',
  TaxabilityValue() => v.status,
  RateComponentValue() => rateComponentsText(v).replaceAll('\n', ' + '),
  WithdrawalPeriodValue() => '${v.days} · ${v.confirmedBy}, ${v.confirmedOn}',
  RetentionValue() => '${v.years} (${v.from})',
  CountryValue() => '${v.currency} · ${v.timeZone}',
  _ => _documentOrAddressSummary(v),
};

/// #4536 -- the reading of a row a document or an address is written from.
String _documentOrAddressSummary(TaxValue v) => switch (v) {
  DocumentLanguageValue() => v.languages.join(', '),
  DocumentPaperValue() => [v.paper ?? 'A4', ...?v.papers].join(' · '),
  PostalCountryValue() => PostalCountry('', v.names).nameIn('en'),
  SubdivisionValue() => v.name,
  _ => '',
};

String taxDomainLabel(BuildContext context, TaxDomain d) => switch (d) {
  TaxDomain.rate => context.l10n.taxRefDomainRate,
  TaxDomain.euMember => context.l10n.taxRefDomainEuMember,
  TaxDomain.mention => context.l10n.taxRefDomainExemptionText,
  TaxDomain.vatIdPattern => context.l10n.taxRefDomainVatIdPattern,
  TaxDomain.catalogueNote => context.l10n.taxRefDomainCatalogueNote,
  TaxDomain.groupExample => context.l10n.taxRefDomainGroupExample,
  TaxDomain.threshold => context.l10n.taxRefDomainThreshold,
  TaxDomain.taxPoint => context.l10n.taxRefDomainTaxPoint,
  TaxDomain.mandate => context.l10n.taxRefDomainMandate,
  TaxDomain.issuingGate => context.l10n.taxRefDomainIssuingGate,
  TaxDomain.formBox => context.l10n.taxRefDomainFormBox,
  TaxDomain.accountMap => context.l10n.taxRefDomainAccountMap,
  TaxDomain.salesTax => context.l10n.taxRefDomainSalesTax,
  TaxDomain.taxability => context.l10n.taxRefDomainTaxability,
  TaxDomain.rateComponent => context.l10n.taxRefDomainRateComponent,
  TaxDomain.retention => context.l10n.taxRefDomainRetention,
  TaxDomain.country => context.l10n.taxRefDomainCountry,
  TaxDomain.documentLanguage => context.l10n.taxRefDomainDocumentLanguage,
  TaxDomain.withdrawalPeriod => context.l10n.taxRefDomainWithdrawalPeriod,
  TaxDomain.documentPaper => context.l10n.taxRefDomainDocumentPaper,
  TaxDomain.postalCountry => context.l10n.taxRefDomainPostalCountry,
  TaxDomain.subdivision => context.l10n.taxRefDomainSubdivision,
};

/// The lists of a return box as the version form edits them, comma
/// separated: the groups it takes, those it leaves out, and the line
/// categories it adds beyond the sales; empty for any other value.
Map<String, String> formBoxTexts(TaxValue? value) => switch (value) {
  FormBoxValue(:final groups, :final excludeGroups, :final categories) => {
    'groups': groups.join(', '),
    'exclude_groups': excludeGroups.join(', '),
    'categories': categories.join(', '),
  },
  _ => const {'groups': '', 'exclude_groups': '', 'categories': ''},
};
