// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:flutter/material.dart';

import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/theme/app_spacing.dart';
import '../vat_price_label.dart';

/// The one VAT fact every price on the billing page shares: they are
/// GROSS, taxed at the tariff's rate. Nothing when no VAT is charged.
class BillingVatHint extends StatelessWidget {
  const BillingVatHint({
    super.key,
    required this.chargesVat,
    required this.rates,
    required this.tariffRateId,
  });

  final bool chargesVat;
  final List<VatRate> rates;

  /// '' = the workspace default rate.
  final String tariffRateId;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final rate = vatRateSuffix(
      chargesVat: chargesVat,
      rates: rates,
      vatRateId: tariffRateId,
      format: appFormatOf(context),
    );
    if (rate == null) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: AppSpacing.xxs, bottom: AppSpacing.xs),
      child: Text(
        tariffRateId.isEmpty
            ? (l10n.billingPricesVatHint(rate))
            : (l10n.billingTariffVatHint(rate)),
        key: const ValueKey('billing-vat-hint'),
        style: Theme.of(context).textTheme.bodySmall
            ?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant),
      ),
    );
  }
}

/// #4650 -- the fields of a package as written or corrected, by the key a problem is filed under.
abstract final class PackageField {
  static const name = 'name';
  static const days = 'days';
  static const price = 'price';
}
