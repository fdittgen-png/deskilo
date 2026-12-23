// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A class place nobody paid for, on the roster: the amount under the name and the sum above the people, the three ways to
// settle it (in the row's menu on a phone, as buttons from the medium width on), a lost answer that never says paid, and
// nothing of all that for whoever only reads the roster.
import 'dart:async';

import 'package:deskilo/app/app.dart';
import 'package:deskilo/core/codes/dk_code.dart';
import 'package:deskilo/core/navigation/routes.dart';
import 'package:deskilo/features/sessions/data/in_memory_place_payments.dart';
import 'package:deskilo/features/sessions/data/in_memory_place_settlement.dart';
import 'package:deskilo/features/sessions/data/in_memory_session_roster.dart';
import 'package:deskilo/features/sessions/domain/roster_payment.dart';
import 'package:deskilo/features/sessions/domain/session_clients.dart';
import 'package:deskilo/features/sessions/domain/session_products.dart';
import 'package:deskilo/features/sessions/domain/session_roster.dart';
import 'package:deskilo/features/sessions/providers/place_settlement_providers.dart';
import 'package:deskilo/features/sessions/providers/session_desk_customer_providers.dart';
import 'package:deskilo/features/sessions/providers/session_providers.dart' show InMemorySessionProducts;
import 'package:deskilo/features/sessions/providers/session_roster_providers.dart' show sessionRosterProvider;
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show LogicalKeyboardKey;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import '../../helpers/in_memory_desk_tasks.dart';
import '../../helpers/mock_providers.dart';

const _phone = Size(390, 844);
const _wide = Size(1440, 900);
const _session = 'yin';
const _ten = SessionProduct(
  id: 'ten', kind: SessionProductKind.sessionPass, name: 'Ten classes', priceMinor: 16000, currency: 'EUR', sessions: 10,
  validityDays: 180,
);

/// A settlement whose first answers are [failures], then the one in memory; [ids] are the request ids it was sent.
class _Settlement implements PlaceSettlementPort {
  _Settlement(this._inner, this.failures);

  final PlaceSettlementPort _inner;
  final List<Object> failures;
  final ids = <String>[];

  @override
  Future<PlacePaidBy> settle(String workspaceId, {required String requestId, required String bookingId, required SettleHow how}) {
    ids.add(requestId);
    if (failures.isNotEmpty) return Future.error(failures.removeAt(0));
    return _inner.settle(workspaceId, requestId: requestId, bookingId: bookingId, how: how);
  }
}

typedef _Stage = ({InMemorySessionRoster roster, InMemoryPlacePayments payments, _Settlement settlement, InMemoryDeskTasks tasks});

/// The roster of a Yin class at 20.00 under way: Camille came with a pass of ten, Walter walked in with nothing.
Future<_Stage> _pump(
  WidgetTester tester, {
  Size size = _phone,
  bool money = true,
  bool passes = true,
  List<Object> failures = const [],
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final payments = InMemoryPlacePayments(currency: 'EUR', prices: {_session: 2000}, passes: {'camille': 10});
  final roster = InMemorySessionRoster(
    sessions: [
      SessionRoster(
        sessionId: _session,
        startsAt: kTestNow.subtract(const Duration(minutes: 10)),
        endsAt: kTestNow.add(const Duration(minutes: 50)),
        state: RosterSessionState.scheduled,
        service: 'Yin yoga',
        practitioner: 'Ana',
        capacity: 12,
        places: const [],
      ),
    ],
    mine: const {_session},
    now: () => kTestNow,
    payments: payments,
    tellsMoney: () => money,
  );
  await roster.walkIn('ws-1', requestId: 'w1', sessionId: _session,
      client: const ExistingClient(SessionClient(memberId: 'camille', name: 'Camille Roux')));
  await roster.walkIn('ws-1', requestId: 'w2', sessionId: _session,
      client: const ExistingClient(SessionClient(memberId: 'walter', name: 'Walter Pohl')));
  final settlement = _Settlement(InMemoryPlaceSettlement(roster), [...failures]);
  final tasks = InMemoryDeskTasks();
  final workspace = FakeWorkspaceRepository.withWorkspace();
  workspace.workspaces[0] = workspace.workspaces[0].copyWith(vatRegime: 'vat_registered');
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        ...standardTestOverrides(
          sessionRoster: roster,
          workspace: workspace,
          sessionProducts: InMemorySessionProducts(products: const {'ws-1': [_ten]}),
        ),
        placeSettlementPortProvider.overrideWithValue(settlement),
        deskTasksPortProvider.overrideWithValue(tasks),
        enabledFeaturesSyncProvider.overrideWithValue({
          for (final f in WorkspaceFeature.values)
            if (f != WorkspaceFeature.recordingPrivacy && (passes || f != WorkspaceFeature.sessionPasses)) f,
        }),
      ],
      child: const DeskiloApp(),
    ),
  );
  await tester.pumpAndSettle();
  unawaited(GoRouter.of(tester.element(find.byType(Scaffold).first)).push(Routes.sessionRosterOf(_session)));
  await tester.pumpAndSettle();
  return (roster: roster, payments: payments, settlement: settlement, tasks: tasks);
}

Finder _key(String k) => find.byKey(ValueKey(k));

String _bookingOf(_Stage s, String member) =>
    s.roster.sessionOf(_session)!.places.firstWhere((p) => p.memberId == member).bookingId;

