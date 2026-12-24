// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4644 -- the payment instructions page at the desk and on a phone: three sections (bank transfer, wallets and links,
// payment reference), each name beside its card from 880 of room and above it below; the IBAN beside its BIC where
// the card holds both; Save in the page's action bar, offered only once something changed; what was typed survives a
// resize from wide to narrow and back.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/screens/workspace_settings_screen.dart'
    show pumpWorkspaceSettings;

Finder _key(String k) => find.byKey(ValueKey(k));
Finder _field(String k) => find.byKey(Key(k));

Future<void> _open(WidgetTester tester, Size size) async {
  await pumpWorkspaceSettings(tester, section: 'payments', size: size);
  final entry = _field('workspaceSettingsPaymentMethods');
  await tester.ensureVisible(entry);
  await tester.tap(entry);
  await tester.pumpAndSettle();
}

void main() {
  for (final width in const [390.0, 1024.0, 1440.0, 1920.0]) {
    testWidgets(
      'at ${width.toInt()}: the three sections, the IBAN beside its BIC where the room holds both, '
      'Save offered once something changed',
      (tester) async {
        await _open(tester, Size(width, 1100));
        for (final section in const ['bank', 'wallets', 'reference']) {
          expect(_key('payment-methods-section-$section'), findsOneWidget);
        }
        final iban = tester.getRect(_field('workspaceSettingsIban'));
        final bic = tester.getRect(_field('workspaceSettingsBic'));
        final card = tester.getRect(_key('payment-methods-card-bank'));
        if (card.width >= 400) {
          expect(
            bic.left,
            greaterThan(iban.right),
            reason: 'the BIC stands beside its IBAN',
          );
          expect(bic.top, iban.top);
        } else {
          expect(
            bic.top,
            greaterThan(iban.bottom),
            reason: 'a narrow card puts the BIC under its IBAN',
          );
        }
        if (width >= 1024) {
          final title = tester.getRect(find.text('Bank transfer'));
          expect(
            title.right,
            lessThanOrEqualTo(card.left),
            reason: 'the section name stands beside its card',
          );
        }
        final save = _key('payment-methods-save');
        expect(
          tester.widget<FilledButton>(save).onPressed,
          isNull,
          reason: 'nothing changed: nothing to save',
        );
        await tester.enterText(
          _field('workspaceSettingsWise'),
          'https://wise.com/pay/me/studio',
        );
        await tester.pump();
        expect(tester.widget<FilledButton>(save).onPressed, isNotNull);
        expect(
          tester.getRect(save).bottom,
          lessThanOrEqualTo(1100),
          reason: 'Save is in view, not at the end of a scroll',
        );
        expect(tester.takeException(), isNull);
      },
    );
  }

  testWidgets('a resize from wide to narrow and back keeps what was typed', (
    tester,
  ) async {
    await _open(tester, const Size(1440, 1100));
    await tester.enterText(_field('workspaceSettingsBic'), 'COBADEFFXXX');
    await tester.pump();
    tester.view.physicalSize = const Size(390, 1100);
    await tester.pumpAndSettle();
    tester.view.physicalSize = const Size(1440, 1100);
    await tester.pumpAndSettle();
    expect(
      tester
          .widget<TextField>(
            find.descendant(
              of: _field('workspaceSettingsBic'),
              matching: find.byType(TextField),
            ),
          )
          .controller
          ?.text,
      'COBADEFFXXX',
    );
  });
}
