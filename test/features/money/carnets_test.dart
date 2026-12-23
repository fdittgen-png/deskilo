// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #1279 S4 — the carnet surfaces: Billing keeps the catalogue, a member's
// page shows what is left and lets whoever issues invoices sell another.
import 'dart:async';

import 'package:deskilo/app/app.dart';
import 'package:deskilo/core/demo/data/demo_money.dart';
import 'package:deskilo/features/money/domain/credit_product.dart';
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../../helpers/fake_credit_repository.dart';
import '../../helpers/mock_providers.dart';

Future<void> _pumpBilling(WidgetTester tester, FakeCreditRepository credits,
    {required bool carnetsOn, bool chargesVat = false}) async {
  await tester.binding.setSurfaceSize(const Size(800, 2400));
  addTearDown(() => tester.binding.setSurfaceSize(null));
  final workspace = FakeWorkspaceRepository.withWorkspace(featureFlags: {'carnets': carnetsOn});
  if (chargesVat) workspace.workspaces[0] = workspace.workspaces[0].copyWith(vatRegime: 'vat_registered');
  await tester.pumpWidget(ProviderScope(
    overrides: standardTestOverrides(credits: credits, workspace: workspace),
    child: const DeskiloApp(),
  ));
  await tester.pumpAndSettle();
  final context = tester.element(find.byType(Scaffold).first);
  unawaited(GoRouter.of(context).push('/billing'));
  await tester.pumpAndSettle();
}

/// #4689 -- fixed frames for a task to open or close (a span of fake time, not a settle).
Future<void> _frames(WidgetTester tester) async {
  for (var k = 0; k < 6; k++) {
    await tester.pump(const Duration(milliseconds: 200));
  }
}

