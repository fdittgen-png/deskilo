// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Fee bands edit as one ordered, gap-free set: boundaries stay increasing,
// adding splits a band, removing merges it (#194).
import 'dart:async';

import 'package:deskilo/app/app.dart';
import 'package:deskilo/features/money/providers/money_providers.dart' show allPackagesProvider, feeBandsProvider, subscriptionLevelsProvider;
import 'package:deskilo/features/workspace/domain/member.dart';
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
      expect(tester.getRect(find.byKey(const ValueKey('billing-save'))).bottom, lessThanOrEqualTo(1000));
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('fee bands render ordered with boundaries and prices',
      (tester) async {
    await pumpBilling(tester);

    // Boundaries of the three seeded bands: (0,25], (25,50], (50,100].
    expect(find.text('from 0%'), findsOneWidget);
    expect(find.text('from 25%'), findsOneWidget);
    expect(find.text('from 50%'), findsOneWidget);
    expect(find.widgetWithText(TextField, '25'), findsOneWidget);
    expect(find.widgetWithText(TextField, '100'), findsOneWidget);
    // Fees in major units: 150 and 250; overage 15 and 8.
    expect(find.widgetWithText(TextField, '150'), findsOneWidget);
    expect(find.widgetWithText(TextField, '250'), findsOneWidget);
    expect(find.widgetWithText(TextField, '15'), findsOneWidget);
    expect(find.widgetWithText(TextField, '8'), findsOneWidget);
  });

  testWidgets('editing a fee persists the whole band set via the RPC shape',
      (tester) async {
    final money = await pumpBilling(tester);

    await tester.enterText(
      find.widgetWithText(TextField, '250'),
      '300',
    );
    await tester.pump(); // #4646 -- Save is offered once the edit is drawn
    await tester.tap(find.text('Save').first);
    await tester.pumpAndSettle();

    expect(money.feeBands, hasLength(3));
    expect(money.feeBands.last.fromPct, 50);
    expect(money.feeBands.last.toPct, 100);
    expect(money.feeBands.last.feeCents, 30000);
    expect(find.text('Prices saved.'), findsOneWidget);
  });

  testWidgets('a non-increasing boundary blocks the save', (tester) async {
    final money = await pumpBilling(tester);
    final before = List.of(money.feeBands);

    // Second band's upper boundary below the first band's 25.
    await tester.enterText(find.widgetWithText(TextField, '50'), '20');
    await tester.pump(); // #4646 -- Save is offered once the edit is drawn
    await tester.tap(find.text('Save').first);
    await tester.pumpAndSettle();

    expect(
      find.text('Bands must increase and end at 100%.'),
      findsOneWidget,
    );
    expect(money.feeBands, before);
  });

  // #4651 -- a band's mistake stands under its own field, and goes when it is corrected
  testWidgets('a band mistake is said under its own field, and goes when corrected', (tester) async {
    await pumpBilling(tester);
    await tester.enterText(find.byKey(const ValueKey('billing-band-fee-0')), 'abc');
    await tester.pump(); // #4646 -- Save is offered once the edit is drawn
    await tester.tap(find.byKey(const ValueKey('billing-save')));
    await _settle(tester);
    final fee = find.byKey(const ValueKey('billing-band-fee-0'));
    expect(find.descendant(of: fee, matching: find.text('A number, please.')), findsOneWidget);
    expect(find.text('A number, please.'), findsOneWidget, reason: 'under that field only');
    await tester.enterText(fee, '12');
    await tester.pump();
    expect(find.text('A number, please.'), findsNothing);
  });

  // #4651 -- a read of the business again keeps the editor: what is typed stays
  testWidgets('a reload while editing keeps what is typed', (tester) async {
    await pumpBilling(tester);
    await tester.enterText(find.byKey(const ValueKey('billing-level-value')), '42');
    ProviderScope.containerOf(tester.element(find.byKey(const ValueKey('billing-save'))))
      ..invalidate(feeBandsProvider)
      ..invalidate(subscriptionLevelsProvider)
      ..invalidate(allPackagesProvider);
    await tester.pump();
    await _settle(tester);
    expect(find.descendant(of: find.byKey(const ValueKey('billing-level-value')), matching: find.text('42')), findsOneWidget);
  });

  testWidgets('adding a band splits the last one; removing merges it back',
      (tester) async {
    final money = await pumpBilling(tester);

    await tester.tap(find.text('Add band'));
    await tester.pumpAndSettle();
    // Midpoint of (50,100] is 75.
    expect(find.text('from 75%'), findsOneWidget);

    await tester.pump(); // #4646 -- Save is offered once the edit is drawn
    await tester.tap(find.text('Save').first);
    await tester.pumpAndSettle();
    expect(money.feeBands, hasLength(4));
    expect(money.feeBands[2].toPct, 75);

    // Removing (50,75] takes ITS lower boundary 50: the range merges
    // into the previous band, (25,50] → (25,75].
    await tester.tap(find.byIcon(Icons.remove_circle_outline).at(2));
    await tester.pumpAndSettle();
    // #4644 -- on a phone the first Save's snackbar stands over the page's action bar until it goes
    for (var i = 0; i < 5; i++) {
      await tester.pump(const Duration(seconds: 1));
    }
    await tester.tap(find.text('Save').first);
    await tester.pumpAndSettle();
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

    // Row 2 is (25,50] — its remove button deletes boundary 25, not 50.
    await tester.tap(find.byIcon(Icons.remove_circle_outline).at(1));
    await tester.pumpAndSettle();

    expect(find.text('from 0%'), findsOneWidget);
    expect(find.text('from 50%'), findsOneWidget);
    expect(find.text('from 25%'), findsNothing);
    // The first band's upper bound extended to the removed row's 50,
    // keeping ITS prices (overage 15); the removed band's fee 150 and
    // overage 8 vanish with the row.
    expect(find.widgetWithText(TextField, '50'), findsOneWidget);
    expect(find.widgetWithText(TextField, '25'), findsNothing);
    expect(find.widgetWithText(TextField, '15'), findsOneWidget);
    expect(find.widgetWithText(TextField, '150'), findsNothing);
    expect(find.widgetWithText(TextField, '8'), findsNothing);

    await tester.pump(); // #4646 -- Save is offered once the edit is drawn
    await tester.tap(find.text('Save').first);
    await tester.pumpAndSettle();
    expect(money.feeBands, hasLength(2));
    expect(money.feeBands.first.fromPct, 0);
    expect(money.feeBands.first.toPct, 50);
    expect(money.feeBands.first.feeCents, 0);
    expect(money.feeBands.first.overageFeeCents, 1500);
  });

  testWidgets(
      "editing a boundary refreshes the next row's from-label (#194)",
      (tester) async {
    await pumpBilling(tester);

    // Raise the first band's upper boundary 25 → 30: the second row's
    // derived lower boundary must follow immediately, before any save.
    await tester.enterText(find.widgetWithText(TextField, '25'), '30');
    await tester.pump();

    expect(find.text('from 30%'), findsOneWidget);
    expect(find.text('from 25%'), findsNothing);
    expect(find.text('from 0%'), findsOneWidget);
    expect(find.text('from 50%'), findsOneWidget);
  });

  testWidgets('removing the first band deletes exactly that range (#194)',
      (tester) async {
    final money = await pumpBilling(tester);

    await tester.tap(find.byIcon(Icons.remove_circle_outline).first);
    await tester.pumpAndSettle();

    // (0,25] is gone; the former second band now starts at 0.
    expect(find.text('from 0%'), findsOneWidget);
    expect(find.text('from 50%'), findsOneWidget);
    expect(find.text('from 25%'), findsNothing);
    expect(find.widgetWithText(TextField, '25'), findsNothing);
    // The survivors keep their own prices; the removed band's overage 15
    // vanishes with it.
    expect(find.widgetWithText(TextField, '150'), findsOneWidget);
    expect(find.widgetWithText(TextField, '250'), findsOneWidget);
    expect(find.widgetWithText(TextField, '15'), findsNothing);

    await tester.pump(); // #4646 -- Save is offered once the edit is drawn
    await tester.tap(find.text('Save').first);
    await tester.pumpAndSettle();
    expect(money.feeBands, hasLength(2));
    expect(money.feeBands.first.fromPct, 0);
    expect(money.feeBands.first.toPct, 50);
    expect(money.feeBands.first.feeCents, 15000);
  });

  // The #194 middle-band test pinned forward-merging (the deleted row's
  // UPPER boundary vanished, its 'from' label survived) — exactly the
  // behavior reported as wrong; the merge-into-previous test above is
  // its replacement.

  testWidgets('the last band row shows no remove button (#194)',
      (tester) async {
    await pumpBilling(tester);

    // Three bands, but only the two non-last rows are removable — the
    // last one has no minus icon at all instead of a disabled one.
    expect(find.byIcon(Icons.remove_circle_outline), findsNWidgets(2));
  });

  testWidgets(
      'level toggles, an added level and allow-custom persist (#128)',
      (tester) async {
    final money = await pumpBilling(tester);

    await tester.tap(find.text('75%')); // disable the 75 preset
    await tester.enterText(
      find.widgetWithText(TextField, 'Level (1–100)'),
      '60',
    );
    await tester.tap(find.byIcon(Icons.add).last);
    await tester.pumpAndSettle();
    expect(find.text('60%'), findsOneWidget);

    await tester.tap(find.text('Allow negotiated custom value'));
    await tester.tap(find.text('Save').last);
    await tester.pumpAndSettle();

    expect(money.subscriptionLevels.enabledPresets, [25, 50, 100]);
    expect(money.subscriptionLevels.extraLevels, [60]);
    expect(money.subscriptionLevels.allowCustom, isTrue);
    expect(money.subscriptionLevels.offeredLevels, [25, 50, 60, 100]);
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

  testWidgets('the packages editor lists the seeded pack and adds a new one '
      '(0042)', (tester) async {
    final money = await pumpBilling(tester);

    // The default fake seeds one 5-day pack at €40.
    expect(find.text('5-day pack'), findsOneWidget);
    expect(find.text('5 days · €40.00'), findsOneWidget);

    await tester.enterText(
      find.widgetWithText(TextField, 'Name'),
      '10-day pack',
    );
    await tester.enterText(find.widgetWithText(TextField, 'Days'), '10');
    await tester.enterText(find.widgetWithText(TextField, 'Price'), '70');
    await tester.tap(find.byTooltip('Add package'));
    await tester.pumpAndSettle();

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
    await tester.enterText(find.byKey(const ValueKey('billing-package-days')), 'x');
    await tester.enterText(find.widgetWithText(TextField, 'Price'), 'abc');
    await tester.tap(find.byTooltip('Add package'));
    await _settle(tester);
    expect(find.text('Give it a name.'), findsOneWidget);
    expect(find.text('A whole number of days, at least 1.'), findsOneWidget);
    expect(find.text('A number, please.'), findsOneWidget);
    expect(money.packages, hasLength(1));
  });

  testWidgets('two quick presses of Add package add one package', (tester) async {
    final money = await pumpBilling(tester);
    await tester.enterText(find.byKey(const ValueKey('billing-package-name')), '10-day pack');
    await tester.enterText(find.byKey(const ValueKey('billing-package-days')), '10');
    await tester.enterText(find.widgetWithText(TextField, 'Price'), '70');
    await tester.tap(find.byTooltip('Add package'));
    await tester.tap(find.byTooltip('Add package'), warnIfMissed: false);
    await _settle(tester);
    expect(money.packages, hasLength(2));
  });

  // #4650 -- a level outside 1 to 100 is said under its field
  testWidgets('a level outside 1 to 100 says so', (tester) async {
    await pumpBilling(tester);
    await tester.enterText(find.byKey(const ValueKey('billing-level-value')), '250');
    await tester.tap(find.byKey(const ValueKey('billing-add-level')));
    await tester.pump();
    expect(find.text('A percentage from 1 to 100.'), findsOneWidget);
  });

  // #4650 -- a package is corrected; a purchase keeps what it was bought at
  testWidgets('a package is corrected in its sheet', (tester) async {
    final money = await pumpBilling(tester);
    await tester.tap(find.text('5-day pack'));
    await _settle(tester);
    await tester.enterText(find.byKey(const ValueKey('billing-package-edit-name')), '6-day pack');
    await tester.enterText(find.byKey(const ValueKey('billing-package-edit-days')), '6');
    await tester.tap(find.byKey(const ValueKey('billing-package-edit-save')));
    await _settle(tester);
    expect([money.packages.single.name, money.packages.single.days], ['6-day pack', 6]);
    expect(find.text('6-day pack'), findsOneWidget);
  });

  testWidgets('a switched-off package is shown only when asked for', (tester) async {
    await pumpBilling(tester);
    await tester.tap(find.byKey(const ValueKey('billing-switch-package-5')));
    await _settle(tester);
    expect(find.text('5-day pack'), findsNothing, reason: 'switched off, it leaves the list');
    await tester.tap(find.byKey(const ValueKey('billing-packages-show-off')));
    await _settle(tester);
    expect(find.text('5-day pack'), findsOneWidget);
  });

  testWidgets('toggling a package off deactivates it (0042)', (tester) async {
    final money = await pumpBilling(tester);

    expect(money.packages.single.active, isTrue);
    await tester.tap(find.byType(Switch).last);
    await tester.pumpAndSettle();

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
    // 250.00 gross → 41.67 VAT at 20 %).
    expect(find.textContaining('(the workspace default'), findsOneWidget);
    expect(find.textContaining('incl. VAT €41.67'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('billing-tariff-vat')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Reduced (10%)').last);
    await tester.pumpAndSettle();

    // The pick is a draft until the page's one Save (#3072), and every band
    // share re-prices at 10 % at once (250.00 gross → 22.73 VAT).
    expect(workspace.workspaces[0].subscriptionVatRateId, isNot('vat-2'));
    await tester.tap(find.byKey(const ValueKey('billing-save')));
    await _settle(tester);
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
    await tester.enterText(find.widgetWithText(TextField, '250'), '300');
    await tester.tap(find.byKey(const ValueKey('billing-percent-value-25')));
    await tester.pump();
    expect(money.feeBands.last.feeCents, 25000, reason: 'not saved yet');
    expect(money.subscriptionLevels.enabledPresets, contains(25));

    await tester.tap(find.byKey(const ValueKey('billing-save')));
    await _settle(tester);

    expect(money.feeBands.last.feeCents, 30000);
    expect(money.subscriptionLevels.enabledPresets, isNot(contains(25)));
    expect(find.text('Prices saved.'), findsOneWidget);
  });

  testWidgets(
      'a refused band set keeps every typed value and saves none of the '
      'page (#3072)', (tester) async {
    final money = await pumpBilling(tester);

    await tester.tap(find.byKey(const ValueKey('billing-percent-value-25')));
    await tester.enterText(find.widgetWithText(TextField, '50'), '20');
    await tester.pump(); // #4646 -- Save is offered once the edit is drawn
    await tester.tap(find.byKey(const ValueKey('billing-save')));
    await _settle(tester);

    expect(find.text('Bands must increase and end at 100%.'), findsOneWidget);
    expect(find.widgetWithText(TextField, '20'), findsOneWidget);
    expect(money.subscriptionLevels.enabledPresets, contains(25));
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
    await tester.enterText(find.widgetWithText(TextField, '250'), '300');
    await tester.pump();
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

    // "5 days · 40 EUR" read as "€40" in the statement: one spelling.
    expect(find.text('5 days · €40.00'), findsOneWidget);
    expect(find.text('5 days · 40 EUR'), findsNothing);

    await tester.enterText(find.widgetWithText(TextField, 'Name'), 'Ten');
    await tester.enterText(find.widgetWithText(TextField, 'Price'), '70');
    await tester.pump();
    // Filled, the label still names the field and the unit sits beside it.
    expect(find.widgetWithText(TextField, 'Name'), findsOneWidget);
    expect(find.widgetWithText(TextField, 'Price'), findsOneWidget);
    expect(find.text('€'), findsWidgets);
  });

  // #3072 acceptance — at the desktop and the phone width of the issue: one
  // Save for the page, and every text field names itself, wherever the
  // page is scrolled to.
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
      for (var step = 0; step < 10; step++) {
        for (final field in tester.widgetList<TextField>(find.byType(TextField))) {
          fields++;
          final label = field.decoration?.labelText ?? '';
          if (label.trim().isEmpty) unlabelled.add('${field.key ?? field.hashCode}');
        }
        await tester.drag(find.byType(Scrollable).first, const Offset(0, -300));
        await tester.pump();
      }
      expect(fields, greaterThan(0));
      expect(unlabelled, isEmpty,
          reason: 'a placeholder is an example, not a label');
    });
  }
}
