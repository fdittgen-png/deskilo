// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A customer's code that asks for a code on each unit: the switch in its form, held to the preferred code before anything is
// sent and in the words of the server's refusal, and the mark on the card.
import 'package:deskilo/core/ui/form_choice_controls.dart' show FieldProblem;
import 'package:deskilo/features/money/domain/customer_item_code.dart';
import 'package:deskilo/features/money/presentation/customer_codes/customer_codes_section.dart';
import 'package:deskilo/features/money/providers/customer_item_code_providers.dart';
import 'package:deskilo/features/money/providers/standalone_invoice_providers.dart' show invoiceGoodsItemsProvider;
import 'package:deskilo/features/stock/providers/stock_providers.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/domain/workspace_permission.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:deskilo/l10n/app_localizations_en.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/fake_customer_codes.dart';
import '../../helpers/mock_providers.dart';
import '../../helpers/pump_app.dart';
import '../stock/stock_items_fakes.dart';

final _en = AppLocalizationsEn();

/// Shows the card of Atelier Lumi's codes; [codes] holds them and takes what is saved.
Future<void> _pump(WidgetTester tester, FakeCustomerCodes codes, {Size size = const Size(1280, 1600), double? textScale}) async {
  await pumpApp(
    tester,
    const Scaffold(
      body: SingleChildScrollView(
        child: CustomerCodesSection(owner: (workspaceId: 'ws-1', customerId: 'c-lumi', itemId: null)),
      ),
    ),
    size: size,
    textScale: textScale,
    overrides: [
      ...standardTestOverrides(),
      customerItemCodesPortProvider.overrideWithValue(codes),
      enabledFeaturesSyncProvider.overrideWithValue(
        const {WorkspaceFeature.customerItemCodes, WorkspaceFeature.stockManagement, WorkspaceFeature.billingCustomers},
      ),
      myPermissionsProvider.overrideWithValue(
        const {WorkspacePermission.viewFinances, WorkspacePermission.viewStock, WorkspacePermission.manageStock},
      ),
      stockQueriesProvider.overrideWithValue(FakeItemQueries()),
      stockConfigCommandsProvider.overrideWithValue(FakeItemConfig()),
      invoiceGoodsItemsProvider.overrideWith((ref, _) async => const []),
    ],
  );
  await tester.pumpAndSettle();
}

Finder _key(String key) => find.byKey(ValueKey(key));

/// The switch 'A code on each unit' as it stands.
SwitchListTile _perUnit(WidgetTester tester) => tester.widget<SwitchListTile>(
  find.descendant(of: _key('customer-code-per-unit'), matching: find.byType(SwitchListTile)),
);

/// [text] under the switch 'A code on each unit'.
Finder _said(String text) => find.descendant(
  of: find.byWidgetPredicate((widget) => widget is FieldProblem && widget.fieldKey == 'per_unit'),
  matching: find.text(text),
);

/// Taps what has [key] and lets the page settle.
Future<void> _tap(WidgetTester tester, String key) async {
  await tester.ensureVisible(_key(key));
  await tester.tap(_key(key));
  await tester.pumpAndSettle();
}

/// Opens the form of the one code LUMI-MUG.
Future<void> _open(WidgetTester tester) => _tap(tester, 'customer-code-id-LUMI-MUG-c-lumi');