void main() {
  testWidgets('Billing offers no carnets while the feature is off',
      (tester) async {
    await _pumpBilling(tester, FakeCreditRepository(), carnetsOn: false);
    expect(find.byKey(const ValueKey('carnets-editor')), findsNothing);
  });

  testWidgets('an owner adds a carnet and switches it off', (tester) async {
    final credits = FakeCreditRepository();
    await _pumpBilling(tester, credits, carnetsOn: true);

    // #4689 -- a carnet is added in a task beside the carnets' table
    await tester.ensureVisible(find.byKey(const ValueKey('carnet-new')));
    await tester.tap(find.byKey(const ValueKey('carnet-new')));
    await _frames(tester);
    await tester.enterText(find.byKey(const ValueKey('carnet-name')), 'Carnet 10');
    await tester.enterText(find.byKey(const ValueKey('carnet-half-days')), '10');
    await tester.enterText(find.byKey(const ValueKey('carnet-price')), '50');
    await tester.tap(find.byKey(const ValueKey('carnet-add')));
    await tester.pumpAndSettle();

    expect(credits.products.single.name, 'Carnet 10');
    expect(credits.products.single.halfDays, 10);
    expect(credits.products.single.priceCents, 5000);
    expect(credits.products.single.validityMonths, isNull,
        reason: 'an empty validity is a carnet that never expires');

    final row = find.byKey(ValueKey('carnet-${credits.products.single.id}'));
    await tester.ensureVisible(row);
    await tester.tap(row);
    await tester.pumpAndSettle();
    expect(credits.products.single.active, isFalse);
  });

  for (final chargesVat in const [true, false]) {
    testWidgets('the price field ${chargesVat ? 'says that VAT is included' : 'says nothing about VAT without VAT'}',
        (tester) async {
      await _pumpBilling(tester, FakeCreditRepository(), carnetsOn: true, chargesVat: chargesVat);
      await tester.ensureVisible(find.byKey(const ValueKey('carnet-new')));
      await tester.tap(find.byKey(const ValueKey('carnet-new')));
      await _frames(tester);
      final price = find.byKey(const ValueKey('carnet-price'));
      expect(find.descendant(of: price, matching: find.text('Price, VAT included')),
          chargesVat ? findsOneWidget : findsNothing);
    });
  }

  // #4650 -- a carnet is corrected in its task; a sale keeps what it was sold with
  testWidgets('a carnet is corrected in its task', (tester) async {
    final credits = FakeCreditRepository();
    await credits.createCreditProduct('ws-1', name: 'Carnet 10', halfDays: 10, priceCents: 5000);
    await _pumpBilling(tester, credits, carnetsOn: true);
    final id = credits.products.single.id;
    await tester.ensureVisible(find.byKey(ValueKey('carnet-row-$id')));
    await tester.tap(find.byKey(ValueKey('carnet-row-$id')));
    for (var k = 0; k < 6; k++) {
      await tester.pump(const Duration(milliseconds: 200));
    }
    await tester.enterText(find.byKey(const ValueKey('carnet-edit-name')), 'Carnet 12');
    await tester.enterText(find.byKey(const ValueKey('carnet-edit-half-days')), '12');
    await tester.tap(find.byKey(const ValueKey('carnet-edit-save')));
    for (var k = 0; k < 6; k++) {
      await tester.pump(const Duration(milliseconds: 200));
    }
    expect([credits.products.single.name, credits.products.single.halfDays], ['Carnet 12', 12]);
  });

  // #4650 -- a carnet with a wrong value says which field, and adds nothing
  testWidgets('a carnet whose price cannot be read says so under the price', (tester) async {
    final credits = FakeCreditRepository();
    await _pumpBilling(tester, credits, carnetsOn: true);
    await tester.ensureVisible(find.byKey(const ValueKey('carnet-new')));
    await tester.tap(find.byKey(const ValueKey('carnet-new')));
    await _frames(tester);
    await tester.enterText(find.byKey(const ValueKey('carnet-name')), 'Carnet 10');
    await tester.enterText(find.byKey(const ValueKey('carnet-half-days')), '900');
    await tester.enterText(find.byKey(const ValueKey('carnet-price')), 'abc');
    await tester.tap(find.byKey(const ValueKey('carnet-add')));
    await _frames(tester);
    expect(find.text('From 1 to 500 half-days.'), findsOneWidget);
    expect(find.text('A number, please.'), findsOneWidget);
    expect(credits.products, isEmpty);
  });

  Future<void> pumpMemberPage(WidgetTester tester, FakeCreditRepository credits,
      {bool admin = true, bool chargesVat = false, double width = 800}) async {
    await tester.binding.setSurfaceSize(Size(width, 2400));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final workspace =
        FakeWorkspaceRepository.withWorkspace(featureFlags: {'carnets': true});
    if (!admin) {
      workspace.myMember =
          workspace.myMember.copyWith(isAdmin: false, isOwner: false);
    }
    final money = DemoMoney();
    if (chargesVat) {
      workspace.workspaces[0] = workspace.workspaces[0].copyWith(vatRegime: 'vat_registered');
      money.vatRates = [
        const VatRate(id: 'vat-1', label: 'Standard', percent: 20, isDefault: true),
        const VatRate(id: 'vat-2', label: 'Reduced', percent: 5.5),
      ];
    }
    await tester.pumpWidget(ProviderScope(
      overrides: standardTestOverrides(credits: credits, workspace: workspace, money: money),
      child: const DeskiloApp(),
    ));
    await tester.pumpAndSettle();
    final context = tester.element(find.byType(Scaffold).first);
    unawaited(GoRouter.of(context).push('/member/${workspace.myMember.id}'));
    await tester.pumpAndSettle();
  }

  testWidgets('a member page shows what is left and sells another',
      (tester) async {
    final credits = FakeCreditRepository()
      ..products.add(const CreditProduct(
          id: 'c10', name: 'Carnet 10', halfDays: 10, priceCents: 5000))
      ..balances['member-1'] = 3;
    await pumpMemberPage(tester, credits);
    final tile = find.byKey(const ValueKey('member-carnets'));
    await tester.ensureVisible(tile);
    expect(find.text('3 carnet half-days left'), findsOneWidget);

    await tester.tap(tile);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('sell-carnet-c10')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('carnet-sell-submit')));
    await tester.pumpAndSettle();

    expect(credits.sales.single, (memberId: 'member-1', productId: 'c10'));
    expect(find.text('13 carnet half-days left'), findsOneWidget);
  });

  /// Opens the sale from the member's page.
  Future<void> openSale(WidgetTester tester) async {
    final tile = find.byKey(const ValueKey('member-carnets'));
    await tester.ensureVisible(tile);
    await tester.tap(tile);
    await tester.pumpAndSettle();
  }

  for (final width in const [390.0, 768.0, 1440.0]) {
    testWidgets('a carnet is sold with its amount on the button at ${width.toInt()} px', (tester) async {
      final credits = FakeCreditRepository()
        ..products.addAll(const [
          CreditProduct(id: 'c10', name: 'Carnet 10', halfDays: 10, priceCents: 12000, validityMonths: 12),
          CreditProduct(id: 'c5', name: 'Carnet 5', halfDays: 5, priceCents: 7000, vatRateId: 'vat-2'),
          CreditProduct(id: 'off', name: 'Old carnet', halfDays: 20, priceCents: 9000, active: false),
        ]);
      await pumpMemberPage(tester, credits, chargesVat: true, width: width);
      await openSale(tester);

      expect(find.text('10 half-days · €120.00 incl. VAT 20%'), findsOneWidget);
      expect(find.textContaining('valid 12 months'), findsOneWidget);
      expect(find.text('5 half-days · €70.00 incl. VAT 5.5%'), findsOneWidget, reason: 'a product with its own rate names it');
      expect(find.byKey(const ValueKey('sell-carnet-off')), findsNothing, reason: 'a carnet switched off is not offered');
      final submit = find.byKey(const ValueKey('carnet-sell-submit'));
      expect(tester.widget<FilledButton>(submit).onPressed, isNull, reason: 'nothing is chosen at first');

      await tester.tap(find.byKey(const ValueKey('sell-carnet-c10')));
      await tester.pumpAndSettle();
      expect(credits.sales, isEmpty, reason: 'a choice sells nothing');
      expect(find.descendant(of: submit, matching: find.text('Sell for €120.00')), findsOneWidget);
      expect(tester.getSize(submit).height, greaterThanOrEqualTo(48));
      await tester.tap(submit);
      await tester.pumpAndSettle();
      expect(credits.sales.single, (memberId: 'member-1', productId: 'c10'));
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('a business that charges no VAT names none', (tester) async {
    final credits = FakeCreditRepository()
      ..products.add(const CreditProduct(id: 'c10', name: 'Carnet 10', halfDays: 10, priceCents: 12000));
    await pumpMemberPage(tester, credits);
    await openSale(tester);
    expect(find.text('10 half-days · €120.00'), findsOneWidget);
    expect(find.textContaining('incl. VAT'), findsNothing);
  });

  testWidgets('with no carnet to sell the task says where they are set up', (tester) async {
    await pumpMemberPage(tester, FakeCreditRepository());
    await openSale(tester);
    expect(find.text('There is no carnet to sell. Carnets are set up on the page “Pricing & packages”.'), findsOneWidget);
    expect(find.byKey(const ValueKey('carnet-sell-submit')), findsNothing);
  });

  testWidgets('a single half-day reads in the singular, and the tile is '
      'there to read, not to sell, for someone who does not invoice',
      (tester) async {
    final credits = FakeCreditRepository()..balances['member-1'] = 1;
    await pumpMemberPage(tester, credits, admin: false);
    final tile = find.byKey(const ValueKey('member-carnets'));
    await tester.ensureVisible(tile);
    expect(find.text('1 carnet half-day left'), findsOneWidget);
    expect(tester.widget<ListTile>(tile).onTap, isNull);
  });
}
