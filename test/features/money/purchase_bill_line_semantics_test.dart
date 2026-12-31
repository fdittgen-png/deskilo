// SPDX-License-Identifier: AGPL-3.0-or-later
//
// While the words of the page are given to a screen reader, "More about this line" of a supplier's bill is opened by its
// node, and the description under it is found, takes the cursor and is typed into: on the bill itself, and on a form where
// the list of a country and of a currency was open before. The test proves the words and the actions of the app; how a
// browser turns a click into such an action is not part of it.
import 'dart:async';

import 'package:deskilo/core/demo/data/purchase_repository.dart';
import 'package:deskilo/core/time/clock.dart';
import 'package:deskilo/core/ui/adaptive/task_surface.dart';
import 'package:deskilo/core/ui/country_field.dart';
import 'package:deskilo/core/ui/currency_field.dart';
import 'package:deskilo/core/ui/view_focus_keeper.dart';
import 'package:deskilo/features/money/domain/supplier_contact.dart';
import 'package:deskilo/features/money/presentation/widgets/purchase_bill_line_fields.dart';
import 'package:deskilo/features/money/presentation/widgets/purchase_bill_lines.dart';
import 'package:deskilo/features/money/presentation/widgets/purchase_dialogs.dart';
import 'package:deskilo/features/money/providers/money_providers.dart';
import 'package:deskilo/features/money/providers/purchase_providers.dart';
import 'package:deskilo/features/money/providers/supplier_providers.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:deskilo_accounting_interchange/deskilo_accounting_interchange.dart';
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

const _rates = [VatRate(id: 'r-20', label: 'Standard', percent: 20, isDefault: true)];
final _now = DateTime(2026, 12, 23, 10);

/// Opens [form] over the page of an app [width] wide, its pages in a part of the window as beside a menu.
Future<void> _open(WidgetTester tester, double width, void Function(BuildContext) form) async {
  tester.view
    ..physicalSize = Size(width, 900)
    ..devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        clockProvider.overrideWithValue(FixedClock(_now)),
        realClockProvider.overrideWithValue(FixedClock(_now)),
        purchaseRepositoryProvider.overrideWithValue(FakePurchaseRepository()),
        suppliersProvider.overrideWith((ref, ws) async => const [Supplier(id: 's-1', number: '401', name: 'Agence Numa')]),
        supplierCountryProvider.overrideWith((ref, key) async => ''),
        supplierTermsProvider.overrideWith((ref, key) async => const SupplierTerms(paymentTermDays: 30)),
        paymentTermProfilesProvider.overrideWith((ref, ws) async => const []),
        vatRatesProvider.overrideWith((ref) async => _rates),
      ],
      child: MaterialApp.router(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        builder: (context, child) => Semantics(container: true, child: ViewFocusKeeper(child: child!)),
        routerConfig: GoRouter(
          routes: [
            GoRoute(
              path: '/',
              builder: (_, _) => Scaffold(
                body: Builder(
                  builder: (context) => TextButton(onPressed: () => form(context), child: const Text('Open')),
                ),
              ),
            ),
          ],
        ),
      ),
    ),
  );
  await tester.tap(find.text('Open'));
  await tester.pumpAndSettle();
}

/// The node with [label] that can do [action], as a screen reader finds it in the words of the page.
SemanticsNode _node(WidgetTester tester, String label, SemanticsAction action) =>
    find.semantics.byPredicate((node) {
      final data = node.getSemanticsData();
      return data.hasAction(action) && data.label.split('\n').first == label;
    }).evaluate().single;

/// Does [action] on the node with [label].
Future<void> _act(WidgetTester tester, String label, SemanticsAction action, [Object? value]) async {
  final node = _node(tester, label, action);
  node.owner!.performAction(node.id, action, value);
  await tester.pumpAndSettle();
}

/// Puts the cursor into the field with [label] and types [text] there.
Future<void> _type(WidgetTester tester, String label, String text) async {
  await _act(tester, label, SemanticsAction.focus);
  tester.testTextInput.updateEditingValue(
    TextEditingValue(text: text, selection: TextSelection.collapsed(offset: text.length)),
  );
  await tester.pumpAndSettle();
}

/// Presses the node with [label] with a mouse, in its middle.
Future<void> _click(WidgetTester tester, String label) async {
  final node = _node(tester, label, SemanticsAction.tap);
  var at = node.rect.center;
  for (SemanticsNode? n = node; n != null; n = n.parent) {
    if (n.transform case final t?) at = MatrixUtils.transformPoint(t, at);
  }
  await tester.tapAt(at, kind: PointerDeviceKind.mouse);
  await tester.pumpAndSettle();
}

/// Opens the fold with [press] and types a description.
Future<void> _describe(WidgetTester tester, Future<void> Function() press) async {
  final description = find.byKey(const ValueKey('purchase-description'));
  await _type(tester, 'Total including tax', '2664.00');
  expect(description, findsNothing);
  await press();
  await _type(tester, 'Description (optional)', 'Paper and folders');
  final text = tester.widget<EditableText>(find.descendant(of: description, matching: find.byType(EditableText)));
  expect(text.focusNode.hasFocus, isTrue);
  expect(text.controller.text, 'Paper and folders');
  expect(_node(tester, 'Description (optional)', SemanticsAction.focus).getSemanticsData().value, 'Paper and folders');
}

void main() {
  const more = 'More about this line';
  for (final width in const [360.0, 1440.0]) {
    for (final byMouse in const [false, true]) {
      final how = '${byMouse ? 'pressed in the middle of' : 'opened by'} its node, at ${width.toInt()}';

      testWidgets('a bill: the fold is $how, and the description is typed', (tester) async {
        final semantics = tester.ensureSemantics();
        await _open(tester, width, (context) => unawaited(showPurchaseBillDialog(context, 'ws')));
        await _describe(tester, () => byMouse ? _click(tester, more) : _act(tester, more, SemanticsAction.tap));
        semantics.dispose();
      });

      testWidgets('after a country and a currency were typed the fold is $how', (tester) async {
        final semantics = tester.ensureSemantics();
        final country = TextEditingController(), currency = TextEditingController();
        addTearDown(country.dispose);
        addTearDown(currency.dispose);
        final line = BillLineEntry()..percent = 20;
        await _open(
          tester,
          width,
          (context) => unawaited(
            showTask<void>(
              context,
              size: TaskSize.standard,
              builder: (_) => Material(
                child: SingleChildScrollView(
                  child: Column(
                    children: [
                      CountryField(controller: country),
                      CurrencyField(controller: currency, label: 'Currency'),
                      PurchaseBillLineFields(
                        workspaceId: 'ws',
                        line: line,
                        index: 0,
                        currency: 'EUR',
                        withVat: true,
                        rates: _rates,
                        showProblems: false,
                        onChanged: () {},
                        onRemove: null,
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        );
        for (final (label, typed) in const [('Country', 'fra'), ('Currency', 'chf')]) {
          await _type(tester, label, typed);
          expect(find.textContaining(' · ').hitTestable(), findsWidgets, reason: 'the list is open');
          await tester.sendKeyEvent(LogicalKeyboardKey.enter);
          await tester.pumpAndSettle();
        }
        expect((country.text, currency.text), ('FR', 'CHF'));
        await _describe(tester, () => byMouse ? _click(tester, more) : _act(tester, more, SemanticsAction.tap));
        semantics.dispose();
      });
    }
  }
}