void main() {
  testWidgets('it can be switched on once the code is the preferred one, and both are sent', (tester) async {
    final codes = FakeCustomerCodes([customerCode('LUMI-MUG')]);
    await _pump(tester, codes);
    await _open(tester);
    expect(find.text(_en.customerCodeFieldPerUnit), findsOneWidget);
    expect(find.text(_en.customerCodePerUnitHelp), findsOneWidget);
    expect(_perUnit(tester).onChanged, isNull, reason: 'not the preferred code');
    await _tap(tester, 'customer-code-preferred');
    await _tap(tester, 'customer-code-per-unit');
    expect(_perUnit(tester).value, isTrue);
    await _tap(tester, 'customer-code-save');
    final sent = codes.saves.single.sent;
    expect((sent['preferred'], sent['per_unit'], sent['code']), (true, true, 'LUMI-MUG'));
    expect(_key('customer-code-save'), findsNothing);
  });

  testWidgets('switched off it is sent as off', (tester) async {
    final codes = FakeCustomerCodes([customerCode('LUMI-MUG', preferred: true, perUnit: true)]);
    await _pump(tester, codes);
    await _open(tester);
    expect(_perUnit(tester).value, isTrue);
    await _tap(tester, 'customer-code-per-unit');
    await _tap(tester, 'customer-code-save');
    expect((codes.saves.single.sent['preferred'], codes.saves.single.sent['per_unit']), (true, false));
  });

  testWidgets('without the preferred code it is refused at its field before anything is sent', (tester) async {
    final codes = FakeCustomerCodes([customerCode('LUMI-MUG', preferred: true, perUnit: true)]);
    await _pump(tester, codes);
    await _open(tester);
    await _tap(tester, 'customer-code-preferred');
    expect(_perUnit(tester).onChanged, isNotNull, reason: 'it can still be switched off');
    await _tap(tester, 'customer-code-save');
    expect(_said(_en.customerCodeReasonNeedsPreferred), findsOneWidget);
    expect(find.text(_en.customerCodeReasonNeedsPreferred), findsOneWidget, reason: 'and nowhere else');
    expect(codes.saves, isEmpty);
    await _tap(tester, 'customer-code-per-unit');
    await _tap(tester, 'customer-code-save');
    expect((codes.saves.single.sent['preferred'], codes.saves.single.sent['per_unit']), (false, false));
    expect(_key('customer-code-save'), findsNothing);
  });

  testWidgets('the refusal of the server stands at the same field in the same words, and the next save goes through', (tester) async {
    final codes = FakeCustomerCodes([customerCode('LUMI-MUG', preferred: true, perUnit: true)]);
    await _pump(tester, codes);
    await _open(tester);
    codes.refusal = const CustomerCodeRefused('per_unit', CustomerCodeReason.needsPreferred);
    await _tap(tester, 'customer-code-save');
    expect(_said(_en.customerCodeReasonNeedsPreferred), findsOneWidget);
    expect(find.text(_en.customerCodeReasonNeedsPreferred), findsOneWidget, reason: 'and nowhere else');
    codes.refusal = null;
    await _tap(tester, 'customer-code-save');
    expect(codes.saves, hasLength(2));
    expect(_key('customer-code-save'), findsNothing);
  });

  testWidgets('out of use and no longer on each unit is more than the use: the whole code is sent', (tester) async {
    final codes = FakeCustomerCodes([customerCode('LUMI-MUG', preferred: true, perUnit: true)]);
    await _pump(tester, codes);
    await _open(tester);
    await _tap(tester, 'customer-code-active');
    await _tap(tester, 'customer-code-save');
    expect(codes.saves.single.sent, {'active': false});
    await _open(tester);
    await _tap(tester, 'customer-code-active');
    await _tap(tester, 'customer-code-per-unit');
    await _tap(tester, 'customer-code-save');
    expect((codes.saves.last.sent['per_unit'], codes.saves.last.sent['active'], codes.saves.last.sent['code']), (false, false, 'LUMI-MUG'));
  });

  for (final width in [390.0, 768.0, 1280.0]) {
    testWidgets('at ${width.toInt()} px with larger text the card marks it and the form holds', (tester) async {
      final codes = FakeCustomerCodes([customerCode('LUMI-MUG', preferred: true, perUnit: true), customerCode('LUMI-OLD')]);
      await _pump(tester, codes, size: Size(width, 900), textScale: 1.3);
      Finder marked(String id) => find.descendant(of: _key(id), matching: find.textContaining(_en.customerCodePerUnitMark));
      expect(marked('customer-code-id-LUMI-MUG-c-lumi'), findsOneWidget);
      expect(marked('customer-code-id-LUMI-OLD-c-lumi'), findsNothing);
      await _open(tester);
      await tester.ensureVisible(_key('customer-code-per-unit'));
      expect(tester.takeException(), isNull);
      expect(tester.getRect(_key('customer-code-per-unit')).right, lessThanOrEqualTo(width));
    });
  }
}
