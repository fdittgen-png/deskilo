// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4646 -- one convention for the settings pages with a Save: Save is offered only when something differs from what
// is stored, and leaving with typed work asks first, by the back button as by a menu entry (a `go` to another page).
import 'dart:async';

import 'package:deskilo/app/app.dart';
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../../helpers/demo_money.dart';
import '../../helpers/mock_providers.dart';

/// A page of the app, opened from the home screen as a menu entry opens it.
Future<void> _open(WidgetTester tester, String route) async {
  await tester.binding.setSurfaceSize(const Size(900, 1800));
  addTearDown(() => tester.binding.setSurfaceSize(null));
  await tester.pumpWidget(
    ProviderScope(
      overrides: standardTestOverrides(
        money: DemoMoney()
          ..vatRates = const [
            VatRate(
              id: 'v-20',
              label: 'Standard',
              percent: 20,
              isDefault: true,
            ),
          ],
      ),
      child: const DeskiloApp(),
    ),
  );
  await _settle(tester);
  final context = tester.element(find.byType(Scaffold).first);
  unawaited(GoRouter.of(context).push(route));
  await _settle(tester);
}

bool _saveOffered(WidgetTester tester, String key) {
  final button = tester.widget<ButtonStyleButton>(
    find
        .descendant(
          of: find.byKey(ValueKey(key)),
          matching: find.byWidgetPredicate((w) => w is ButtonStyleButton),
        )
        .first,
  );
  return button.onPressed != null;
}

/// Leaves the page the way a menu entry does: a `go` to another page.
Future<void> _goElsewhere(WidgetTester tester) async {
  final context = tester.element(find.byType(Scaffold).last);
  GoRouter.of(context).go('/money');
  await _settle(tester);
}

/// Frames enough for a page, a dialog or a read to land, bounded.
Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 6; i++) {
    await tester.pump(const Duration(milliseconds: 500));
  }
}

void main() {
  final pages = <({String route, String save, String field})>[
    (
      route: '/payment-methods',
      save: 'payment-methods-save',
      field: 'workspaceSettingsIban',
    ),
    (
      route: '/legal-identity',
      save: 'legal-identity-save',
      field: 'legal-identity-street',
    ),
    (route: '/vat', save: 'vat-save', field: 'vat-rate-label-0'),
  ];

  for (final page in pages) {
    testWidgets(
      '${page.route}: Save waits for a change, and a menu entry asks before typed work is lost',
      (tester) async {
        await _open(tester, page.route);
        expect(
          _saveOffered(tester, page.save),
          isFalse,
          reason: 'nothing changed: nothing to save',
        );

        final field = find.descendant(
          of: find.byKey(ValueKey(page.field)),
          matching: find.byType(EditableText),
        );
        await tester.ensureVisible(field.first);
        await tester.enterText(field.first, 'Typed here');
        await _settle(tester);
        expect(_saveOffered(tester, page.save), isTrue);

        await _goElsewhere(tester);
        expect(
          find.byKey(const ValueKey('unsaved-changes-dialog')),
          findsOneWidget,
          reason: 'the menu entry asks first',
        );
        await tester.tap(find.byKey(const ValueKey('unsaved-changes-keep')));
        await _settle(tester);
        expect(
          find.byKey(ValueKey(page.save)),
          findsOneWidget,
          reason: 'keep editing stays on the page',
        );
        expect(
          find.text('Typed here'),
          findsOneWidget,
          reason: 'with what was typed',
        );

        await _goElsewhere(tester);
        await tester.tap(find.byKey(const ValueKey('unsaved-changes-discard')));
        await _settle(tester);
        expect(
          find.byKey(ValueKey(page.save)),
          findsNothing,
          reason: 'discard leaves',
        );
      },
    );
  }

  testWidgets(
    '/billing: Save waits for a change; a word typed in an add row asks before a menu entry leaves',
    (tester) async {
      await _open(tester, '/billing');
      expect(
        _saveOffered(tester, 'billing-save'),
        isFalse,
        reason: 'nothing changed: nothing to save',
      );
      expect(
        find.byKey(const ValueKey('billing-switches-at-once')),
        findsOneWidget,
        reason: 'the packs\' switches say they write at once',
      );

      final level = find.descendant(
        of: find.byKey(const ValueKey('billing-level-value')),
        matching: find.byType(EditableText),
      );
      await tester.ensureVisible(level.first);
      await tester.enterText(level.first, '30');
      await _settle(tester);
      expect(
        _saveOffered(tester, 'billing-save'),
        isFalse,
        reason: 'an add row is not a setting the Save sends',
      );

      await _goElsewhere(tester);
      expect(
        find.byKey(const ValueKey('unsaved-changes-dialog')),
        findsOneWidget,
      );
      await tester.tap(find.byKey(const ValueKey('unsaved-changes-discard')));
      await _settle(tester);
      expect(find.byKey(const ValueKey('billing-save')), findsNothing);
    },
  );
}
