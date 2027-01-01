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
import 'package:deskilo/core/l10n/context_l10n.dart';
import 'package:deskilo/core/ui/dropdown_field.dart';
import 'package:deskilo/core/ui/form_kit.dart';
import 'package:deskilo/features/money/application/record_consumption.dart';
import 'package:deskilo/features/money/domain/member_account_commands.dart';
import 'package:deskilo/features/money/domain/price_negotiation.dart';
import 'package:deskilo/features/money/domain/service_item.dart';
import 'package:deskilo/features/money/presentation/widgets/consumption_sheet.dart';
import 'package:deskilo/features/money/providers/charge_bill_providers.dart';
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:intl/intl.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import '../../helpers/linked_invoices.dart' show soldTo;
import '../../helpers/screens/money_screen.dart' show pumpMoney;
import '../../helpers/test_clock.dart' show kTestPeriod;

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

/// A Demo money store that records the first charge and then loses its answer.
class _AnswerLost extends DemoMoney {
  _AnswerLost() : super(events: FakeEventRepository()) {
    services
      ..clear()
      ..add(_coffee);
  }

  late final _commands = _LostAnswerCommands(this);

  @override
  _LostAnswerCommands get accountCommands => _commands;
}

/// Member account commands that lose the answer of the first charge.
class _LostAnswerCommands extends DemoMemberAccountCommands {
  // ignore: use_super_parameters -- the Demo's parameter is private (`_m`): a super parameter cannot name it
  _LostAnswerCommands(DemoMoney money) : super(money);

  final requestIds = <String>[];

