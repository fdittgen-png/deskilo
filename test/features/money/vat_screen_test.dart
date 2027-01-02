// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The VAT rate editor (0072) — owner-only. A rate is a fact about the
// business, so the screen offers the country's usual ones as a starting
// point and refuses to save a set the server would reject.
import 'dart:async';

import 'package:deskilo/app/app.dart';
import 'package:deskilo/core/text/text_limits.dart';
import 'package:deskilo/l10n/app_localizations_en.dart';
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../../helpers/demo_money.dart';
import '../../helpers/mock_providers.dart';

Future<DemoMoney> pumpVat(
  WidgetTester tester, {
  DemoMoney? money,
  FakeWorkspaceRepository? workspace,
  String route = '/vat',
}) async {
  money ??= DemoMoney();
  await tester.binding.setSurfaceSize(const Size(900, 1600));
  addTearDown(() => tester.binding.setSurfaceSize(null));
  await tester.pumpWidget(
    ProviderScope(
      overrides: standardTestOverrides(money: money, workspace: workspace),
      child: const DeskiloApp(),
    ),
  );
  await tester.pumpAndSettle();
  final context = tester.element(find.byType(Scaffold).first);
  unawaited(GoRouter.of(context).push(route));
  await tester.pumpAndSettle();
  return money;
}

/// A task opening or closing: a few bounded frames, never an open-ended settle.
Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 10; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

