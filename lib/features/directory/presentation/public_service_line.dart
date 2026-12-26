// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3553, #3554 — one published service in one line, wherever it is shown:
// its name, its duration, its price as the caller formats it (the owner's
// preview in the business's format, Discover in the person's, the currency
// named) and what that price means for tax. A price is never shown without
// its tax word.
import '../../../core/i18n/item_price.dart';
import '../../../l10n/app_localizations.dart';
import '../domain/public_workspace.dart';

/// The words of a price's tax treatment.
String _taxWords(AppLocalizations l10n, PublicTaxTreatment t) => switch (t) {
  PublicTaxTreatment.included => l10n.portalOfferTaxIncluded,
  PublicTaxTreatment.excluded => l10n.portalOfferTaxExcluded,
  PublicTaxTreatment.none => l10n.portalOfferTaxNone,
};

/// "Name · 60 min · [price] · tax word".
String publicServiceLine(
  AppLocalizations l10n,
  PublicService service,
  String price,
) => '${service.name} · ${publicServiceTerms(l10n, service, price)}';

/// Whether nothing is paid for [service]: a price of 0, and no fee that comes with it.
bool _isFree(PublicService service) => service.priceMinor == 0 && (service.feesMinor ?? 0) == 0;

/// The price of [service] as [amount] writes it, or that it is free of charge.
String publicServicePrice(AppLocalizations l10n, PublicService service, String Function(int cents) amount) =>
    _isFree(service) ? ItemPrice.cell(l10n, 0, amount) : amount(service.priceMinor);

/// "60 min · [price] · tax word": the service's terms, under its name.
String publicServiceTerms(
  AppLocalizations l10n,
  PublicService service,
  String price,
) => [
  if (service.durationMinutes case final minutes?)
    l10n.portalOfferMinutes(minutes),
  price,
  // nothing to pay has no tax to name
  if (!_isFree(service)) _taxWords(l10n, service.taxTreatment),
].join(' · ');