  @override
  Future<String> recordServiceCharge(ServiceChargeRequest charge) async {
    final id = await super.recordServiceCharge(charge);
    requestIds.add(charge.requestId);
    if (requestIds.length == 1) throw http.ClientException('connection lost');
    return id;
  }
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

/// A Demo store in which the running month of the signed-in person is billed.
DemoMoney _billedMoney() => _money()..invoices.add(soldTo('member-1').copyWith(period: kTestPeriod, kind: InvoiceKind.usage));

/// The sentence of the running month and the bill of the next one.
String _goesOn() {
  final month = DateTime.parse('$kTestPeriod-01');
  String named(DateTime m) => DateFormat.yMMMM('en').format(m);
  return '${named(month)} is billed already. This goes onto the bill for ${named(DateTime(month.year, month.month + 1))}.';
}

Future<void> _openSheet(WidgetTester tester) async {
  await tester.scrollUntilVisible(find.text('Add consumption'), 100);
  await tester.ensureVisible(find.text('Add consumption'));
  await tester.pumpAndSettle();
  await tester.tap(find.text('Add consumption'));
  await tester.pumpAndSettle();
}

/// Chooses [label] in the open sheet: nothing is chosen for the person.
Future<void> _choose(WidgetTester tester, String label) async {
  await tester.tap(find.byType(AppDropdownField<ServiceItem>));
  await tester.pumpAndSettle();
  await tester.tap(find.text(label).last);
  await tester.pumpAndSettle();
}

Future<void> _submit(WidgetTester tester) async {
  await tester.tap(find.byKey(const ValueKey('consumption-submit')));
  await tester.pumpAndSettle();
}

void main() {
  for (final width in const [390.0, 768.0, 1440.0]) {
    testWidgets('a service is added with its amount on the button at ${width.toInt()} px', (tester) async {
      final money = _money()
        ..services.add(
          const ServiceItem(id: 'svc-lunch', workspaceId: 'ws-1', name: 'Lunch', priceCents: 1690, active: true),
        );
      await pumpMoney(tester, money: money, events: money.eventRepository);
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = Size(width, 900);
      addTearDown(tester.view.reset);
      await tester.pumpAndSettle();
      final page = tester.element(
        find.byWidgetPredicate((w) => w is ConsumerWidget || w is ConsumerStatefulWidget).last,
      );
      unawaited(showConsumptionSheet(page, page as WidgetRef, subjectMemberId: 'member-2', subjectName: 'Bruno'));
      await tester.pumpAndSettle();
      final submit = find.byKey(const ValueKey('consumption-submit'));
      expect(tester.widget<FilledButton>(submit).onPressed, isNull, reason: 'nothing is chosen at first');
      await _submit(tester);
      expect(money.recordedServiceCharges, isEmpty);

      await _choose(tester, 'Lunch — €16.90');
      expect(find.descendant(of: submit, matching: find.text('Add €16.90')), findsOneWidget);
      await tester.tap(find.byIcon(Icons.add).last);
      await tester.pumpAndSettle();
      expect(find.descendant(of: submit, matching: find.text('Add €33.80')), findsOneWidget);
      expect(tester.getSize(submit).height, greaterThanOrEqualTo(48));
      await _submit(tester);
      expect(money.recordedServiceCharges.single.serviceId, 'svc-lunch');
      expect(money.recordedServiceCharges.single.quantity, 2);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('the month is this month as a line, and another one is picked, never typed', (tester) async {
    final money = _money();
    await pumpMoney(tester, money: money, events: money.eventRepository);
    await _openSheet(tester);
    final now = DateTime(int.parse(kTestPeriod.substring(0, 4)), int.parse(kTestPeriod.substring(5)));
    String named(DateTime month) => DateFormat.yMMMM('en').format(month);
    final sheet = find.byType(AppFormSheet);
    Finder inSheet(Finder what) => find.descendant(of: sheet, matching: what);
    expect(inSheet(find.text('Month: ${named(now)}')), findsOneWidget);
    expect(inSheet(find.byType(TextField)), findsNothing, reason: 'no month is typed');
    expect(inSheet(find.byIcon(Icons.chevron_left)), findsNothing);

    await tester.tap(find.byKey(const ValueKey('consumption-other-month')));
    await tester.pumpAndSettle();
    expect(tester.widget<IconButton>(find.byKey(const ValueKey('consumption-month-next'))).onPressed, isNull,
        reason: 'a month that has not begun is not charged');
    await tester.tap(find.byKey(const ValueKey('consumption-month-previous')));
    await tester.pumpAndSettle();
    final before = DateTime(now.year, now.month - 1);
    expect(inSheet(find.text(named(before))), findsOneWidget);
    await _choose(tester, 'Coffee — €1.50');
    await _submit(tester);
    expect(money.recordedServiceCharges.single.period, DateFormat('yyyy-MM').format(before));
  });

  testWidgets('a month that is billed already is said before saving, with the bill that takes the entry', (tester) async {
    final money = _billedMoney();
    await pumpMoney(tester, money: money, events: money.eventRepository);
    await _openSheet(tester);
    expect(find.byKey(const ValueKey('consumption-billed-already')), findsOneWidget);
    expect(find.text(_goesOn()), findsOneWidget);
    await _choose(tester, 'Coffee — €1.50');
    await _submit(tester);
    expect(find.textContaining(RegExp(r'^Recorded, .* so this goes onto the bill for ')), findsOneWidget, reason: 'the saving says it too');
    expect(money.recordedServiceCharges.single.period, kTestPeriod, reason: 'the month asked for is sent, the server decides');
  });

  testWidgets('an answer that cannot be read says nothing of a month, and the saving tells it', (tester) async {
    final money = _billedMoney();
    await pumpMoney(tester, money: money, events: money.eventRepository, extraOverrides: [
      chargeMonthProvider.overrideWith((ref, asked) => throw StateError('unreadable')),
    ]);
    await _openSheet(tester);
    expect(find.byKey(const ValueKey('consumption-billed-already')), findsNothing);
    await _choose(tester, 'Coffee — €1.50');
    await _submit(tester);
    expect(money.recordedServiceCharges, hasLength(1));
    expect(find.textContaining(RegExp(r'^Recorded, .* so this goes onto the bill for ')), findsOneWidget);
  });

  testWidgets('the deal in force is the price shown and the price filed', (tester) async {
    final money = _money()..negotiations['member-1'] = _deal(120);
    await pumpMoney(tester, money: money, events: money.eventRepository);
    await _openSheet(tester);

    await _choose(tester, 'Coffee — €1.20');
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

    expect(money.negotiationReads, 0, reason: 'no deal is read while the feature is off');
    await _choose(tester, 'Coffee — €1.50');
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
    await _choose(tester, 'Coffee — €1.50');

    // A deal starts while the sheet is open.
    money.negotiations['member-1'] = _deal(120);
    await _submit(tester);
    expect(money.recordedServiceCharges, isEmpty, reason: 'nothing is filed at a price nobody was shown');
    expect(
      find.text('The price of this service is now €1.20. Nothing was recorded: check it and record again.'),
      findsOneWidget,
    );
    expect(find.text('Coffee — €1.20'), findsOneWidget, reason: 'the sheet now shows the price that applies');
    expect(find.text('Add €1.20'), findsOneWidget, reason: 'and so does the button');

    await _submit(tester);
    expect(money.recordedServiceCharges, hasLength(1));
    expect(money.eventRepository!.events.last.payload['price_cents'], 120);
  });

  testWidgets('a charge whose answer is lost is never said as not sent, and sent again it stands once', (tester) async {
    final money = _AnswerLost();
    await pumpMoney(tester, money: money, events: money.eventRepository);
    await _openSheet(tester);
    await _choose(tester, 'Coffee — €1.50');

    await _submit(tester);
    expect(find.text(englishL10n.requestUnanswered), findsOneWidget);
    expect(find.text(englishL10n.errorOffline), findsNothing, reason: 'the charge is recorded');

    await _submit(tester);
    final sent = money.accountCommands.requestIds;
    expect(sent, [sent.first, sent.first]);
    expect(money.recordedServiceCharges, hasLength(1), reason: 'nobody pays twice');
  });

  testWidgets('a failed price read says so, files nothing, and its retry reads the price', (tester) async {
    final money = _FlakyMoney();
    final terms = money.commercialTerms;
    await pumpMoney(tester, money: money, events: money.eventRepository);
    await _openSheet(tester);

    expect(find.byKey(const ValueKey('inline-banner-action')), findsOneWidget);
    expect(find.byKey(const ValueKey('consumption-submit')), findsNothing, reason: 'nothing is offered at a price not read');
    expect(money.recordedServiceCharges, isEmpty);

    terms.fails = false;
    await tester.tap(find.byKey(const ValueKey('inline-banner-action')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('inline-banner-action')), findsNothing);
    await _choose(tester, 'Coffee — €1.50');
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
    await _choose(tester, 'Coffee — €1.50');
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
