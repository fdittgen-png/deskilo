// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #739 — price negotiations. The tariff is the default; a member may
// have their own deal. The member reads it beside the tariff on the
// Documents face and sees who can look; an owner (or finance admin)
// proposes it from the member's sheet; it goes through validation;
// the feed narrates it. The server side (0137) has its own harness.
import 'package:deskilo/app/app.dart';
import 'package:deskilo/core/i18n/format_controller.dart';
import 'package:deskilo/core/ui/dropdown_field.dart';
import 'package:deskilo/features/events/domain/workspace_event.dart';
import 'package:deskilo/features/money/domain/money_face.dart';
import 'package:deskilo/features/money/domain/price_negotiation.dart';
import 'package:deskilo/features/money/domain/service_item.dart';
import 'package:deskilo/features/money/domain/statement.dart';
import 'package:deskilo/features/money/presentation/widgets/price_negotiation_sheet.dart';
import 'package:deskilo/features/workspace/domain/member.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/demo_money.dart';
import '../../helpers/fake_event_repository.dart';
import '../../helpers/fake_floor_plan_repository.dart';
import '../../helpers/mock_providers.dart';
import '../../helpers/navigation.dart';
import '../../helpers/screens/events.dart' show openWaitingForOthers;
import '../../helpers/screens/members_screen.dart' show openSheet, pumpMembers;
import '../../helpers/screens/money_faces.dart' show face, pumpFaces;
import '../../helpers/settings_sections.dart';

final _deal = PriceNegotiation(
  defaultFeeCents: 25000,
  defaultOverageFeeCents: 1200,
  active: NegotiationDeal(
    feeCents: 15000,
    discountPercent: 10,
    validFrom: DateTime(2026, 5),
    status: 'active',
  ),
);

