// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';

import '../../../core/i18n/app_format.dart';
import '../../../l10n/app_localizations.dart';

/// The hint under a price field: that the VAT is in the price typed there, in a business that charges it. A business that
/// charges none reads only the field's own label: null.
String? priceVatHint(AppLocalizations l10n, {required bool chargesVat}) => chargesVat ? l10n.priceGrossHint : null;

/// The VAT annotation a GROSS price should carry on catalogue surfaces
/// (#537): "· TVA 20 % incl." — resolved from the item's own rate, or
/// the workspace default when the item has none. Null (no annotation)
/// when the workspace doesn't charge VAT or the effective rate is 0 —
/// a price that carries no tax should not claim one.
String? vatRateSuffix({
  required bool chargesVat,
  required List<VatRate> rates,
  required String vatRateId,
  required AppFormat format,
}) {
  if (!chargesVat) return null;
  final rate = vatRateId.isEmpty
      ? rates.where((r) => r.isDefault && r.active).firstOrNull
      : rates.where((r) => r.id == vatRateId).firstOrNull;
  if (rate == null || rate.percent <= 0) return null;
  return format.ratePercent(rate.percent);
}

/// A gross [amount] with the VAT inside it: the rate of the item ([vatRateId]), else the default rate, as the invoice
/// line gets it. The amount alone where the business charges no VAT or the rate is zero; "incl. VAT" without a rate where
/// none can be named.
String grossPriceText(
  AppLocalizations l10n,
  String amount, {
  required bool chargesVat,
  required List<VatRate> rates,
  required String vatRateId,
  required AppFormat format,
}) {
  if (!chargesVat) return amount;
  final own = vatRateId.isEmpty ? null : rates.where((r) => r.id == vatRateId && r.active).firstOrNull;
  final rate = own ?? (vatRateId.isEmpty ? rates.where((r) => r.isDefault && r.active).firstOrNull : null);
  return switch (rate?.percent) {
    null => l10n.rosterPriceVat(amount),
    0 => amount,
    final percent => l10n.classPriceVat(amount, format.ratePercent(percent)),
  };
}
