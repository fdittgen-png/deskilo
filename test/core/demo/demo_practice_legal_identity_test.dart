// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4833 -- the Demo practice's legal identity page, as its owner opens it: no notice that no invoice can be issued
// (it has a default rate in force), its VAT number and its trade register filled in, the rates opened from the page
// (VAT management on), and the examples under the fields those of Germany, never France's.
import 'package:deskilo/core/demo/seed/demo_practice_seed.dart';
import 'package:deskilo/core/navigation/routes.dart';
import 'package:deskilo/l10n/app_localizations_en.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/demo_practice_owner_walk.dart';

final _en = AppLocalizationsEn();

Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 8; i++) {
    await tester.pump(const Duration(milliseconds: 500));
  }
}

String? _fieldText(WidgetTester tester, String key) {
  final field = find.descendant(
    of: find.byKey(ValueKey(key), skipOffstage: false),
    matching: find.byType(EditableText, skipOffstage: false),
  );
  return field.evaluate().isEmpty ? null : tester.widget<EditableText>(field.first).controller.text;
}

void main() {
  testWidgets('the practice\'s legal identity forbids no invoice and reads as a German business\'s', (tester) async {
    final (_, _, router) = await openDemoSpaceAsOwner(tester, space: 'practice', size: const Size(1440, 2400));
    router.go(Routes.legalIdentity);
    await _settle(tester);

    expect(find.byKey(const ValueKey('legal-identity-vat-account'), skipOffstage: false), findsOneWidget,
        reason: 'the VAT section is on the page');
    expect(find.byKey(const ValueKey('legal-identity-vat-warning'), skipOffstage: false), findsNothing);
    expect(find.byKey(const ValueKey('legal-identity-vat-rates'), skipOffstage: false), findsOneWidget,
        reason: 'VAT management is on: the rates open from here');
    expect(_fieldText(tester, 'legal-identity-vat-id'), startsWith('DE'));
    expect(_fieldText(tester, 'legal-identity-registration'), demoPracticeTradeRegister);

    final germanExample = _en.invoiceLegalRegistrationHint('Amtsgericht Charlottenburg, HRB 123456');
    expect(find.textContaining(germanExample, skipOffstage: false), findsOneWidget);
    expect(find.textContaining(_en.vatAccountHintOther, skipOffstage: false), findsOneWidget);
    expect(find.textContaining('Saint-Brieuc', skipOffstage: false), findsNothing);
    expect(find.textContaining('445710', skipOffstage: false), findsNothing);
  });
}