void main() {
  testWidgets('a workspace with no rate says so — VAT is simply off',
      (tester) async {
    await pumpVat(tester);

    expect(find.byKey(const ValueKey('vat-empty')), findsOneWidget);
    expect(find.byKey(const ValueKey('vat-rate-label-0')), findsNothing);
  });

  testWidgets('without VAT the page says that the kept rates are not used, with VAT what they do', (tester) async {
    final en = AppLocalizationsEn();
    for (final regime in ['exempt', 'vat_registered']) {
      final workspace = FakeWorkspaceRepository.withWorkspace();
      workspace.workspaces[0] = workspace.workspaces[0].copyWith(vatRegime: regime);
      await pumpVat(tester, workspace: workspace);
      final charges = regime == 'vat_registered';
      expect(find.text(en.vatIntro), charges ? findsOneWidget : findsNothing);
      expect(find.text(en.vatIntroNotCharged), charges ? findsNothing : findsOneWidget);
      await tester.pumpWidget(const SizedBox.shrink());
    }
  });

  testWidgets(
      'the country\'s usual rates seed the editor, standard first and '
      'default', (tester) async {
    final money = await pumpVat(tester);

    // The test workspace is German: 19 / 7.
    await tester.tap(find.byKey(const ValueKey('vat-seed')));
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('vat-rate-percent-1')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('vat-save')));
    await tester.pumpAndSettle();

    expect(money.vatRates.map((r) => r.percent), [19, 7]);
    expect(money.vatRates.first.isDefault, isTrue,
        reason: 'the standard rate is what a subscription falls under');
    expect(money.vatRates.every((r) => r.category == 'S'), isTrue);
    expect(find.text('VAT rates saved.'), findsOneWidget);
  });

  testWidgets('a hand-typed rate is saved with its label and percentage',
      (tester) async {
    final money = await pumpVat(tester);

    await tester.tap(find.byKey(const ValueKey('vat-add-rate')));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey('vat-rate-label-0')),
      'Réduit',
    );
    // A comma is what a French or German keyboard types.
    await tester.enterText(
      find.byKey(const ValueKey('vat-rate-percent-0')),
      '5,5',
    );
    await tester.tap(find.byKey(const ValueKey('vat-save')));
    await tester.pumpAndSettle();

    expect(money.vatRates.single.label, 'Réduit');
    expect(money.vatRates.single.percent, 5.5);
    expect(money.vatRates.single.isDefault, isTrue,
        reason: 'the only rate there is cannot be anything else');
  });

  testWidgets('a rate without a name is refused before it reaches the server',
      (tester) async {
    final money = await pumpVat(tester);

    await tester.tap(find.byKey(const ValueKey('vat-add-rate')));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey('vat-rate-percent-0')),
      '20',
    );
    await tester.tap(find.byKey(const ValueKey('vat-save')));
    await tester.pumpAndSettle();

    expect(money.vatRates, isEmpty);
    // #4659 -- said under the name field of that rate, not in a passing message
    expect(
      find.descendant(of: find.byKey(const ValueKey('vat-rate-label-0')), matching: find.text('A rate needs a name.')),
      findsOneWidget,
    );
  });

  testWidgets('#4659 — a Save keeps the page: no spinner while the rates are read again, the rows stay where they were',
      (tester) async {
    final money = await pumpVat(
      tester,
      money: DemoMoney()
        ..vatRates = [
          const VatRate(id: 'vat-1', label: 'Standard', percent: 19, isDefault: true),
        ],
    );
    await tester.enterText(find.byKey(const ValueKey('vat-rate-label-0')), 'Standard rate');
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('vat-save')));
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 50));
      expect(find.byKey(const ValueKey('vat-rate-label-0')), findsOneWidget, reason: 'the page stays mounted');
      expect(find.byType(CircularProgressIndicator), findsNothing);
    }
    await _settle(tester);
    expect(money.vatRates.single.label, 'Standard rate');
    expect(tester.widget<FilledButton>(find.byKey(const ValueKey('vat-save'))).onPressed, isNull,
        reason: 'what is shown is what was saved');
  });

  testWidgets('the default can be moved, and only one rate ever holds it',
      (tester) async {
    final money = await pumpVat(
      tester,
      money: DemoMoney()
        ..vatRates = [
          const VatRate(
              id: 'vat-1', label: 'Standard', percent: 19, isDefault: true),
          const VatRate(id: 'vat-2', label: 'Reduced', percent: 7),
        ],
    );

    await tester.tap(find.byKey(const ValueKey('vat-rate-default-1')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('vat-save')));
    await tester.pumpAndSettle();

    expect(money.vatRates.where((r) => r.isDefault).map((r) => r.id),
        ['vat-2']);
  });

  testWidgets('removing a rate keeps its id out of the saved set — the '
      'server deactivates it rather than deleting it', (tester) async {
    final money = await pumpVat(
      tester,
      money: DemoMoney()
        ..vatRates = [
          const VatRate(
              id: 'vat-1', label: 'Standard', percent: 19, isDefault: true),
          const VatRate(id: 'vat-2', label: 'Reduced', percent: 7),
        ],
    );

    await tester.tap(find.byKey(const ValueKey('vat-rate-remove-1')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('vat-save')));
    await tester.pumpAndSettle();

    expect(money.vatRates.map((r) => r.id), ['vat-1']);
  });

  testWidgets('a workspace that does not charge VAT is told the rates will '
      'not show', (tester) async {
    await pumpVat(tester);

    final hint = find.byKey(const ValueKey('vat-regime-hint'));
    expect(hint, findsOneWidget);
    await tester.tap(find.descendant(of: hint, matching: find.byKey(const ValueKey('inline-banner-action'))));
    await _settle(tester);
    expect(find.byKey(const ValueKey('legal-identity-street')), findsOneWidget, reason: 'the hint leads where it says');
  });

  testWidgets('a screen reader hears which rate a row is', (tester) async {
    final semantics = tester.ensureSemantics();
    await pumpVat(tester);
    await tester.tap(find.byKey(const ValueKey('vat-seed')));
    await _settle(tester);
    await tester.enterText(find.byKey(const ValueKey('vat-rate-label-0')), 'Normal');
    await tester.enterText(find.byKey(const ValueKey('vat-rate-label-1')), '');
    await tester.pump();
    expect(find.bySemanticsLabel('VAT rate Normal'), findsOneWidget);
    expect(find.bySemanticsLabel('VAT rate 2'), findsOneWidget);
    semantics.dispose();
  });

  testWidgets('a plain member cannot reach the editor', (tester) async {
    final workspace = FakeWorkspaceRepository.withWorkspace();
    workspace.myMember =
        workspace.myMember.copyWith(isOwner: false, isAdmin: false);
    await pumpVat(tester, workspace: workspace);

    expect(find.byKey(const ValueKey('vat-save')), findsNothing);
  });

  testWidgets('the legal identity screen links to the rates and lists them',
      (tester) async {
    // #484 — the rates tile shows only under a VAT-charging regime.
    final workspace = FakeWorkspaceRepository.withWorkspace();
    workspace.workspaces[0] =
        workspace.workspaces[0].copyWith(vatRegime: 'vat_registered');
    await pumpVat(
      tester,
      money: DemoMoney()
        ..vatRates = [
          const VatRate(
              id: 'vat-1', label: 'Standard', percent: 19, isDefault: true),
        ],
      workspace: workspace,
      route: '/legal-identity',
    );

    expect(find.byKey(const ValueKey('legal-identity-vat-rates')),
        findsOneWidget);
    expect(find.textContaining('Standard'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('legal-identity-vat-rates')));
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('vat-rate-label-0')), findsOneWidget);
  });

  testWidgets('a service is taxed at a rate the owner picks', (tester) async {
    // #484 — the picker exists only under a VAT-charging regime.
    final workspace = FakeWorkspaceRepository.withWorkspace();
    workspace.workspaces[0] =
        workspace.workspaces[0].copyWith(vatRegime: 'vat_registered');
    final money = await pumpVat(
      tester,
      money: DemoMoney()
        ..vatRates = [
          const VatRate(
              id: 'vat-1', label: 'Standard', percent: 19, isDefault: true),
          const VatRate(id: 'vat-2', label: 'Reduced', percent: 7),
        ],
      workspace: workspace,
      route: '/services',
    );

    await tester.tap(find.byKey(const ValueKey('services-new')));
    await tester.pumpAndSettle();
    await tester.enterText(find.widgetWithText(TextField, 'Name'), 'Lunch');
    await tester.enterText(find.widgetWithText(TextField, 'Price'), '12.00');
    await tester.tap(find.byKey(const ValueKey('vat-rate-field')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Reduced (7%)').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();

    final service = money.services.last;
    expect(service.name, 'Lunch');
    expect(service.priceCents, 1200,
        reason: 'the price is still what the member pays — VAT is inside it');
    expect(service.vatRateId, 'vat-2');
  });

  testWidgets('with no rate configured the service sheet shows no VAT field '
      'at all', (tester) async {
    await pumpVat(tester, route: '/services');

    await tester.tap(find.byKey(const ValueKey('services-new')));
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('vat-rate-field')), findsNothing);
  });

  testWidgets('a workspace that declared NO VAT regime never sees the '
      'service VAT picker — even with leftover rates (#484)',
      (tester) async {
    await pumpVat(
      tester,
      money: DemoMoney()
        ..vatRates = [
          const VatRate(
              id: 'vat-1', label: 'Standard', percent: 19, isDefault: true),
        ],
      route: '/services',
    );

    await tester.tap(find.byKey(const ValueKey('services-new')));
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('vat-rate-field')), findsNothing);
  });

  testWidgets(
      'vatManagement feature off (#544): /vat bounces to /money, the '
      'rates tile disappears, and rate pickers hide everywhere',
      (tester) async {
    final workspace = FakeWorkspaceRepository.withWorkspace(
      featureFlags: const {'vatManagement': false},
    );
    workspace.workspaces[0] =
        workspace.workspaces[0].copyWith(vatRegime: 'vat_registered');
    final money = DemoMoney()
      ..vatRates = [
        const VatRate(
            id: 'vat-1', label: 'Standard', percent: 19, isDefault: true),
      ];
    await pumpVat(tester, money: money, workspace: workspace);

    // The route bounced: no rates editor on screen.
    expect(find.byKey(const ValueKey('vat-rate-label-0')), findsNothing);
    expect(find.byKey(const ValueKey('vat-save')), findsNothing);

    // The legal identity screen keeps its identity fields but loses the
    // rates entry — the regime still charges, only the CONFIG is gone.
    final context = tester.element(find.byType(Scaffold).first);
    unawaited(GoRouter.of(context).push('/legal-identity'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('legal-identity-vat-id')),
        findsOneWidget);
    expect(find.byKey(const ValueKey('legal-identity-vat-rates')),
        findsNothing);
  });

  testWidgets(
      '#985 — a change by law adds a dated successor, closes the old '
      'version, keeps the family link and moves the default', (tester) async {
    final workspace = FakeWorkspaceRepository.withWorkspace(
      featureFlags: const {'vatRateHistory': true},
    );
    workspace.workspaces[0] =
        workspace.workspaces[0].copyWith(vatRegime: 'vat_registered');
    final money = DemoMoney()
      ..vatRates = [
        const VatRate(
            id: 'vat-1', label: 'Standard 20 %', percent: 20, isDefault: true),
        const VatRate(id: 'vat-2', label: 'Réduit 5,5 %', percent: 5.5),
      ];
    await pumpVat(tester, money: money, workspace: workspace);

    expect(find.byKey(const ValueKey('vat-rate-law-0')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('vat-rate-law-0')));
    await tester.pumpAndSettle();
    final dateText = find.descendant(of: find.byKey(const ValueKey('vat-law-date')), matching: find.byType(EditableText));
    // #4659 -- a day before the rate started is said under the day, and the task keeps both values
    await tester.enterText(find.byKey(const ValueKey('vat-law-percent')), '21');
    await tester.enterText(dateText, '1/1/1900');
    await tester.tap(find.byKey(const ValueKey('vat-law-confirm')));
    await _settle(tester);
    expect(find.byKey(const ValueKey('vat-law-confirm')), findsOneWidget, reason: 'the task stays open');
    expect(find.textContaining('A day after'), findsOneWidget);
    expect(find.text('21'), findsOneWidget);
    // a rate that is no percentage is said under the rate
    await tester.enterText(find.byKey(const ValueKey('vat-law-percent')), '120');
    await tester.enterText(dateText, '10/1/2026');
    await tester.tap(find.byKey(const ValueKey('vat-law-confirm')));
    await _settle(tester);
    expect(find.text('A percentage between 0 and 99.99.'), findsOneWidget);
    await tester.enterText(find.byKey(const ValueKey('vat-law-percent')), '21');
    await tester.tap(find.byKey(const ValueKey('vat-law-confirm')));
    await _settle(tester);
    expect(find.byKey(const ValueKey('vat-law-confirm')), findsNothing);

    // A third row, dated, and the windows printed.
    expect(find.byKey(const ValueKey('vat-rate-label-2')), findsOneWidget);
    expect(find.byKey(const ValueKey('vat-rate-validity-0')), findsOneWidget);
    expect(find.byKey(const ValueKey('vat-rate-validity-2')), findsOneWidget);
    expect(find.textContaining('until Oct 1, 2026'), findsOneWidget);
    expect(find.textContaining('since Oct 1, 2026'), findsOneWidget);

    await tester.ensureVisible(find.byKey(const ValueKey('vat-save')));
    await tester.tap(find.byKey(const ValueKey('vat-save')));
    await tester.pumpAndSettle();

    final saved = money.vatRates;
    expect(saved, hasLength(3));
    final old = saved.firstWhere((r) => r.id == 'vat-1');
    final successor = saved.firstWhere((r) => r.supersedesId == 'vat-1');
    expect(old.validTo, '2026-10-01');
    expect(old.isDefault, isFalse);
    expect(successor.percent, 21);
    expect(successor.label, 'Standard 21%');
    expect(successor.validFrom, '2026-10-01');
    expect(successor.isDefault, isTrue);
    expect(successor.groupKey, old.groupKey);
    // The family resolves either way.
    expect(vatPercentAt(saved, 'vat-1', DateTime(2026, 10, 15)), 21);
    expect(vatPercentAt(saved, successor.id, DateTime(2026, 9, 15)), 20);
  });

  testWidgets('#985 — without the flag the rows carry no change-by-law action',
      (tester) async {
    final workspace = FakeWorkspaceRepository.withWorkspace();
    workspace.workspaces[0] =
        workspace.workspaces[0].copyWith(vatRegime: 'vat_registered');
    final money = DemoMoney()
      ..vatRates = [
        const VatRate(
            id: 'vat-1', label: 'Standard 20 %', percent: 20, isDefault: true),
      ];
    await pumpVat(tester, money: money, workspace: workspace);
    expect(find.byKey(const ValueKey('vat-rate-law-0')), findsNothing);
  });

  testWidgets('a rate label stops at the width the rates table stores, so '
      'the save is never refused for its length', (tester) async {
    final money = await pumpVat(tester);

    await tester.tap(find.byKey(const ValueKey('vat-add-rate')));
    await tester.pump();
    await tester.enterText(
      find.byKey(const ValueKey('vat-rate-label-0')),
      'R' * (TextLimits.vatRateLabel + 1),
    );
    await tester.enterText(
      find.byKey(const ValueKey('vat-rate-percent-0')),
      '20',
    );
    await tester.tap(find.byKey(const ValueKey('vat-save')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(TextLimits.vatRateLabel, 40, reason: 'vat_rates.label between 1 and 40 (0072)');
    expect(money.vatRates.single.label, 'R' * TextLimits.vatRateLabel);
  });

  testWidgets('a rate is one line where the room holds it; on a phone its '
      'name has a line of its own, uncut, and what was typed stays', (
    tester,
  ) async {
    await pumpVat(tester);
    await tester.tap(find.byKey(const ValueKey('vat-seed')));
    await tester.pump();
    final label = find.byKey(const ValueKey('vat-rate-label-0'));
    final percent = find.byKey(const ValueKey('vat-rate-percent-0'));
    await tester.enterText(label, 'Standard rate, typed');

    await tester.binding.setSurfaceSize(const Size(1440, 900));
    await tester.pump();
    expect(tester.takeException(), isNull);
    expect(
      tester.getRect(label).center.dy,
      moreOrLessEquals(tester.getRect(percent).center.dy, epsilon: 2),
      reason: 'one line at the desk',
    );
    expect(tester.getRect(label).right, lessThan(tester.getRect(percent).left));

    await tester.binding.setSurfaceSize(const Size(390, 900));
    await tester.pump();
    expect(tester.takeException(), isNull);
    expect(
      tester.getRect(label).bottom,
      lessThanOrEqualTo(tester.getRect(percent).top),
      reason: 'the name above the rate on a phone',
    );
    // The name takes the card's width: the page's gutters and the card's
    // padding are all it gives up.
    expect(tester.getRect(label).width, greaterThan(300));
    expect(find.text('Standard rate, typed'), findsOneWidget);
    // The remove button is still there to press.
    await tester.ensureVisible(find.byKey(const ValueKey('vat-rate-remove-1')));
    await tester.tap(find.byKey(const ValueKey('vat-rate-remove-1')));
    await tester.pump();
    expect(find.byKey(const ValueKey('vat-rate-label-1')), findsNothing);
    expect(find.text('Standard rate, typed'), findsOneWidget);
  });
}