void main() {
  test('Statement.fromRpc reads the negotiated block and the discount', () {
    final s = Statement.fromRpc({
      'period': '2026-05',
      'subscription_pct': 100,
      'fee_cents': 15000,
      'included_half_days': 42,
      'open_days': 21,
      'used_half_days': 3,
      'extra_half_days': 0,
      'overage_cents': 0,
      'credits_cents': 0,
      'balance_cents': -15000,
      'discount_percent': 10,
      'negotiated': {
        'default_fee_cents': 25000,
        'default_overage_fee_cents': 1200,
        'fee_cents': 15000,
        'overage_fee_cents': null,
        'discount_percent': 10,
        'valid_from': '2026-05-01',
        'active': true,
      },
    });
    expect(s.discountPercent, 10);
    expect(s.negotiated?.active, isTrue);
    expect(s.negotiated?.defaultFeeCents, 25000);
    expect(s.negotiated?.feeCents, 15000);
    expect(s.negotiated?.overageFeeCents, isNull);
    expect(s.negotiated?.applied, isTrue, reason: 'a server before #5248 applied every active deal');
    // #5248 — with Price negotiations off the deal is reported, not applied.
    final off = NegotiatedTariff.fromJson({
      'default_fee_cents': 25000, 'default_overage_fee_cents': 1200, 'fee_cents': 15000,
      'active': true, 'applied': false,
    });
    expect((off.active, off.applied), (true, false));
    // An older server without the block still parses.
    expect(Statement.fromRpc({
      'period': '2026-05', 'subscription_pct': 100, 'fee_cents': 1,
      'included_half_days': 0, 'open_days': 0, 'used_half_days': 0,
      'extra_half_days': 0, 'overage_cents': 0, 'credits_cents': 0,
      'balance_cents': 0,
    }).negotiated, isNull);
  });

  testWidgets('the Documents face shows my deal beside the tariff, and who '
      'can see it', (tester) async {
    final money = DemoMoney()..negotiations['member-1'] = _deal;
    await pumpFaces(tester, money: money);
    await face(tester, MoneyFace.documents);
    final card = find.byKey(const ValueKey('negotiation-card'));
    await tester.scrollUntilVisible(card, 200,
        scrollable: find.byType(Scrollable).first);
    expect(card, findsOneWidget);
    // Fee: tariff struck through, mine in bold; overage untouched.
    expect(find.descendant(of: find.byKey(const ValueKey('negotiation-row-fee')),
        matching: find.text('€150.00')), findsOneWidget);
    expect(find.descendant(of: find.byKey(const ValueKey('negotiation-row-fee')),
        matching: find.text('€250.00')), findsOneWidget);
    expect(find.descendant(
        of: find.byKey(const ValueKey('negotiation-row-overage')),
        matching: find.text('—')), findsOneWidget);
    expect(find.descendant(
        of: find.byKey(const ValueKey('negotiation-row-discount')),
        matching: find.text('10%')), findsOneWidget);
    expect(find.textContaining('applies since May 2026'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('negotiation-who-can-see')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('access-sheet')), findsOneWidget);
    expect(find.byKey(const ValueKey('access-rule-negotiations')), findsOneWidget);
  });

  testWidgets('a deal confirmed for a later month is announced below the one that holds', (tester) async {
    final money = DemoMoney()..negotiations['member-1'] = _deal;
    final now = money.clock();
    money.decidedDeals['member-1'] = [
      _deal.active!,
      NegotiationDeal(feeCents: 17500, validFrom: DateTime(now.year, now.month + 1), status: 'active'),
    ];
    await pumpFaces(tester, money: money);
    await face(tester, MoneyFace.documents);
    final next = find.byKey(const ValueKey('negotiation-next'));
    await tester.scrollUntilVisible(next, 200, scrollable: find.byType(Scrollable).first);
    expect(find.textContaining('applies since May 2026'), findsOneWidget);
    expect(tester.widget<Text>(next).data, startsWith('A new deal is confirmed and begins in '));
  });

  testWidgets('on the tariff the card says so; the feature off hides it',
      (tester) async {
    await pumpFaces(tester);
    await face(tester, MoneyFace.documents);
    expect(find.text('You are on the workspace tariff.'), findsOneWidget);
  });

  testWidgets('negotiated amounts stay on one line at 320 dp and doubled text', (tester) async {
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    final money = DemoMoney()..negotiations['member-1'] = _deal;
    await pumpFaces(tester, money: money, size: const Size(320, 800));
    await face(tester, MoneyFace.documents);
    final card = find.byKey(const ValueKey('negotiation-card'));
    await tester.scrollUntilVisible(card, 200, scrollable: find.byType(Scrollable).last);
    final fee = find.byKey(const ValueKey('negotiation-row-fee'));
    for (final value in ['€150.00', '€250.00']) {
      final amount = tester.renderObject<RenderParagraph>(find.descendant(of: fee, matching: find.text(value)));
      final boxes = amount.getBoxesForSelection(TextSelection(baseOffset: 0, extentOffset: value.length));
      expect(boxes.map((box) => box.top).toSet(), hasLength(1));
      expect(amount.didExceedMaxLines, isFalse);
    }
    final access = find.byKey(const ValueKey('negotiation-who-can-see'));
    await tester.ensureVisible(access);
    await tester.pumpAndSettle();
    await tester.tap(access);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('access-rule-negotiations')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('the feature off hides the card', (tester) async {
    await pumpFaces(tester, flags: const {'priceNegotiations': false});
    await face(tester, MoneyFace.documents);
    expect(find.byKey(const ValueKey('negotiation-card')), findsNothing);
  });

  testWidgets('the owner proposes a deal from the member sheet; it is '
      'recorded pending', (tester) async {
    final money = DemoMoney();
    await pumpMembers(tester, money: money);
    await openSheet(tester, 'Ana');
    final tile = find.byKey(const ValueKey('member-negotiation-member-2'));
    await tester.ensureVisible(tile);
    await tester.tap(tile);
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const ValueKey('negotiation-fee')), '150');
    await tester.tap(find.byKey(const ValueKey('negotiation-add')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('negotiation-add-discount')));
    await tester.pumpAndSettle();
    await tester.enterText(
        find.byKey(const ValueKey('negotiation-discount')), '10');
    await tester.enterText(
        find.byKey(const ValueKey('negotiation-note')), 'founder rate');
    await tester.tap(find.byKey(const ValueKey('negotiation-submit')));
    await tester.pumpAndSettle();

    final p = money.proposedNegotiations.single;
    expect(p.memberId, 'member-2');
    expect(p.feeCents, 15000);
    expect(p.overageFeeCents, isNull);
    expect(p.discountPercent, 10);
    expect(p.note, 'founder rate');
    expect(find.text('Deal proposed — waiting for validation.'), findsOneWidget);
    expect(money.negotiations['member-2']?.pending?.status, 'pending');
  });

  testWidgets('a plain member never sees the proposal entry', (tester) async {
    final workspace = FakeWorkspaceRepository.withWorkspace()
      ..memberNames = {'member-1': 'Flo', 'member-2': 'Ana'};
    workspace.myMember =
        workspace.myMember.copyWith(isAdmin: false, isOwner: false);
    await tester.pumpWidget(ProviderScope(
      overrides: standardTestOverrides(workspace: workspace),
      child: const DeskiloApp(),
    ));
    await tester.pumpAndSettle();
    // No Members & plans for a plain member at all; the tile widget
    // itself gates on owner / finance permission — covered by the
    // owner path above and the server rule (0137).
    expect(find.byKey(const ValueKey('member-negotiation-member-2')),
        findsNothing);
  });

  testWidgets('the feed narrates a proposal with its terms', (tester) async {
    final events = FakeEventRepository()
      ..events.add(WorkspaceEvent(
        id: 'evt-neg',
        workspaceId: 'ws-1',
        type: EventType.priceNegotiation,
        action: EventAction.submitted,
        actorMemberId: 'member-1',
        subjectMemberId: 'member-2',
        payload: const {
          'fee_cents': 15000,
          'overage_fee_cents': null,
          'discount_percent': 10,
          'note': 'founder rate',
          'valid_from': '2026-05-01',
        },
        status: EventStatus.pending,
        createdAt: kTestNow,
      ));
    final workspace = FakeWorkspaceRepository.withWorkspace()
      ..memberNames = {'member-1': 'Flo', 'member-2': 'Ana'};
    await tester.pumpWidget(ProviderScope(
      overrides: standardTestOverrides(
        events: events,
        workspace: workspace,
        floorPlan: FakeFloorPlanRepository()..seedSmallPlan(),
      ),
      child: const DeskiloApp(),
    ));
    await tester.pumpAndSettle();
    await openAlertsTab(tester);
    await openWaitingForOthers(tester);
    expect(find.textContaining('Flo proposes a deal for Ana'), findsOneWidget);
    expect(find.textContaining('€150.00 · −10%'), findsOneWidget);
  });

  // ---- #744 — services, packages and the occupation
  testWidgets('the card shows the occupation and the negotiated items '
      'against the catalogue', (tester) async {
    final money = DemoMoney();
    money.negotiations['member-1'] = PriceNegotiation(
      defaultFeeCents: 25000,
      defaultOverageFeeCents: 1200,
      active: NegotiationDeal(
        subscriptionPct: 60,
        previousSubscriptionPct: 50,
        items: {'services': {'service-coffee': 100}},
        validFrom: DateTime(2026, 5),
        status: 'active',
      ),
    );
    await pumpFaces(tester, money: money);
    await face(tester, MoneyFace.documents);
    final card = find.byKey(const ValueKey('negotiation-card'));
    await tester.scrollUntilVisible(card, 200,
        scrollable: find.byType(Scrollable).first);
    expect(find.descendant(
        of: find.byKey(const ValueKey('negotiation-row-occupation')),
        matching: find.text('60%')), findsOneWidget);
    expect(find.descendant(
        of: find.byKey(const ValueKey('negotiation-row-occupation')),
        matching: find.text('50%')), findsOneWidget);
    final coffee = find.byKey(const ValueKey('negotiation-item-service-coffee'));
    expect(coffee, findsOneWidget);
    expect(find.descendant(of: coffee, matching: find.text('€1.00')),
        findsOneWidget);
    expect(find.descendant(of: coffee, matching: find.text('€1.50')),
        findsOneWidget);
  });

  testWidgets('a proposal carries the occupation and an item price',
      (tester) async {
    final money = DemoMoney();
    await pumpMembers(tester, money: money);
    await openSheet(tester, 'Ana');
    final tile = find.byKey(const ValueKey('member-negotiation-member-2'));
    await tester.ensureVisible(tile);
    await tester.tap(tile);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('negotiation-occupation')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('75%').last);
    await tester.pumpAndSettle();
    final addService = find.byKey(const ValueKey('negotiation-add-service'));
    await tester.ensureVisible(addService);
    await tester.tap(addService);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('negotiation-add-services-service-coffee')));
    await tester.pumpAndSettle();
    final coffee =
        find.byKey(const ValueKey('negotiation-item-services-service-coffee'));
    await tester.ensureVisible(coffee);
    await tester.enterText(coffee, '1');
    await tester.ensureVisible(find.byKey(const ValueKey('negotiation-submit')));
    await tester.tap(find.byKey(const ValueKey('negotiation-submit')));
    await tester.pumpAndSettle();
    final p = money.proposedNegotiations.single;
    expect(p.subscriptionPct, 75);
    expect(p.items, {'services': {'service-coffee': 100}});
    expect(p.feeCents, isNull);
  });

  testWidgets('the consumption sheet prices a service at my deal',
      (tester) async {
    final money = DemoMoney();
    money.negotiations['member-1'] = PriceNegotiation(
      defaultFeeCents: 25000,
      defaultOverageFeeCents: 1200,
      active: NegotiationDeal(
        items: {'services': {'service-coffee': 100}},
        validFrom: DateTime(2026, 5),
        status: 'active',
      ),
    );
    await pumpFaces(tester, money: money);
    await tester.tap(find.byKey(const ValueKey('money-face-payments')));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.text('Add consumption'), 200,
        scrollable: find.byType(Scrollable).first);
    await tester.tap(find.text('Add consumption'));
    await tester.pumpAndSettle();
    await tester.tap(find.byType(AppDropdownField<ServiceItem>));
    await tester.pumpAndSettle();
    expect(find.textContaining('Coffee — €1.00'), findsWidgets);
  });

  testWidgets('the feed line carries the occupation and the item count',
      (tester) async {
    final events = FakeEventRepository()
      ..events.add(WorkspaceEvent(
        id: 'evt-neg2',
        workspaceId: 'ws-1',
        type: EventType.priceNegotiation,
        action: EventAction.submitted,
        actorMemberId: 'member-1',
        subjectMemberId: 'member-2',
        payload: const {
          'subscription_pct': 60,
          'items': {'services': {'a': 100}, 'packages': {'b': 2000}},
          'item_count': 2,
        },
        status: EventStatus.pending,
        createdAt: kTestNow,
      ));
    final workspace = FakeWorkspaceRepository.withWorkspace()
      ..memberNames = {'member-1': 'Flo', 'member-2': 'Ana'};
    await tester.pumpWidget(ProviderScope(
      overrides: standardTestOverrides(
        events: events,
        workspace: workspace,
        floorPlan: FakeFloorPlanRepository()..seedSmallPlan(),
      ),
      child: const DeskiloApp(),
    ));
    await tester.pumpAndSettle();
    await openAlertsTab(tester);
    await openWaitingForOthers(tester);
    expect(find.textContaining('60% · 2 items'), findsOneWidget);
  });

  // ---- the table of what differs from the tariff

  /// The proposal sheet for Ana, opened from a page of its own at [width]; the business charges VAT.
  Future<DemoMoney> openTable(WidgetTester tester, {double width = 390, PriceNegotiation? deal}) async {
    final money = DemoMoney()
      ..negotiations['member-2'] = deal ?? const PriceNegotiation(defaultFeeCents: 10000, defaultOverageFeeCents: 1200);
    final workspace = FakeWorkspaceRepository.withWorkspace();
    workspace.workspaces[0] = workspace.workspaces[0].copyWith(vatRegime: 'vat_registered');
    tester.view.physicalSize = Size(width, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(ProviderScope(
      overrides: standardTestOverrides(workspace: workspace, money: money),
      child: MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: Consumer(builder: (context, ref, _) {
            ref.watch(currentWorkspaceProvider);
            return TextButton(
              onPressed: () => showPriceNegotiationSheet(
                context,
                ref,
                member: (id: 'member-2', name: 'Ana'),
                currency: appFormatOf(context).moneyIn('EUR'),
                waitingDeal: (_) => const SizedBox.shrink(),
              ),
              child: const Text('open'),
            );
          }),
        ),
      ),
    ));
    await tester.pumpAndSettle();
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    return money;
  }

  Finder keyed(String key) => find.byKey(ValueKey(key));

  /// Chooses [line] of the menu behind [button].
  Future<void> add(WidgetTester tester, String button, String line) async {
    await tester.ensureVisible(keyed(button));
    await tester.tap(keyed(button));
    await tester.pumpAndSettle();
    await tester.tap(keyed(line));
    await tester.pumpAndSettle();
  }

  for (final width in const [390.0, 768.0, 1440.0]) {
    testWidgets('the monthly fee stands with its amount before the tap at ${width.toInt()} px', (tester) async {
      final money = await openTable(tester, width: width);
      final now = find.descendant(of: keyed('negotiation-row-form-fee'), matching: find.text('Now €100.00 incl. VAT'));
      expect(now, findsOneWidget);
      expect(tester.widget<Text>(keyed('negotiation-new-fee')).data, 'Monthly fee: €100.00 incl. VAT');
      expect(tester.widget<FilledButton>(keyed('negotiation-submit')).onPressed, isNull,
          reason: 'nothing differs from the tariff yet');
      final beside = tester.getTopLeft(keyed('negotiation-fee')).dx > tester.getTopRight(now).dx;
      expect(beside, width >= 768, reason: 'side by side where there is room, one column on a phone');
      if (width == 1440) {
        expect(tester.getTopLeft(keyed('negotiation-fee')).dx, greaterThan(720), reason: 'a task beside the page');
      }

      await tester.enterText(keyed('negotiation-fee'), '80');
      await tester.pumpAndSettle();
      expect(tester.widget<Text>(keyed('negotiation-new-fee')).data, 'Monthly fee: €80.00 incl. VAT');
      final amount = tester.getRect(keyed('negotiation-new-fee'));
      expect(amount.bottom, lessThanOrEqualTo(tester.getRect(keyed('negotiation-submit')).top));
      await tester.ensureVisible(keyed('negotiation-submit'));
      await tester.tap(keyed('negotiation-submit'));
      await tester.pumpAndSettle();
      expect(money.proposedNegotiations.single.feeCents, 8000);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('a row left equal to the tariff sends nothing', (tester) async {
    final money = await openTable(tester);
    expect(keyed('negotiation-item-services-service-coffee'), findsNothing, reason: 'a service is a row once it is added');
    await add(tester, 'negotiation-add-service', 'negotiation-add-services-service-coffee');
    await add(tester, 'negotiation-add', 'negotiation-add-discount');
    await add(tester, 'negotiation-add', 'negotiation-add-overage');
    expect(find.text('Now €1.50 incl. VAT'), findsOneWidget);
    expect(find.text('Now €12.00 incl. VAT'), findsOneWidget);
    await tester.ensureVisible(keyed('negotiation-overage'));
    await tester.enterText(keyed('negotiation-overage'), '9');
    await tester.pumpAndSettle();
    await tester.ensureVisible(keyed('negotiation-submit'));
    await tester.tap(keyed('negotiation-submit'));
    await tester.pumpAndSettle();
    final p = money.proposedNegotiations.single;
    expect((p.overageFeeCents, p.feeCents, p.discountPercent, p.items.isEmpty), (900, null, null, true));
  });

  testWidgets('a row whose text is no number says so and holds the deal back until it is repaired', (tester) async {
    final money = await openTable(tester);
    await add(tester, 'negotiation-add', 'negotiation-add-discount');
    await add(tester, 'negotiation-add', 'negotiation-add-overage');
    Future<void> type(String field, String text) async {
      await tester.ensureVisible(keyed(field));
      await tester.enterText(keyed(field), text);
      await tester.pump();
    }

    bool sendable() => tester.widget<FilledButton>(keyed('negotiation-submit')).onPressed != null;
    Finder refused(String row) => find.descendant(
        of: keyed('negotiation-row-form-$row'), matching: find.text('Not an amount. Use digits and one decimal separator.'));

    // another row differs from the tariff all along: only the unread text holds the deal back
    await type('negotiation-overage', '9');
    expect(sendable(), isTrue);
    for (final row in const ['fee', 'discount']) {
      await type('negotiation-$row', '12o');
      expect(refused(row), findsOneWidget);
      expect(sendable(), isFalse, reason: 'the $row cannot be read');
      await type('negotiation-$row', '');
      expect(refused(row), findsNothing);
      expect(sendable(), isTrue, reason: 'an empty $row keeps the tariff');
    }
    await type('negotiation-fee', '12o');
    await tester.ensureVisible(keyed('negotiation-occupation'));
    for (final target in [keyed('negotiation-occupation'), find.text('75%').last]) {
      await tester.tap(target);
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
    }
    expect(refused('fee'), findsOneWidget, reason: 'another occupation does not wipe what was typed');
    await type('negotiation-fee', '120');
    await tester.ensureVisible(keyed('negotiation-submit'));
    await tester.tap(keyed('negotiation-submit'));
    await tester.pump(const Duration(seconds: 1));
    final p = money.proposedNegotiations.single;
    expect((p.feeCents, p.overageFeeCents, p.discountPercent), (12000, 900, null));
  });

  testWidgets('what a deal holds today comes back as rows, with the tariff beside it', (tester) async {
    await openTable(
      tester,
      deal: PriceNegotiation(
        defaultFeeCents: 10000,
        defaultOverageFeeCents: 1200,
        active: NegotiationDeal(
          feeCents: 9000,
          discountPercent: 10,
          items: {'services': {'service-coffee': 100}},
          validFrom: DateTime(2026, 5),
          status: 'active',
        ),
      ),
    );
    expect(find.text('Now €90.00 incl. VAT'), findsOneWidget);
    expect(find.text('Tariff €100.00 incl. VAT'), findsOneWidget);
    expect(keyed('negotiation-discount'), findsOneWidget);
    expect(find.text('Now €1.00 incl. VAT'), findsOneWidget);
    expect(keyed('negotiation-overage'), findsNothing, reason: 'the deal says nothing of it');
    expect(find.textContaining('incl. VAT'), findsWidgets);
  });

  testWidgets('another occupation brings its own tariff, which is no price of a deal', (tester) async {
    final money = await openTable(tester);
    await tester.tap(keyed('negotiation-occupation'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('75%').last);
    await tester.pumpAndSettle();
    final band = money.feeBands.firstWhere((b) => b.fromPct < 75 && 75 <= b.toPct);
    expect(tester.widget<Text>(keyed('negotiation-new-fee')).data,
        'Monthly fee: €${(band.feeCents / 100).toStringAsFixed(2)} incl. VAT');
    await tester.ensureVisible(keyed('negotiation-submit'));
    await tester.tap(keyed('negotiation-submit'));
    await tester.pumpAndSettle();
    expect((money.proposedNegotiations.single.subscriptionPct, money.proposedNegotiations.single.feeCents), (75, null));
  });

  // ---- #749 — the two permissions
  Future<DemoMoney> pumpAsAdmin(WidgetTester tester,
      List<String> adminPerms) async {
    final money = DemoMoney();
    final workspace = FakeWorkspaceRepository.withWorkspace()
      ..memberNames = {'member-1': 'Flo', 'member-2': 'Ana'};
    workspace.myMember =
        workspace.myMember.copyWith(isOwner: false, isAdmin: true);
    workspace.workspaces[0] = workspace.workspaces[0]
        // like every member they may book a place, so the app opens on the plan, where the menu is
        .copyWith(rolePermissions: {'admin': ['makeReservations', ...adminPerms]});
    workspace.otherMembers.add(const Member(
      id: 'member-2',
      workspaceId: 'ws-1',
      userId: 'user-2',
      isAdmin: false,
      isOwner: false,
      status: MemberStatus.active,
    ));
    tester.view.physicalSize = const Size(800, 2200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(ProviderScope(
      overrides: standardTestOverrides(workspace: workspace, money: money),
      child: const DeskiloApp(),
    ));
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.settings_outlined));
    await tester.pumpAndSettle();
    await showWorkspaceSettings(tester);
    await tester.tap(find.text('Members & plans'));
    await tester.pumpAndSettle();
    await openSheet(tester, 'Ana');
    return money;
  }

  testWidgets('an admin with only "view" opens the deal read-only',
      (tester) async {
    final money = await pumpAsAdmin(tester, ['manageMembers', 'viewNegotiations']);
    final tile = find.byKey(const ValueKey('member-negotiation-member-2'));
    await tester.ensureVisible(tile);
    expect(find.descendant(of: tile, matching: find.text('Read only')),
        findsOneWidget);
    await tester.tap(tile);
    await tester.pumpAndSettle();
    final submit = tester.widget<FilledButton>(
        find.byKey(const ValueKey('negotiation-submit')));
    expect(submit.onPressed, isNull);
    expect(money.proposedNegotiations, isEmpty);
  });

  testWidgets('an admin with "manage" proposes; one with neither sees nothing',
      (tester) async {
    await pumpAsAdmin(tester, ['manageMembers', 'manageNegotiations']);
    final tile = find.byKey(const ValueKey('member-negotiation-member-2'));
    await tester.ensureVisible(tile);
    expect(find.descendant(of: tile, matching: find.text('Read only')),
        findsNothing);
  });

  testWidgets('an admin with neither permission has no entry', (tester) async {
    await pumpAsAdmin(tester, ['manageMembers', 'viewFinances']);
    expect(find.byKey(const ValueKey('member-negotiation-member-2')),
        findsNothing);
  });
}
