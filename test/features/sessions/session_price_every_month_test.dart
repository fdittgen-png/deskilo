// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The price of a membership says that it is asked every month; a pass and a membership without a price do not.
import 'package:deskilo/features/sessions/domain/session_products.dart';
import 'package:deskilo/features/sessions/presentation/session_product_words.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

/// A product of [kind] at [priceMinor].
SessionProduct _product(SessionProductKind kind, int priceMinor) =>
    SessionProduct(id: 'p', kind: kind, name: 'P', priceMinor: priceMinor, currency: 'EUR');

void main() {
  test('only a membership with a price is priced a month, in every language', () {
    for (final code in const ['en', 'de', 'fr', 'es', 'it']) {
      final l10n = lookupAppLocalizations(Locale(code));
      final month = sessionProductPriceText(l10n, _product(SessionProductKind.membership, 6900), '69.00 EUR');
      expect(month, l10n.sessionSubscriptionPrice('69.00 EUR'), reason: code);
      expect(month, isNot('69.00 EUR'), reason: code);
      expect(sessionProductPriceText(l10n, _product(SessionProductKind.membership, 0), '0.00 EUR'), '0.00 EUR');
      expect(sessionProductPriceText(l10n, _product(SessionProductKind.sessionPass, 6900), '69.00 EUR'), '69.00 EUR');
    }
  });
}
