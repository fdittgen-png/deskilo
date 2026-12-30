// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4896 -- a card payment's reference is short enough to key in: the till's card panel shows the reference the server
// gave, as it is, both while the authorization is asked and when its answer is unknown; the Demo makes references the
// way the server does (six symbols, none of 0, O, 1, I or L), a different one per tender.
import 'package:deskilo/core/demo/data/till/demo_till_rules.dart';
import 'package:deskilo/core/i18n/money_format.dart';
import 'package:deskilo/features/money/domain/counter_till.dart';
import 'package:deskilo/features/money/presentation/till_card_panel.dart';
import 'package:deskilo/features/money/presentation/till_state.dart';
import 'package:deskilo/l10n/app_localizations_en.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/pump_app.dart';

final _en = AppLocalizationsEn();
const _card = TillCardAsked(tenderId: 't1', providerKey: 'K7M2QX', amountMinor: 1200);

Future<void> _panel(WidgetTester tester, {required bool unknown}) => pumpApp(
  tester,
  Scaffold(
    body: TillCardPanel(
      state: TillState(card: _card, cardUnknown: unknown),
      money: moneyFormat('EUR', locale: 'en'),
      onAnswer: (_) {},
      onNext: () {},
      onFinish: () {},
    ),
  ),
);

void main() {
  testWidgets('the panel asks for the reference the server gave, to key in on the terminal', (tester) async {
    await _panel(tester, unknown: false);
    expect(find.text(_en.counterSaleCardAskedHint('K7M2QX')), findsOneWidget);
  });

  testWidgets('an unknown answer names the same reference to look for in the terminal journal', (tester) async {
    await _panel(tester, unknown: true);
    expect(find.text(_en.counterSaleCardWaiting('K7M2QX')), findsOneWidget);
  });

  test('the Demo makes references as the server does: six symbols, none read alike, one per tender', () {
    final keys = [for (var n = 1; n <= 500; n++) demoCardKey(n)];
    expect(keys.every((k) => RegExp(r'^[A-HJKMNP-Z2-9]{6}$').hasMatch(k)), isTrue);
    expect(keys.toSet(), hasLength(keys.length));
  });
}