String? _payment(WidgetTester tester, String booking) =>
    tester.any(_key('roster-payment-$booking')) ? tester.widget<Text>(_key('roster-payment-$booking')).data : null;

/// Chooses [action] for [booking]: from the row's menu on a phone, its button on a wider window.
Future<void> _choose(WidgetTester tester, String booking, String action, {bool menu = true}) async {
  if (menu) await _tap(tester, _key('roster-pay-more-$booking'));
  await _tap(tester, _key('roster-pay-$booking-$action'));
}

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

void main() {
  for (final size in const [_phone, Size(768, 1024), _wide]) {
    testWidgets('at ${size.width.toInt()}: a walk-in without a pass shows the open amount', (tester) async {
      final s = await _pump(tester, size: size);
      final walter = _bookingOf(s, 'walter');
      expect(_payment(tester, walter), 'No pass · €20.00 incl. VAT open');
      expect(_payment(tester, _bookingOf(s, 'camille')), 'Pass · 9 left');
      expect(tester.widget<Text>(_key('roster-open-total')).data, '1 open · €20.00');
      final phone = size == _phone;
      expect(_key('roster-pay-more-$walter'), phone ? findsOneWidget : findsNothing, reason: 'a menu on a phone only');
      expect(_key('roster-pay-$walter-invoice'), phone ? findsNothing : findsOneWidget, reason: 'buttons on a wider window');
      await _choose(tester, walter, 'invoice', menu: phone);
      expect(_payment(tester, walter), startsWith('Charged · invoice INV-1'));
      expect(_key('roster-open-total'), findsNothing);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('a pass held meanwhile is offered, and pays the place', (tester) async {
    final s = await _pump(tester, size: _wide);
    final walter = _bookingOf(s, 'walter');
    expect(_key('roster-pay-$walter-pass'), findsNothing, reason: 'he holds nothing yet');
    s.payments.sold('walter', 10);
    ProviderScope.containerOf(tester.element(_key('roster-place-$walter'))).invalidate(sessionRosterProvider);
    await tester.pumpAndSettle();
    expect(_payment(tester, walter), 'Not paid · €20.00 incl. VAT open');
    await _choose(tester, walter, 'pass', menu: false);
    expect(_payment(tester, walter), 'Pass · 9 left');
  });

  testWidgets('a pass sold here says that it pays once its invoice is paid', (tester) async {
    final s = await _pump(tester);
    final walter = _bookingOf(s, 'walter');
    await _choose(tester, walter, 'sell');
    await _tap(tester, _key('desk-task-sell-submit'));
    expect(s.tasks.sent.single.args, {'holder': 'walter', 'product': 'ten'});
    expect(find.textContaining('Once its invoice is paid, choose “Use a pass”'), findsOneWidget);
    expect(_payment(tester, walter), 'No pass · €20.00 incl. VAT open', reason: 'nothing paid it yet');
  });

  testWidgets('a lost answer never says paid, and Try again sends the same request', (tester) async {
    final s = await _pump(tester, failures: [TimeoutException('dropped')]);
    final walter = _bookingOf(s, 'walter');
    await _choose(tester, walter, 'invoice');
    expect(find.textContaining('it is not known whether this class is paid'), findsOneWidget);
    expect(_payment(tester, walter), 'No pass · €20.00 incl. VAT open');
    await _tap(tester, find.text('Try again'));
    expect(_payment(tester, walter), startsWith('Charged · invoice'));
    expect(s.settlement.ids, hasLength(2));
    expect(s.settlement.ids.toSet(), hasLength(1), reason: 'one intent, one request');
  });

  testWidgets('an invoice that cannot be written says what is missing', (tester) async {
    final s = await _pump(tester, failures: [
      const PostgrestException(message: 'invoice_essentials_missing', code: DkCode.dki01, details: 'buyer_address'),
    ]);
    final walter = _bookingOf(s, 'walter');
    await _choose(tester, walter, 'invoice');
    expect(find.textContaining('This class cannot be invoiced yet. Missing: '), findsOneWidget);
    expect(find.textContaining('buyer_address'), findsNothing, reason: 'in words, not in keys');
  });

  testWidgets('a reader without the rights sees no amount and no hint of one', (tester) async {
    final s = await _pump(tester, money: false);
    expect(_key('roster-place-${_bookingOf(s, 'walter')}'), findsOneWidget);
    expect(find.textContaining('€'), findsNothing);
    expect(find.textContaining('Pass'), findsNothing);
    expect(_key('roster-open-total'), findsNothing);
    expect(_key('roster-pay-more-${_bookingOf(s, 'walter')}'), findsNothing);
  });

  testWidgets('the buttons name the person to a screen reader, and work from the keyboard', (tester) async {
    final handle = tester.ensureSemantics();
    final s = await _pump(tester, size: _wide);
    final walter = _bookingOf(s, 'walter');
    expect(find.bySemanticsLabel('Charge this class, Walter Pohl'), findsOneWidget);
    Focus.of(tester.element(find.text('Charge this class'))).requestFocus();
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(_payment(tester, walter), startsWith('Charged · invoice'));
    handle.dispose();
  });

  testWidgets('a business without passes charges the class, and is not told of a pass', (tester) async {
    final s = await _pump(tester, size: _wide, passes: false);
    final walter = _bookingOf(s, 'walter');
    expect(_payment(tester, walter), 'Not paid · €20.00 incl. VAT open');
    expect(_key('roster-pay-$walter-sell'), findsNothing);
    expect(_key('roster-pay-$walter-invoice'), findsOneWidget);
  });
}
