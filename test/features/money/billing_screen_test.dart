// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Fee bands edit as one ordered, gap-free set: boundaries stay increasing,
// adding splits a band, removing merges it (#194). #4689 -- the bands, the
// levels and the packages are tables; one is changed in a task beside its
// table, and the page's one Save sends the bands and the levels.
import 'dart:async';

import 'package:deskilo/app/app.dart';
import 'package:deskilo/features/money/providers/money_providers.dart' show allPackagesProvider, feeBandsProvider, subscriptionLevelsProvider;
import 'package:deskilo/features/workspace/domain/member.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../../helpers/demo_money.dart';
import '../../helpers/mock_providers.dart';

Future<DemoMoney> pumpBilling(
  WidgetTester tester, {
  DemoMoney? money,
  FakeWorkspaceRepository? workspace,
  Size size = const Size(800, 1400),
}) async {
  money ??= DemoMoney();
  // The editor stacks both sections; a taller surface keeps every control
  // hit-testable without scrolling choreography.
  await tester.binding.setSurfaceSize(size);
  addTearDown(() => tester.binding.setSurfaceSize(null));
  await tester.pumpWidget(
    ProviderScope(
      overrides: standardTestOverrides(money: money, workspace: workspace),
      child: const DeskiloApp(),
    ),
  );
  await tester.pumpAndSettle();
  final context = tester.element(find.byType(Scaffold).first);
  unawaited(GoRouter.of(context).push('/billing'));
  await tester.pumpAndSettle();
  return money;
}

/// Frames enough for a dialog or a snackbar to arrive (a fixed span of fake
/// time, not a wait).
Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 4; i++) {
    await tester.pump(const Duration(milliseconds: 500));
  }
}

Finder _k(String key) => find.byKey(ValueKey(key));

/// Opens what the row or card keyed [key] opens.
Future<void> _open(WidgetTester tester, String key) async {
  await tester.ensureVisible(_k(key).first);
  await tester.tap(_k(key).first);
  await _settle(tester);
}

/// Corrects band [index] in its task: the fields given, then Apply.
Future<void> _band(WidgetTester tester, int index, {String? to, String? fee, String? overage}) async {
  await _open(tester, 'billing-band-$index');
  if (to != null) await tester.enterText(_k('billing-band-to'), to);
  if (fee != null) await tester.enterText(_k('billing-band-fee'), fee);
  if (overage != null) await tester.enterText(_k('billing-band-overage'), overage);
  await tester.tap(_k('billing-band-apply'));
  await _settle(tester);
}

/// Removes band [index] from its task.
Future<void> _removeBand(WidgetTester tester, int index) async {
  await _open(tester, 'billing-band-$index');
  await tester.tap(_k('billing-band-remove'));
  await _settle(tester);
}

Future<void> _save(WidgetTester tester) async {
  await tester.pump(); // #4646 -- Save is offered once the edit is drawn
  await tester.tap(_k('billing-save'));
  await _settle(tester);
  // #4644 -- on a phone a Save's snackbar stands over the page's action bar until it goes
  for (var i = 0; i < 5; i++) {
    await tester.pump(const Duration(seconds: 1));
  }
}

/// The page of a business that asks everybody the same: one fee of 40 a month [stored], or none yet; places are booked
/// only when [places] says so.
Future<DemoMoney> _pumpOneFee(WidgetTester tester, {bool stored = true, bool places = false, Size size = const Size(800, 1400)}) {
  final money = DemoMoney();
  final band = money.feeBands.first;
  money.feeBands
    ..clear()
    ..addAll([if (stored) band.copyWith(fromPct: 0, toPct: 100, feeCents: 4000, overageFeeCents: 1500)]);
  return pumpBilling(
    tester,
    money: money,
    size: size,
    workspace: FakeWorkspaceRepository.withWorkspace(featureFlags: {WorkspaceFeature.placeBooking.dbKey: places}),
  );
}

/// Opens the new-package task and fills what is given.
Future<void> _newPackage(WidgetTester tester, {String? name, String? days, String? price}) async {
  await _open(tester, 'billing-new-package');
  if (name != null) await tester.enterText(_k('billing-package-name'), name);
  if (days != null) await tester.enterText(_k('billing-package-days'), days);
  if (price != null) await tester.enterText(_k('billing-package-price'), price);
}

