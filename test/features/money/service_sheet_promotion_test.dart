// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4681 -- the service sheet shows an item's promotion only while the promotions are on; a promotional price not below
// the regular one is refused under its field and nothing is stored; one below it is saved with its days.
import 'dart:async';

import 'package:deskilo/app/app.dart';
import 'package:deskilo/features/money/providers/credit_providers.dart' show spaceCurrencyProvider;
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../../helpers/demo_money.dart';
import '../../helpers/mock_providers.dart';

Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 6; i++) {
    await tester.pump(const Duration(milliseconds: 200));
  }
}

Future<DemoMoney> _pump(WidgetTester tester, {required bool promotions, String? currency}) async {
  tester.view.physicalSize = const Size(800, 2400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final money = DemoMoney();
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        ...standardTestOverrides(money: money),
        if (currency != null) spaceCurrencyProvider.overrideWithValue(currency),
        enabledFeaturesSyncProvider.overrideWithValue({
          for (final f in WorkspaceFeature.values)
            if (promotions || f != WorkspaceFeature.promotions) f,
        }),
      ],
      child: const DeskiloApp(),
    ),
  );
  await _settle(tester);
  unawaited(GoRouter.of(tester.element(find.byType(Scaffold).first)).push('/services'));
  await _settle(tester);
  await tester.tap(find.byKey(const ValueKey('services-new')));
  await _settle(tester);
  return money;
}

Finder _key(String k) => find.byKey(ValueKey(k));

Future<void> _save(WidgetTester tester) async {
  await Scrollable.ensureVisible(tester.element(_key('services-save')), alignment: 0.5);
  await _settle(tester);
  await tester.tap(_key('services-save'));
  await _settle(tester);
}

void main() {
  testWidgets('both prices name the currency, and one without decimals refuses them', (tester) async {
    await _pump(tester, promotions: true, currency: 'JPY');
    for (final field in ['services-price', 'services-promo-price']) {
      final text = find.descendant(of: _key(field), matching: find.byType(TextField));
      String? problem() => tester.widget<TextField>(text).decoration!.errorText;
      expect(tester.widget<TextField>(text).decoration!.suffixText, 'JPY', reason: field);
      await tester.enterText(text, '1200');
      FocusManager.instance.primaryFocus!.unfocus();
      await _settle(tester);
      expect(problem(), isNull, reason: field);
      await tester.enterText(text, '12.5');
      FocusManager.instance.primaryFocus!.unfocus();
      await _settle(tester);
      expect(problem(), contains('JPY'), reason: field);
    }
  });

  testWidgets('without the promotions, the sheet says nothing of them', (tester) async {
    await _pump(tester, promotions: false);
    expect(_key('services-promo-price'), findsNothing);
  });

  testWidgets('a promotional price not below the regular price is refused under it, and nothing is stored', (
    tester,
  ) async {
    final money = await _pump(tester, promotions: true);
    final before = money.services.length;
    await tester.enterText(_key('services-name'), 'Tea');
    await tester.enterText(_key('services-price'), '3');
    await tester.enterText(_key('services-promo-price'), '3');
    await _save(tester);
    expect(money.services, hasLength(before));
    expect(find.text('A promotional price is above zero and below the regular price.'), findsOneWidget);
  });

  testWidgets('a promotional price below the regular price is saved with the item', (tester) async {
    final money = await _pump(tester, promotions: true);
    await tester.enterText(_key('services-name'), 'Tea');
    await tester.enterText(_key('services-price'), '3');
    await tester.enterText(_key('services-promo-price'), '2.50');
    await _save(tester);
    final tea = money.services.singleWhere((s) => s.name == 'Tea');
    expect(tea.promotion.priceCents, 250);
    expect(tea.promotion.from, isNull);
    expect(tea.promotion.until, isNull);
  });
}
