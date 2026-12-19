// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #5143 — a service charge is filed once, at the price shown. The sheet
// saves before it closes: a refusal keeps it open with what was entered;
// the price is the deal's when one is in force; a failed price read says so
// and offers the read again; and one entry keeps one request id, so the same
// request twice is one charge. #5248 — with Price negotiations off the deal
// is kept but not applied: the catalogue price is shown and filed.
import 'dart:async';

import 'package:deskilo/core/codes/dk_code.dart';
import 'package:deskilo/core/demo/data/demo_money.dart';
import 'package:deskilo/core/demo/data/event_repository.dart';
import 'package:deskilo/core/demo/data/workspace_repository.dart';
import 'package:deskilo/features/money/application/record_consumption.dart';
import 'package:deskilo/features/money/domain/member_account_commands.dart';
import 'package:deskilo/features/money/domain/price_negotiation.dart';
import 'package:deskilo/features/money/domain/service_item.dart';
import 'package:deskilo/features/money/presentation/widgets/consumption_sheet.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import '../../helpers/screens/money_screen.dart' show pumpMoney;

const _coffee = ServiceItem(
  id: 'svc-coffee',
  workspaceId: 'ws-1',
  name: 'Coffee',
  priceCents: 150,
  active: true,
);

DemoMoney _money() => DemoMoney(events: FakeEventRepository())
  ..services.clear()
  ..services.add(_coffee);

PriceNegotiation _deal(int coffeeCents) => PriceNegotiation(
  defaultFeeCents: 25000,
  defaultOverageFeeCents: 1200,
  active: NegotiationDeal(
    validFrom: DateTime(2020),
    status: 'active',
    items: {
      'services': {_coffee.id: coffeeCents},
    },
  ),
);

/// A Demo money store whose deal read fails while [_FlakyTerms.fails] is set.
class _FlakyMoney extends DemoMoney {
  _FlakyMoney() : super(events: FakeEventRepository()) {
    services
      ..clear()
      ..add(_coffee);
  }

  late final _terms = _FlakyTerms(this);

  @override
  _FlakyTerms get commercialTerms => _terms;
}

/// Commercial terms whose deal read fails while [fails] is set.
class _FlakyTerms extends DemoCommercialTerms {
  _FlakyTerms(super._m);

  bool fails = true;

  @override
  Future<PriceNegotiation> fetchPriceNegotiation(String memberId) async {
    if (fails) throw StateError('the deal could not be read');
    return super.fetchPriceNegotiation(memberId);
  }
}

Future<void> _openSheet(WidgetTester tester) async {
  await tester.scrollUntilVisible(find.text('Add consumption'), 100);
  await tester.ensureVisible(find.text('Add consumption'));
  await tester.pumpAndSettle();
  await tester.tap(find.text('Add consumption'));
  await tester.pumpAndSettle();
}

