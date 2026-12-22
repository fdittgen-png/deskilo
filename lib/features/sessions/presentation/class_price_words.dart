// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What a class costs, in words: the price with its VAT, that something the person holds covers it, and that the prices
// could not be read. A class without a price in the answer says nothing: a free class has none, and one not read yet is
// not shown as free or as covered.
import 'package:flutter/material.dart';

import '../../../core/i18n/app_format.dart';
import '../../../core/l10n/context_l10n.dart';
import '../../../core/ui/inline_banner.dart';
import '../../../l10n/app_localizations.dart';
import '../domain/class_price.dart';

/// The amount of [price]: with the VAT inside and its rate where the business charges VAT, alone where it does not. A
/// business that charges VAT at a rate the answer does not name says only that it is inside.
String classAmountText(AppLocalizations l10n, AppFormat format, ClassPrice price) {
  final amount = format.money(price.priceMinor, currency: price.currency);
  if (!price.vatCharged) return amount;
  return switch (price.vatPercent) {
    null => l10n.rosterPriceVat(amount),
    // a service taxed at zero holds no VAT to speak of
    0 => amount,
    final rate => l10n.classPriceVat(amount, format.ratePercent(rate)),
  };
}

/// What the list says of [price]: that it is covered, or the amount; null for a class that has none.
String? classPriceText(AppLocalizations l10n, AppFormat format, ClassPrice? price) => switch (price) {
  null => null,
  ClassPrice(covered: true) => l10n.classPriceCovered,
  _ => classAmountText(l10n, format, price),
};

/// Said above the classes when their prices could not be read, with a way to read them again.
class ClassPricesUnread extends StatelessWidget {
  const ClassPricesUnread({super.key, required this.onRetry});

  /// Reads the prices again.
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) => Semantics(
    liveRegion: true,
    child: InlineBanner(
      icon: Icons.error_outline,
      text: context.l10n.classPricesUnread,
      actionLabel: context.l10n.commonRetry,
      actionKey: const ValueKey('class-prices-retry'),
      onAction: onRetry,
    ),
  );
}