void main() {
  for (final width in const [390.0, 1024.0, 1440.0, 1920.0]) {
    testWidgets('#4644 at ${width.toInt()}: fee bands, levels and packages are sections, each name beside its card '
        'at the desk, and Save stays in view', (tester) async {
      await pumpBilling(tester, size: Size(width, 1000));
      for (final section in const ['bands', 'levels', 'packages']) {
        expect(find.byKey(ValueKey('billing-section-$section')), findsOneWidget);
      }
      if (width >= 1024) {
        final card = tester.getRect(find.byKey(const ValueKey('billing-card-bands')));
        final add = tester.getRect(find.byKey(const ValueKey('billing-add-band')));
        expect(add.right, lessThanOrEqualTo(card.left), reason: 'Add band is an action of the section, beside its card');
      }
      // #4689 -- where the names stand beside the cards, the lists are tables (bands, levels, packages); in one column
      // (a phone, or a 1024 desk with its menu) they are cards
      expect(
        find.byKey(const ValueKey('records-rows')),
        width >= 1440 ? findsNWidgets(3) : findsNothing,
      );
      expect(tester.getRect(find.byKey(const ValueKey('billing-save'))).bottom, lessThanOrEqualTo(1000));
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('fee bands render ordered with their ranges and prices', (tester) async {
    await pumpBilling(tester);
    // The three seeded bands: (0,25], (25,50], (50,100].
    expect(find.text('0% to 25%'), findsOneWidget);
    expect(find.text('25% to 50%'), findsOneWidget);
    expect(find.text('50% to 100%'), findsOneWidget);
    // Fees 150 and 250; overages 15 and 8.
    expect(find.text('€150.00'), findsOneWidget);
    expect(find.text('€250.00'), findsOneWidget);
    expect(find.text('€15.00'), findsOneWidget);
    expect(find.text('€8.00'), findsOneWidget);
  });

  testWidgets('a fee corrected in its task persists the whole band set via the RPC shape', (tester) async {
    final money = await pumpBilling(tester);
    await _band(tester, 2, fee: '300');
    expect(money.feeBands.last.feeCents, 25000, reason: 'a draft until the page is saved');
    await _save(tester);
    expect(money.feeBands, hasLength(3));
    expect(money.feeBands.last.fromPct, 50);
    expect(money.feeBands.last.toPct, 100);
    expect(money.feeBands.last.feeCents, 30000);
  });

  testWidgets('a bound outside its neighbours is said in the task, and the band stays', (tester) async {
    final money = await pumpBilling(tester);
    final before = List.of(money.feeBands);
    // The second band's upper bound below the first band's 25.
    await _band(tester, 1, to: '20');
    expect(find.text('A whole number from 26 to 99.'), findsOneWidget);
    expect(_k('billing-band-apply'), findsOneWidget, reason: 'the task stays open');
    expect(money.feeBands, before);
  });

  // #4651 -- a band's mistake stands under its own field, and goes when it is corrected
  testWidgets('a band mistake is said under its own field, and goes when corrected', (tester) async {
    await pumpBilling(tester);
    await _band(tester, 0, fee: 'abc');
    final fee = _k('billing-band-fee');
    expect(find.descendant(of: fee, matching: find.text('A number, please.')), findsOneWidget);
    expect(find.text('A number, please.'), findsOneWidget, reason: 'under that field only');
    await tester.enterText(fee, '12');
    await tester.tap(_k('billing-band-apply'));
    await _settle(tester);
    expect(_k('billing-band-apply'), findsNothing);
    expect(find.text('€12.00'), findsOneWidget);
  });

  // #4651 -- a read of the business again keeps the editor: what is changed stays
  testWidgets('a reload while editing keeps what was changed', (tester) async {
    await pumpBilling(tester);
    await _band(tester, 2, fee: '300');
    ProviderScope.containerOf(tester.element(find.byKey(const ValueKey('billing-save'))))
      ..invalidate(feeBandsProvider)
      ..invalidate(subscriptionLevelsProvider)
      ..invalidate(allPackagesProvider);
    await tester.pump();
    await _settle(tester);
    expect(find.text('€300.00'), findsOneWidget);
  });

  testWidgets('adding a band splits the last one; removing merges it back', (tester) async {
    final money = await pumpBilling(tester);
    await tester.tap(find.text('Add band'));
    await _settle(tester);
    // Midpoint of (50,100] is 75.
    expect(find.text('75% to 100%'), findsOneWidget);
    await _save(tester);
    expect(money.feeBands, hasLength(4));
    expect(money.feeBands[2].toPct, 75);

    // Removing (50,75] takes ITS lower boundary 50: the range merges
    // into the previous band, (25,50] -> (25,75].
    await _removeBand(tester, 2);
    await _save(tester);
    expect(money.feeBands, hasLength(3));
    expect(money.feeBands[1].fromPct, 25);
    expect(money.feeBands[1].toPct, 75);
    expect(money.feeBands.last.fromPct, 75);
  });

  testWidgets(
      "removing a middle band takes ITS 'from' boundary — the range merges "
      'into the previous band, not the next (field report: deleting the '
      '"from 25%" row must not erase the 50 boundary)', (tester) async {
    final money = await pumpBilling(tester);
    await _removeBand(tester, 1);
    expect(find.text('0% to 50%'), findsOneWidget);
    expect(find.text('50% to 100%'), findsOneWidget);
    expect(find.text('25% to 50%'), findsNothing);
    // The first band's upper bound extended to the removed row's 50,
    // keeping ITS prices (overage 15); the removed band's fee 150 and
    // overage 8 vanish with the row.
    expect(find.text('€15.00'), findsOneWidget);
    expect(find.text('€150.00'), findsNothing);
    expect(find.text('€8.00'), findsNothing);
    await _save(tester);
    expect(money.feeBands, hasLength(2));
    expect(money.feeBands.first.fromPct, 0);
    expect(money.feeBands.first.toPct, 50);
    expect(money.feeBands.first.feeCents, 0);
    expect(money.feeBands.first.overageFeeCents, 1500);
  });

  testWidgets("a corrected bound moves the next band's start (#194)", (tester) async {
    await pumpBilling(tester);
    // Raise the first band's upper boundary 25 -> 30: the second band's
    // derived lower boundary follows, before any save.
    await _band(tester, 0, to: '30');
    expect(find.text('0% to 30%'), findsOneWidget);
    expect(find.text('30% to 50%'), findsOneWidget);
    expect(find.text('25% to 50%'), findsNothing);
  });

  testWidgets('removing the first band deletes exactly that range (#194)', (tester) async {
    final money = await pumpBilling(tester);
    await _removeBand(tester, 0);
    // (0,25] is gone; the former second band now starts at 0.
    expect(find.text('0% to 50%'), findsOneWidget);
    expect(find.text('50% to 100%'), findsOneWidget);
    // The survivors keep their own prices; the removed band's overage 15
    // vanishes with it.
    expect(find.text('€150.00'), findsOneWidget);
    expect(find.text('€250.00'), findsOneWidget);
    expect(find.text('€15.00'), findsNothing);
    await _save(tester);
    expect(money.feeBands, hasLength(2));
    expect(money.feeBands.first.fromPct, 0);
    expect(money.feeBands.first.toPct, 50);
    expect(money.feeBands.first.feeCents, 15000);
  });

  testWidgets('the last band offers no removal (#194)', (tester) async {
    await pumpBilling(tester);
    await _open(tester, 'billing-band-2');
    expect(_k('billing-band-remove'), findsNothing);
    expect(_k('billing-band-to'), findsNothing, reason: 'the last band ends at 100 %');
    Navigator.of(tester.element(_k('billing-band-apply'))).pop();
    await _settle(tester);
    await _open(tester, 'billing-band-0');
    expect(_k('billing-band-remove'), findsOneWidget);
  });

  testWidgets('a level withdrawn, a level added and allow-custom persist (#128)', (tester) async {
    final money = await pumpBilling(tester);
    // withdraw the suggested 75
    await _open(tester, 'billing-level-75');
    await tester.tap(_k('billing-level-offered'));
    await tester.tap(_k('billing-level-apply'));
    await _settle(tester);
    expect(find.text('Not offered'), findsOneWidget);
    // a level of the business's own
    await _open(tester, 'billing-new-level');
    await tester.enterText(_k('billing-level-value'), '60');
    await tester.tap(_k('billing-add-level'));
    await _settle(tester);
    expect(_k('billing-level-60'), findsOneWidget);

    await tester.ensureVisible(find.text('Allow negotiated custom value'));
    await tester.tap(find.text('Allow negotiated custom value'));
    await _save(tester);
    expect(money.subscriptionLevels.enabledPresets, [25, 50, 100]);
    expect(money.subscriptionLevels.extraLevels, [60]);
    expect(money.subscriptionLevels.allowCustom, isTrue);
    expect(money.subscriptionLevels.offeredLevels, [25, 50, 60, 100]);
  });

  testWidgets('a level of the business is removed in its task', (tester) async {
    final money = await pumpBilling(tester);
    await _open(tester, 'billing-new-level');
    await tester.enterText(_k('billing-level-value'), '60');
    await tester.tap(_k('billing-add-level'));
    await _settle(tester);
    await _open(tester, 'billing-level-60');
    await tester.tap(_k('billing-level-apply'));
    await _settle(tester);
    expect(_k('billing-level-60'), findsNothing);
    expect(money.subscriptionLevels.extraLevels, isEmpty);
  });

  testWidgets('workers are redirected away from /billing', (tester) async {
    final workspace = FakeWorkspaceRepository.withWorkspace()
      ..myMember = const Member(
        id: 'member-1',
        workspaceId: 'ws-1',
        userId: 'user-1',
        isAdmin: false,
        isOwner: false,
        status: MemberStatus.active,
      );
    await tester.pumpWidget(
      ProviderScope(
        overrides: standardTestOverrides(workspace: workspace),
        child: const DeskiloApp(),
      ),
    );
    await tester.pumpAndSettle();
    final context = tester.element(find.byType(Scaffold).first);
    unawaited(GoRouter.of(context).push('/billing'));
    await tester.pumpAndSettle();

    expect(find.text('Pricing & packages'), findsNothing);
    expect(find.text('Fee bands'), findsNothing);
  });

  testWidgets('the packages table lists the seeded pack and adds a new one in a task (0042)', (tester) async {
    final money = await pumpBilling(tester);
    // The default fake seeds one 5-day pack at €40.
    expect(find.text('5-day pack'), findsOneWidget);
    expect(find.text('€40.00'), findsOneWidget);
    await _newPackage(tester, name: '10-day pack', days: '10', price: '70');
    await tester.tap(_k('billing-add-package'));
    await _settle(tester);
    expect(money.packages, hasLength(2));
    final added = money.packages.last;
    expect(added.name, '10-day pack');
    expect(added.days, 10);
    expect(added.priceCents, 7000);
    expect(find.text('Saved.'), findsOneWidget);
  });

  // #4650 -- a wrong value is said under its field, and two quick presses add one package
  testWidgets('a package without its values says which, and adds nothing', (tester) async {
    final money = await pumpBilling(tester);
    await _newPackage(tester, days: 'x', price: 'abc');
    await tester.tap(_k('billing-add-package'));
    await _settle(tester);
    expect(find.text('Give it a name.'), findsOneWidget);
    expect(find.text('A whole number of days, at least 1.'), findsOneWidget);
    expect(find.text('A number, please.'), findsOneWidget);
    expect(money.packages, hasLength(1));
  });

  testWidgets('two quick presses of Add package add one package', (tester) async {
    final money = await pumpBilling(tester);
    await _newPackage(tester, name: '10-day pack', days: '10', price: '70');
    await tester.tap(_k('billing-add-package'));
    await tester.tap(_k('billing-add-package'), warnIfMissed: false);
    await _settle(tester);
    expect(money.packages, hasLength(2));
  });

  // #4650 -- a level outside 1 to 100 is said under its field
  testWidgets('a level outside 1 to 100 says so', (tester) async {
    await pumpBilling(tester);
    await _open(tester, 'billing-new-level');
    await tester.enterText(_k('billing-level-value'), '250');
    await tester.tap(_k('billing-add-level'));
    await _settle(tester);
    expect(find.text('A percentage from 1 to 100.'), findsOneWidget);
  });

  // #4650 -- a package is corrected; a purchase keeps what it was bought at
  testWidgets('a package is corrected in its task', (tester) async {
    final money = await pumpBilling(tester);
    await _open(tester, 'package-package-5');
    await tester.enterText(_k('billing-package-edit-name'), '6-day pack');
    await tester.enterText(_k('billing-package-edit-days'), '6');
    await tester.tap(_k('billing-package-edit-save'));
    await _settle(tester);
    expect([money.packages.single.name, money.packages.single.days], ['6-day pack', 6]);
    expect(find.text('6-day pack'), findsOneWidget);
  });

  testWidgets('a switched-off package is shown only when asked for', (tester) async {
    await pumpBilling(tester);
    await tester.ensureVisible(_k('billing-switch-package-5'));
    await tester.tap(_k('billing-switch-package-5'));
    await _settle(tester);
    expect(find.text('5-day pack'), findsNothing, reason: 'switched off, it leaves the list');
    await tester.tap(_k('billing-packages-show-off'));
    await _settle(tester);
    expect(find.text('5-day pack'), findsOneWidget);
  });

  testWidgets('toggling a package off deactivates it (0042)', (tester) async {
    final money = await pumpBilling(tester);
    expect(money.packages.single.active, isTrue);
    await tester.ensureVisible(_k('billing-switch-package-5'));
    await tester.tap(_k('billing-switch-package-5'));
    await _settle(tester);
    expect(money.packages.single.active, isFalse);
  });

  testWidgets(
      'the tariff VAT rate is configurable (#542): picking a rate persists '
      'it and re-prices the band VAT shares', (tester) async {
    final workspace = FakeWorkspaceRepository.withWorkspace();
    workspace.workspaces[0] =
        workspace.workspaces[0].copyWith(vatRegime: 'vat_registered');
    final money = DemoMoney()
      ..vatRates = [
        const VatRate(
            id: 'vat-1', label: 'Standard', percent: 20, isDefault: true),
        const VatRate(id: 'vat-2', label: 'Reduced', percent: 10),
      ];
    await pumpBilling(tester, money: money, workspace: workspace);

    // Default: the workspace default rate prices the bands (band-3 fee
    // 250.00 gross -> 41.67 VAT at 20 %).
    expect(find.textContaining('(the workspace default'), findsOneWidget);
    expect(find.textContaining('incl. VAT €41.67'), findsOneWidget);

    await tester.ensureVisible(_k('billing-tariff-vat'));
    await tester.tap(_k('billing-tariff-vat'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Reduced (10%)').last);
    await tester.pumpAndSettle();

    // The pick is a draft until the page's one Save (#3072), and every band
    // share re-prices at 10 % at once (250.00 gross -> 22.73 VAT).
    expect(workspace.workspaces[0].subscriptionVatRateId, isNot('vat-2'));
    await _save(tester);
    expect(workspace.workspaces[0].subscriptionVatRateId, 'vat-2');
    expect(find.textContaining('(the tariff rate)'), findsOneWidget);
    expect(find.textContaining('incl. VAT €22.73'), findsOneWidget);
    expect(find.textContaining('incl. VAT €41.67'), findsNothing);
  });

  testWidgets(
      'one Save covers the fee bands, the levels and the tariff rate; '
      'nothing is saved before it (#3072)', (tester) async {
    final money = await pumpBilling(tester);
    expect(find.byKey(const ValueKey('billing-save-2')), findsNothing);
    await _band(tester, 2, fee: '300');
    await _open(tester, 'billing-level-25');
    await tester.tap(_k('billing-level-offered'));
    await tester.tap(_k('billing-level-apply'));
    await _settle(tester);
    expect(money.feeBands.last.feeCents, 25000, reason: 'not saved yet');
    expect(money.subscriptionLevels.enabledPresets, contains(25));

    await tester.tap(_k('billing-save'));
    await _settle(tester);
    expect(money.feeBands.last.feeCents, 30000);
    expect(money.subscriptionLevels.enabledPresets, isNot(contains(25)));
    expect(find.text('Prices saved.'), findsOneWidget);
  });

  for (final places in [true, false]) {
    testWidgets('${places ? 'with places' : 'without places'} the page ${places ? 'offers' : 'hides'} the packages of days and the price of what is used beyond the share', (tester) async {
      final money = await pumpBilling(tester, workspace: FakeWorkspaceRepository.withWorkspace(featureFlags: {WorkspaceFeature.placeBooking.dbKey: places}));
      final shown = places ? findsOneWidget : findsNothing;
      expect(_k('billing-band-0'), findsWidgets);
      expect(_k('billing-new-package'), shown);
      expect(find.text('Day packages'), places ? findsWidgets : findsNothing);
      expect(find.textContaining('15.00'), places ? findsWidgets : findsNothing, reason: 'the price of a half-day beyond the share');
      await _open(tester, 'billing-band-0');
      expect(_k('billing-band-fee'), findsOneWidget);
      expect(_k('billing-band-overage'), shown);
      await tester.enterText(_k('billing-band-fee'), '42');
      await tester.tap(_k('billing-band-apply'));
      await _settle(tester);
      await tester.tap(_k('billing-save'));
      await _settle(tester);
      expect((money.feeBands.first.feeCents, money.feeBands.first.overageFeeCents), (4200, 1500), reason: 'what is not shown stays as it was');
    });
  }

  testWidgets('without places and with one fee stored the page asks for one amount, and Save sends one band', (tester) async {
    final money = await _pumpOneFee(tester);
    final levels = money.subscriptionLevels;
    expect(find.text('Monthly fee'), findsNWidgets(2), reason: 'the name of the section and of its field');
    expect(find.text('What a member pays each month.'), findsOneWidget);
    expect(find.descendant(of: _k('billing-one-fee'), matching: find.text('40.00')), findsOneWidget);
    for (final gone in ['billing-add-band', 'billing-band-0', 'billing-new-level', 'billing-allow-custom', 'billing-section-levels']) {
      expect(_k(gone), findsNothing, reason: gone);
    }
    expect(find.textContaining('100%'), findsNothing);
    expect(tester.widget<FilledButton>(_k('billing-save')).onPressed, isNull, reason: 'nothing is changed yet');

    await tester.enterText(_k('billing-one-fee'), '42.50');
    await _save(tester);
    expect(find.descendant(of: _k('billing-one-fee'), matching: find.text('42.50')), findsOneWidget);
    final band = money.feeBands.single;
    expect((band.fromPct, band.toPct, band.feeCents, band.overageFeeCents), (0, 100, 4250, 1500));
    expect(money.subscriptionLevels, same(levels), reason: 'the levels are not shown, so nothing is sent for them');
    expect(tester.widget<FilledButton>(_k('billing-save')).onPressed, isNull, reason: 'all is saved');
  });

  testWidgets('without places and without a stored fee the page asks for one amount too', (tester) async {
    final money = await _pumpOneFee(tester, stored: false);
    await tester.enterText(_k('billing-one-fee'), '30');
    await _save(tester);
    final band = money.feeBands.single;
    expect((band.fromPct, band.toPct, band.feeCents, band.overageFeeCents), (0, 100, 3000, 0));
  });

  for (final (wrong, said) in const [
    ('', 'Enter an amount.'),
    ('abc', 'Not an amount. Use digits and one decimal separator.'),
    ('-5', 'An amount below zero is not allowed here.'),
  ]) {
    testWidgets('the one fee written as "$wrong" is said under its field and nothing is saved', (tester) async {
      final money = await _pumpOneFee(tester);
      await tester.enterText(_k('billing-one-fee'), wrong);
      await _save(tester);
      expect(find.descendant(of: _k('billing-one-fee'), matching: find.text(said)), findsOneWidget);
      expect(money.feeBands.single.feeCents, 4000);
      expect(find.text('Prices saved.'), findsNothing);

      await tester.enterText(_k('billing-one-fee'), '41');
      await _save(tester);
      expect(find.text(said), findsNothing);
      expect(money.feeBands.single.feeCents, 4100);
    });
  }

  testWidgets('without places several stored fees stay a table with its levels', (tester) async {
    await pumpBilling(tester, workspace: FakeWorkspaceRepository.withWorkspace(featureFlags: {WorkspaceFeature.placeBooking.dbKey: false}));
    expect(_k('billing-one-fee'), findsNothing);
    expect(_k('billing-band-2'), findsWidgets);
    expect(_k('billing-add-band'), findsOneWidget);
    expect(_k('billing-section-levels'), findsOneWidget);
  });

  testWidgets('with places one stored fee stays a table with its levels', (tester) async {
    await _pumpOneFee(tester, places: true);
    expect(_k('billing-one-fee'), findsNothing);
    expect(_k('billing-band-0'), findsWidgets);
    expect(_k('billing-add-band'), findsOneWidget);
    expect(_k('billing-section-levels'), findsOneWidget);
  });

  testWidgets('a refused bound in its task keeps the other changes as drafts, and saves nothing (#3072)', (tester) async {
    final money = await pumpBilling(tester);
    await _open(tester, 'billing-level-25');
    await tester.tap(_k('billing-level-offered'));
    await tester.tap(_k('billing-level-apply'));
    await _settle(tester);
    await _band(tester, 1, to: '20');
    expect(find.text('A whole number from 26 to 99.'), findsOneWidget);
    expect(money.subscriptionLevels.enabledPresets, contains(25));
    expect(money.feeBands[1].toPct, 50);
  });

  testWidgets('a clean page leaves without a question (#3072)', (tester) async {
    await pumpBilling(tester);
    final context = tester.element(find.byKey(const ValueKey('billing-save')));

    // Clean: back leaves without a question.
    unawaited(Navigator.of(context).maybePop());
    await _settle(tester);
    expect(find.byKey(const ValueKey('unsaved-changes-dialog')), findsNothing);
    expect(find.byKey(const ValueKey('billing-save')), findsNothing);
  });

  testWidgets('a dirty page asks before it is left; Keep editing stays, '
      'Discard leaves (#3072)', (tester) async {
    await pumpBilling(tester);
    await _band(tester, 2, fee: '300');
    unawaited(Navigator.of(
            tester.element(find.byKey(const ValueKey('billing-save'))))
        .maybePop());
    await _settle(tester);
    expect(
        find.byKey(const ValueKey('unsaved-changes-dialog')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('unsaved-changes-keep')));
    await _settle(tester);
    expect(find.byKey(const ValueKey('billing-save')), findsOneWidget);

    unawaited(Navigator.of(
            tester.element(find.byKey(const ValueKey('billing-save'))))
        .maybePop());
    await _settle(tester);
    await tester.tap(find.byKey(const ValueKey('unsaved-changes-discard')));
    await _settle(tester);
    expect(find.byKey(const ValueKey('billing-save')), findsNothing);
  });

  testWidgets(
      'amounts carry the workspace currency, not its code; every field keeps '
      'its label once filled (#3072)', (tester) async {
    await pumpBilling(tester);
    // "40 EUR" read as "€40" in the statement: one spelling.
    expect(find.text('€40.00'), findsOneWidget);
    expect(find.textContaining('40 EUR'), findsNothing);

    await _newPackage(tester, name: 'Ten', price: '70');
    await tester.pump();
    // Filled, the label still names the field and its currency sits beside it (the form kit's amount field).
    expect(find.widgetWithText(TextField, 'Name'), findsOneWidget);
    expect(find.widgetWithText(TextField, 'Price'), findsOneWidget);
    expect(find.descendant(of: _k('billing-package-price'), matching: find.text('EUR')), findsOneWidget);
  });

  // #3072 acceptance -- at the desktop and the phone width of the issue: one
  // Save for the page, and every text field of a task names itself.
  for (final size in const [Size(1192, 760), Size(390, 844)]) {
    testWidgets('at ${size.width.toInt()}x${size.height.toInt()} the page has '
        'one Save and every field keeps a persistent label (#3072)',
        (tester) async {
      await pumpBilling(tester, size: size);
      expect(find.byKey(const ValueKey('billing-save')), findsOneWidget);
      expect(find.widgetWithText(FilledButton, 'Save'), findsOneWidget,
          reason: 'one Save covers the fee bands, the levels and the VAT');

      final unlabelled = <String>{};
      var fields = 0;
      for (final open in const ['billing-band-0', 'billing-new-package']) {
        await _open(tester, open);
        for (final field in tester.widgetList<TextField>(find.byType(TextField))) {
          // the tables' filter is a search, named by its hint and icon, not a field of the form
          if (field.key == const ValueKey('records-filter')) continue;
          fields++;
          final label = field.decoration?.labelText ?? '';
          if (label.trim().isEmpty) unlabelled.add('${field.key ?? field.hashCode}');
        }
        await tester.tapAt(const Offset(4, 4));
        await _settle(tester);
        if (find.byType(TextField).evaluate().isNotEmpty) {
          Navigator.of(tester.element(find.byType(TextField).first)).pop();
          await _settle(tester);
        }
      }
      expect(fields, greaterThan(0));
      expect(unlabelled, isEmpty,
          reason: 'a placeholder is an example, not a label');
    });
  }
}