Future<void> _submit(WidgetTester tester) async {
  await tester.tap(find.byKey(const ValueKey('consumption-submit')));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('the deal in force is the price shown and the price filed', (tester) async {
    final money = _money()..negotiations['member-1'] = _deal(120);
    await pumpMoney(tester, money: money, events: money.eventRepository);
    await _openSheet(tester);

    expect(find.text('Coffee — €1.20'), findsOneWidget);
    await _submit(tester);
    expect(money.recordedServiceCharges, hasLength(1));
    final charge = money.eventRepository!.events.last;
    expect(charge.payload['price_cents'], 120);
    expect(find.text('Consumption recorded — waiting for confirmation.'), findsOneWidget);
  });

  testWidgets('with Price negotiations off the deal is kept but the catalogue price is shown and filed', (tester) async {
    final workspace = FakeWorkspaceRepository.withWorkspace(featureFlags: {'priceNegotiations': false});
    final money = _money()..negotiations['member-1'] = _deal(120);
    money.accountCommands.business = workspace;
    await pumpMoney(tester, money: money, events: money.eventRepository, workspace: workspace);
    await _openSheet(tester);

    expect(find.text('Coffee — €1.50'), findsOneWidget);
    expect(money.negotiationReads, 0, reason: 'no deal is read while the feature is off');
    await _submit(tester);
    expect(money.recordedServiceCharges, hasLength(1));
    expect(money.eventRepository!.events.last.payload['price_cents'], 150);
    expect(money.negotiations['member-1']?.active, isNotNull, reason: 'the deal itself is kept');
  });

  test('the unit price follows the switch: the deal on, the catalogue off', () {
    final today = DateTime(2026, 11, 3);
    expect(serviceUnitPrice(_coffee, _deal(120), today: today, dealsOn: true), 120);
    expect(serviceUnitPrice(_coffee, _deal(120), today: today, dealsOn: false), 150);
  });

  testWidgets('a price changed meanwhile is refused, the sheet stays open and files at the new price', (tester) async {
    final money = _money();
    await pumpMoney(tester, money: money, events: money.eventRepository);
    await _openSheet(tester);
    expect(find.text('Coffee — €1.50'), findsOneWidget);

    // A deal starts while the sheet is open.
    money.negotiations['member-1'] = _deal(120);
    await _submit(tester);
    expect(money.recordedServiceCharges, isEmpty, reason: 'nothing is filed at a price nobody was shown');
    expect(
      find.text('The price of this service is now €1.20. Nothing was recorded: check it and record again.'),
      findsOneWidget,
    );
    expect(find.text('Coffee — €1.20'), findsOneWidget, reason: 'the sheet now shows the price that applies');

    await _submit(tester);
    expect(money.recordedServiceCharges, hasLength(1));
    expect(money.eventRepository!.events.last.payload['price_cents'], 120);
  });

  testWidgets('a failed price read says so, files nothing, and its retry reads the price', (tester) async {
    final money = _FlakyMoney();
    final terms = money.commercialTerms;
    await pumpMoney(tester, money: money, events: money.eventRepository);
    await _openSheet(tester);

    expect(find.byKey(const ValueKey('consumption-price-unread')), findsOneWidget);
    expect(find.text('Coffee'), findsOneWidget, reason: 'no price is shown that was not read');
    await _submit(tester);
    expect(money.recordedServiceCharges, isEmpty);

    terms.fails = false;
    await tester.tap(find.descendant(
      of: find.byKey(const ValueKey('consumption-price-unread')),
      matching: find.byKey(const ValueKey('inline-banner-action')),
    ));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('consumption-price-unread')), findsNothing);
    expect(find.text('Coffee — €1.50'), findsOneWidget);
    await _submit(tester);
    expect(money.recordedServiceCharges, hasLength(1));
  });

  testWidgets('an admin records for another member: the title names them and the charge is theirs', (tester) async {
    final money = _money();
    await pumpMoney(tester, money: money, events: money.eventRepository);
    final page = tester.element(
      find.byWidgetPredicate((w) => w is ConsumerWidget || w is ConsumerStatefulWidget).last,
    );
    unawaited(showConsumptionSheet(page, page as WidgetRef, subjectMemberId: 'member-2', subjectName: 'Bruno'));
    await tester.pumpAndSettle();
    expect(find.text('Add service for Bruno'), findsOneWidget);
    await _submit(tester);
    expect(money.recordedServiceCharges.single.subjectMemberId, 'member-2');
  });

  group('one request, one charge', () {
    Future<String> charge(DemoMoney money, {required String requestId, int quantity = 1, int unit = 150}) =>
        money.accountCommands.recordServiceCharge(ServiceChargeRequest(
          workspaceId: 'ws-1',
          subjectMemberId: 'member-1',
          serviceId: _coffee.id,
          quantity: quantity,
          period: '2026-11',
          requestId: requestId,
          expectedUnitCents: unit,
        ));

    test('the same request again answers the first charge', () async {
      final money = _money();
      final first = await charge(money, requestId: 'req-1');
      expect(await charge(money, requestId: 'req-1'), first);
      expect(money.recordedServiceCharges, hasLength(1));
      await charge(money, requestId: 'req-2');
      expect(money.recordedServiceCharges, hasLength(2), reason: 'another request is another charge');
    });

    test('the same request id with another entry is refused', () async {
      final money = _money();
      await charge(money, requestId: 'req-1');
      await expectLater(
        charge(money, requestId: 'req-1', quantity: 2),
        throwsA(isA<PostgrestException>().having((e) => e.code, 'code', DkCode.dkg30)),
      );
      expect(money.recordedServiceCharges, hasLength(1));
    });

    test('a price other than the one that applies files nothing', () async {
      final money = _money()..negotiations['member-1'] = _deal(120);
      Object? refusal;
      await charge(money, requestId: 'req-1').catchError((Object e) {
        refusal = e;
        return '';
      });
      expect(changedUnitPrice(refusal!), 120, reason: 'refused with the price that applies');
      expect(money.recordedServiceCharges, isEmpty);
    });

    test('with Price negotiations off the deal\'s price is refused and the catalogue\'s files', () async {
      final money = _money()..negotiations['member-1'] = _deal(120);
      money.accountCommands.business = FakeWorkspaceRepository.withWorkspace(featureFlags: {'priceNegotiations': false});
      Object? refusal;
      await charge(money, requestId: 'req-1', unit: 120).catchError((Object e) {
        refusal = e;
        return '';
      });
      expect(changedUnitPrice(refusal!), 150, reason: 'refused with the catalogue price');
      await charge(money, requestId: 'req-2');
      expect(money.recordedServiceCharges, hasLength(1));
    });

    test('a month outside 01 to 12 is refused', () async {
      final money = _money();
      for (final period in ['2026-00', '2026-13']) {
        await expectLater(
          money.accountCommands.recordServiceCharge(ServiceChargeRequest(
            workspaceId: 'ws-1',
            subjectMemberId: 'member-1',
            serviceId: _coffee.id,
            quantity: 1,
            period: period,
            requestId: 'req-$period',
            expectedUnitCents: 150,
          )),
          throwsA(isA<PostgrestException>().having((e) => e.code, 'code', DkCode.dkg11)),
          reason: period,
        );
      }
      expect(money.recordedServiceCharges, isEmpty);
    });
  });
}
