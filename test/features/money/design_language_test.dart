// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A design the app ships speaks the language of the document it prints: with
// the standard letter switched on, a French business writes French letters,
// whatever language the person at the screen reads. A statement has no standard
// letter and stays on its bands, which speak French just as well.
import 'package:deskilo/l10n/app_localizations_en.dart';
import 'package:deskilo/l10n/app_localizations_fr.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/business_letters.dart';

void main() {
  final en = AppLocalizationsEn();
  final fr = AppLocalizationsFr();
  final titles = {
    'quote': (en.reportDocQuote, fr.reportDocQuote),
    'order': (en.reportDocOrder, fr.reportDocOrder),
    'delivery_note': (en.reportDocDeliveryNote, fr.reportDocDeliveryNote),
    'purchase_order': (en.reportDocPurchaseOrder, fr.reportDocPurchaseOrder),
    'customer_statement': (en.reportDocCustomerStatement, fr.reportDocCustomerStatement),
  };

  for (final MapEntry(key: kind, value: (english, french)) in titles.entries) {
    testWidgets('the standard letter of a French business says "$french", not "$english"', (tester) async {
      final shared = await openBusinessLetter(tester, kind, standard: true);
      final said = (await shareBusinessLetter(tester, kind, shared)).toLowerCase();
      expect(said, contains(french.toLowerCase()));
      expect(said, isNot(contains(english.toLowerCase())));
      // the greeting under the lines comes from the design, not from the data
      expect(said, isNot(contains(en.reportRegards.toLowerCase())));
    });
  }
}
