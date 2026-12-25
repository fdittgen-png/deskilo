// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3832 - the Demo user sees Leipzig, Zurich and Milan in My spaces, enters
// each by a tap, and finds that space's own money in its own currency. The
// expected amounts come from the seed's facts, worked by hand below:
//
// A member's monthly invoice is 18000 (half-time) or 36000 (full-time) plus
// nine catalogue items at the prices 250, 200, 150, 200, 400, 15, 50, 20, 500
// in the quantities (i+m)%5, (i+m)%3, (2i+m)%6, (i+m)%4, (i+m)%3, (3i+m)%25,
// (i+m)%8, (i+m)%6, (i+m)%2 for the member's place i in the list and the
// month m. The Demo opens on 13 May 2026, so the last billed month is April
// and the one still open is Bruno's March (i = 1, half-time):
//   4*250 + 1*200 + 5*150 + 0*200 + 1*400 + 6*15 + 4*50 + 4*20 + 0*500
//   = 2720, plus 18000 = 20720 at the base prices. Each town charges its own
//   price level (#4130): Zurich 125 %, Milan 85 %, every price rounded to the
//   minor unit, so Zurich's March is 25908 and Milan's 17620.
// Ada's (i = 0, full-time) April invoice is paid:
//   4*250 + 1*200 + 4*150 + 0 + 1*400 + 4*15 + 4*50 + 4*20 + 0 = 2540,
//   plus 36000 = 38540 at the base prices: Zurich 48182, Milan 32766.
import 'package:deskilo/core/demo/demo_space_routing.dart' show kDemoInstallationId;
import 'package:deskilo/core/i18n/money_format.dart';
import 'package:deskilo/features/money/presentation/widgets/finances_lists.dart' show FinancesList;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../helpers/screens/demo_journeys.dart' show pumpDemo;

/// What each town's invoices come to at its own price level (#4130): the one
/// open invoice of March (Bruno's) and Ada's April invoice, by currency.
const _openMarch = {'CHF': 25908, 'EUR': 17620};
const _adaApril = {'CHF': 48182, 'EUR': 32766};

Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 20; i++) {
    await tester.pump(const Duration(milliseconds: 200));
  }
}

bool _text(String text) =>
    find.textContaining(text, skipOffstage: false).evaluate().isNotEmpty;

String _money(String currency, int minor) =>
    MoneyFormat(currency, locale: null, spaceAlphabetic: true, distinct: true)
        .formatMinor(minor);

/// A place on My spaces, or the button that enters it, by the reference the person's account gives it.
Finder _place(String id, {String key = 'my-space'}) => find.byKey(ValueKey('$key-$kDemoInstallationId:$id'));

void main() {
  testWidgets('the Demo user enters Leipzig, Zurich and Milan from My spaces',
      (tester) async {
    await pumpDemo(tester);
    final router = GoRouter.of(tester.element(find.byType(Scaffold).first))
      ..go('/me/spaces');
    await _settle(tester);

    const spaces = [
      ('ws-2', 'Kontorhaus Plagwitz', null, 'Europe/Berlin', '/calendar'),
      ('ws-5', 'Limmat Cowork Zurich', 'CHF', 'Europe/Zurich', '/workspace-overview'),
      ('ws-6', 'Navigli Coworking Milano', 'EUR', 'Europe/Rome', '/workspace-overview'),
    ];
    for (final (id, name, _, _, _) in spaces) {
      expect(find.text(name), findsOneWidget, reason: name);
      expect(find.descendant(of: _place(id), matching: find.text(name)), findsOneWidget, reason: name);
    }

    for (final (id, name, currency, zone, start) in spaces) {
      router.go('/me/spaces');
      await _settle(tester);
      final open = _place(id, key: 'my-space-open');
      await tester.ensureVisible(open);
      await tester.pump();
      await tester.tap(open);
      await _settle(tester);
      // No refusal: the shell is in the space the entry names.
      expect(router.routeInformationProvider.value.uri.path, start,
          reason: '$name: its first main activity');
      router.go('/reserve');
      await _settle(tester);
      expect(_text('($zone)'), isTrue, reason: '$name: the shell is on its clock');

      router.go('/invoices');
      await _settle(tester);
      expect(find.byKey(const ValueKey('invoicing-home')), findsOneWidget,
          reason: name);
      if (currency != null) {
        expect(_text(_money(currency, _openMarch[currency]!)), isTrue,
            reason: '$name: March, the one open invoice');
      }
    }
  });

  testWidgets('Me lists the Demo user\'s own paid documents in francs and euros, '
      'never added', (tester) async {
    await pumpDemo(tester);
    GoRouter.of(tester.element(find.byType(Scaffold).first))
        .go('/account-activity');
    await _settle(tester);
    await tester.tap(find.byKey(const ValueKey('finances-tab-paid')));
    await _settle(tester);
    // Amounts wait behind a reveal (the currency stays): open Ada's April
    // invoice of Zurich and of Milan, her own, by the key the seed gives it.
    for (final (id, currency) in [
      ('ch-invoice-2026-04-0', 'CHF'),
      ('it-invoice-2026-04-0', 'EUR'),
    ]) {
      final amount = find.byKey(ValueKey('finances-amount-$id'));
      await tester.scrollUntilVisible(amount, 300,
          scrollable: find.descendant(of: find.byType(FinancesList), matching: find.byType(Scrollable)));
      await tester.tap(amount);
      await tester.pump();
      expect(_text(_money(currency, _adaApril[currency]!)), isTrue, reason: id);
    }
    // The two are never one figure: no text carries both currencies.
    final both = find
        .byType(Text, skipOffstage: false)
        .evaluate()
        .map((e) => e.widget as Text)
        .map((t) => t.data ?? t.textSpan!.toPlainText())
        .where((t) => t.contains('CHF') && (t.contains('€') || t.contains('EUR')));
    expect(both, isEmpty);
  });
}
