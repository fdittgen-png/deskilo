// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4843 -- a negated zero amount (the Plan tab passes -creditsCents) is
// spelled as a zero, never "-€0.00". On the web an int is a double and -0 is
// -0.0, which the VM cannot produce as an int; this guards the normalisation
// formatMinor applies for that case, so the zero it spells is the plain one.
import 'package:deskilo/core/i18n/app_format.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test(
    'a negated zero is spelled as zero, without a minus (web -0.0 guard)',
    () {
      for (final locale in ['en', 'fr', 'de', 'es', 'it']) {
        final money = AppFormat(
          locale: locale,
          currencyCode: 'EUR',
        ).moneyIn('EUR');
        const credits = 0;
        final text = money.formatMinor(-credits);
        expect(text, money.formatMinor(0 * -1), reason: locale);
        expect(text, money.formatMinor(0), reason: locale);
        expect(text.contains('-'), isFalse, reason: '$locale: "$text"');
      }
    },
  );
}
