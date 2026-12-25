// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What the setup guide says under its steps Prices and VAT: the monthly fees and the rates of the business, from the
// readings the pages of those steps use.
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/i18n/format_controller.dart';
import '../../../core/l10n/context_l10n.dart';
import '../domain/vat_rates_in_force.dart';
import '../providers/money_providers.dart';

/// The monthly fees of [business]: the one amount when everybody pays the same, else how many there are and the lowest
/// and highest; null while they are read, when they cannot be read, and when there is none.
String? setupPricingValue(BuildContext context, WidgetRef ref, ({String currencyCode, String vatRegime}) business) {
  final fees = switch (ref.watch(feeBandsProvider)) {
    AsyncData(:final value) => [for (final band in value) band.feeCents]..sort(),
    _ => const <int>[],
  };
  if (fees.isEmpty) return null;
  final money = appFormatOf(context).moneyIn(business.currencyCode);
  final (low, high) = (money.formatMinor(fees.first), money.formatMinor(fees.last));
  return fees.first == fees.last ? context.l10n.firstPlanFee(low) : context.l10n.setupValueFees(fees.length, low, high);
}

/// The VAT rates in force of [business], the highest first, or that it charges none; null while they are read, when
/// they cannot be read, and when a business that charges VAT has no rate yet.
String? setupVatValue(BuildContext context, WidgetRef ref, ({String currencyCode, String vatRegime}) business) {
  if (vatRegimeFromWire(business.vatRegime) != VatRegime.vatRegistered) return context.l10n.setupValueNoVat;
  final percents = switch (ref.watch(vatRatesProvider)) {
    AsyncData(:final value) => {
      for (final rate in value.inForce) rate.percent,
    }.toList()..sort((a, b) => b.compareTo(a)),
    _ => const <double>[],
  };
  return percents.isEmpty ? null : percents.map(appFormatOf(context).ratePercent).join(', ');
}
