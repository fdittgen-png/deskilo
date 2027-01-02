// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The purchases table marks a bill whose VAT is missing, and leads from its row to the sheet that states it: with the
// pointer, with the keyboard alone, and on the card a phone shows.
import 'package:deskilo/core/demo/data/purchase_repository.dart';
import 'package:deskilo/features/money/domain/purchase.dart';
import 'package:deskilo/features/money/presentation/screens/purchases_desk.dart';
import 'package:deskilo/features/money/presentation/widgets/purchase_tax_sheet.dart';
import 'package:deskilo/features/money/providers/purchase_providers.dart';
import 'package:deskilo/features/money/providers/supplier_providers.dart';
import 'package:deskilo/l10n/app_localizations_en.dart';
import 'package:deskilo_accounting_interchange/deskilo_accounting_interchange.dart' show Supplier;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../../helpers/mock_providers.dart';
import '../../helpers/pump_app.dart';
import '../../helpers/replacing_overrides.dart';
import '../../ux/experience_guards.dart' show loadRealFonts;
import 'purchase_tax_kit.dart';
import 'supplier_bill_vat_fixture.dart';

void main() {
  late FakePurchaseRepository purchases;

  // the table measures its values: in the app's font everything of a bill has its room at 1440 px
  setUpAll(loadRealFonts);
  setUp(() {
    purchases = purchasesWithoutDocument()
      ..held.addAll([
        supplierBill('OUT', DateTime(2026, 5, 4), [billLine(12000, 2000, null, null)]),
        supplierBill('OK', DateTime(2026, 5, 3), [billLine(12000, 2000, 20, 2000)]),
      ]);
  });

  /// The table of both bills in a window of [size].
  Future<void> open(
    WidgetTester tester, {
    Size size = const Size(1440, 900),
    bool mayState = true,
    bool chargesVat = true,
    double textScale = 1,
    List<Supplier> suppliers = const [],
  }) async {
    final router = GoRouter(
      routes: [
        GoRoute(
          path: '/',
          builder: (_, _) => const Scaffold(body: PurchasesDesk(workspaceId: 'ws-1', held: {}, doors: [])),
        ),
      ],
    );
    addTearDown(router.dispose);
    await pumpApp(
      tester,
      null,
      router: router,
      size: size,
      locale: const Locale('en'),
      textScale: textScale,
      overrides: replacingOverrides(standardTestOverrides(), [
        ...purchaseTaxOverrides(purchases, purchases.taxes, mayState: mayState, chargesVat: chargesVat),
        payablesProvider.overrideWith((ref, ws) async => const []),
        suppliersProvider.overrideWith((ref, ws) async => suppliers),
      ]),
    );
    await tester.pumpAndSettle();
  }

  final mark = find.byKey(const ValueKey('purchase-vat-missing-OUT'));

  testWidgets('the row of a bill without its VAT is marked, and the mark goes once it is stated by keyboard', (tester) async {
    await open(tester);
    expect(mark, findsOneWidget);
    expect(find.byKey(const ValueKey('purchase-vat-missing-OK')), findsNothing);
    expect(tester.takeException(), isNull);
    // into the rows, down to the first of them and into its menu, without the pointer
    final rows = find.byKey(const ValueKey('records-row-OUT'));
    Future<bool> menuOpens() async {
      await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.f10);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
      await tester.pumpAndSettle();
      return find.text('State the VAT to deduct').evaluate().isNotEmpty;
    }

    expect(rows, findsOneWidget);
    var opened = false;
    for (var i = 0; i < 40 && !opened; i++) {
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pumpAndSettle();
      opened = await menuOpens();
    }
    expect(opened, isTrue, reason: 'the keyboard reaches the menu of the row');
    for (var i = 0; i < 5 && find.byType(PurchaseTaxSheet).evaluate().isEmpty; i++) {
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      if (find.byType(PurchaseTaxSheet).evaluate().isEmpty) {
        await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
        await tester.pumpAndSettle();
      }
    }
    expect(find.byType(PurchaseTaxSheet), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('purchase-tax-save')));
    await tester.pumpAndSettle();
    expect(purchases.held.firstWhere((d) => d.summary.id == 'OUT').lines.single.recoverableTaxCents, 2000);
    expect(mark, findsNothing);
  });

  testWidgets('who may not state it sees the mark with its words and no way to the sheet', (tester) async {
    await open(tester, mayState: false);
    expect(mark, findsOneWidget);
    expect(
      find.descendant(
        of: mark,
        matchRoot: true,
        matching: find.byTooltip('VAT to deduct not stated. Somebody who approves expenses can state it.'),
      ),
      findsOneWidget,
    );
    expect(find.byKey(const ValueKey('records-action-more')), findsNothing);
  });

  testWidgets('a business without VAT sees no mark and no action', (tester) async {
    await open(tester, chargesVat: false);
    expect(find.text('OUT'), findsOneWidget);
    expect(mark, findsNothing);
    expect(find.byKey(const ValueKey('records-action-more')), findsNothing);
  });

  testWidgets('a business without VAT reads the total of a bill alone, one with VAT its net and its VAT too', (tester) async {
    final en = AppLocalizationsEn();
    for (final chargesVat in [false, true]) {
      await open(tester, chargesVat: chargesVat, size: const Size(1920, 900));
      final amounts = chargesVat ? findsWidgets : findsNothing;
      // the head of the table writes its columns in capitals
      expect(find.text(en.purchaseOrderSummaryNet.toUpperCase()), amounts);
      expect(find.text(en.vatTitle.toUpperCase()), amounts);
      expect(find.text(en.purchasesTotal.toUpperCase()), findsWidgets);
    }
  });

  testWidgets('a bill waiting for its decision is marked, and states nothing yet', (tester) async {
    final d = purchases.held.first;
    purchases.held[0] = PurchaseDetail(
      summary: PurchaseSummary(
        id: 'OUT',
        kind: PurchaseKind.bill,
        state: PurchaseState.pending,
        category: '',
        reference: 'OUT',
        currency: 'EUR',
        grossCents: d.grossCents,
        originalDate: DateTime(2026, 5, 4),
      ),
      revision: 1,
      lines: d.lines,
      sources: const [],
    );
    await open(tester);
    expect(mark, findsOneWidget);
    expect(find.byKey(const ValueKey('records-action-more')), findsNothing);
  });

  testWidgets('a long supplier beside the mark is cut, and the pointer and the menu of the row say it whole with the mark', (tester) async {
    const name = 'Papierhaus am Marktplatz GmbH & Co. KG, Zweigstelle Hamburg-Altona';
    final d = purchases.held.first;
    purchases.held[0] = PurchaseDetail(
      summary: PurchaseSummary(
        id: 'OUT',
        kind: PurchaseKind.bill,
        state: PurchaseState.approved,
        category: '',
        reference: 'OUT',
        currency: 'EUR',
        supplierId: 's-1',
        grossCents: d.grossCents,
        originalDate: DateTime(2026, 5, 4),
      ),
      revision: 1,
      lines: d.lines,
      sources: const [],
    );
    await open(
      tester,
      size: const Size(700, 900),
      mayState: false,
      suppliers: const [Supplier(id: 's-1', number: '1', name: name)],
    );
    expect(mark, findsOneWidget);
    final said = '$name · ${AppLocalizationsEn().purchaseTaxMissing}';
    expect(find.byTooltip(said), findsOneWidget);
    final row = find.byKey(const ValueKey('records-row-OUT'));
    await tester.tap(find.descendant(of: row, matching: find.byKey(const ValueKey('records-action-more'))));
    await tester.pumpAndSettle();
    expect(
      find.descendant(of: find.byKey(const ValueKey('records-action-fact-supplier')), matching: find.text(said)),
      findsOneWidget,
    );
  });

  testWidgets('the mark stays in a narrower window, where the VAT column gives way', (tester) async {
    await open(tester, size: const Size(1000, 900));
    expect(mark, findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a phone shows the button under the card, with large text too', (tester) async {
    await open(tester, size: const Size(390, 1400), textScale: 2);
    expect(find.byKey(const ValueKey('purchase-tax-state-OK')), findsNothing);
    await tester.tap(find.byKey(const ValueKey('purchase-tax-state-OUT')));
    await tester.pumpAndSettle();
    expect(find.byType(PurchaseTaxSheet), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
