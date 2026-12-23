// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What was never booked for a person without an account, above the members:
// the words with the number and the amount, Book them and Drop them, the list
// that changed meanwhile, and the reader who may not decide it.
import 'package:deskilo/core/demo/data/decision_effects.dart';
import 'package:deskilo/core/demo/data/demo_money.dart';
import 'package:deskilo/core/demo/data/event_repository.dart';
import 'package:deskilo/core/demo/data/reservation_repository.dart';
import 'package:deskilo/features/events/domain/validation_policy.dart';
import 'package:deskilo/features/events/domain/workspace_event.dart';
import 'package:deskilo/features/money/domain/member_account_commands.dart';
import 'package:deskilo/features/profile/domain/personal_info.dart';
import 'package:deskilo/features/workspace/domain/member.dart';
import 'package:deskilo/features/workspace/domain/workspace_permission.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/mock_providers.dart';
import '../../ux/experience_guards.dart';

/// A business with its owner and Hugo, who has no account; with [marc] also an
/// administrator. Charges of the past wait in its requests.
class _Shop {
  _Shop({bool marc = false, List<int> charges = const [760, 1690]}) {
    space.otherMembers.add(_member('member-2', userId: '').copyWith(managedIdentity: const PersonalInfo(firstName: 'Hugo')));
    if (marc) space.otherMembers.add(_member('member-3', userId: 'user-3', admin: true));
    events
      ..decider = (() => space.myMember)
      ..people = () => [
        for (final m in [space.myMember, ...space.otherMembers])
          (member: m, name: m.id, rights: WorkspacePermission.values.toSet()),
      ];
    wireDecisionEffects(events,
        reservations: FakeReservationRepository(), workspaces: space, money: money, now: () => DateTime(2026, 10, 5));
    for (final (i, cents) in charges.indexed) {
      charge('old-$i', cents);
    }
  }

  final space = FakeWorkspaceRepository.withWorkspace();
  final events = FakeEventRepository();
  late final money = DemoMoney(events: events);

  static Member _member(String id, {required String userId, bool admin = false}) => Member(
    id: id,
    workspaceId: 'ws-1',
    userId: userId,
    isAdmin: admin,
    isOwner: false,
    status: MemberStatus.active,
  );

  /// A charge the owner recorded for Hugo, which waits.
  void charge(String id, int cents) => events.events.add(WorkspaceEvent(
    id: id,
    workspaceId: 'ws-1',
    type: EventType.serviceCharge,
    action: EventAction.submitted,
    actorMemberId: 'member-1',
    subjectMemberId: 'member-2',
    payload: {'amount_cents': cents, 'quantity': 1, 'name': 'Tea', 'period': '2026-10'},
    status: EventStatus.pending,
    createdAt: DateTime(2026, 10),
  ));

  /// What the ledger holds for Hugo.
  List<int> get booked => [for (final e in money.ledger) if (e.memberId == 'member-2') e.amountCents];
}

Future<void> _open(WidgetTester tester, _Shop shop, {Size size = const Size(1440, 900)}) => pumpRoute(
  tester,
  '/members',
  size: size,
  overrides: standardTestOverrides(workspace: shop.space, events: shop.events),
);

final _card = find.byKey(const ValueKey('stuck-member-2'));
final _book = find.byKey(const ValueKey('stuck-book-member-2'));
final _drop = find.byKey(const ValueKey('stuck-drop-member-2'));
const _words = '2 charges for Hugo, €24.50, were never booked';

void main() {
  for (final width in [390.0, 768.0, 1440.0]) {
    testWidgets('says what was never booked and its amount (${width.toInt()} wide)', (tester) async {
      await _open(tester, _Shop(), size: Size(width, 900));
      expect(find.text(_words), findsOneWidget);
      expect(find.text('Book them').hitTestable(), findsOneWidget);
      expect(find.text('Drop them').hitTestable(), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('Book them books exactly that, once, and the card goes', (tester) async {
    final shop = _Shop();
    await _open(tester, shop);
    await tester.tap(_book);
    await tester.pumpAndSettle();
    expect(shop.booked, [760, 1690]);
    expect(find.text('Booked for Hugo.'), findsOneWidget);
    expect(_card, findsNothing);
  });

  testWidgets('Drop them books nothing and the card goes', (tester) async {
    final shop = _Shop();
    await _open(tester, shop);
    await tester.tap(_drop);
    await tester.pumpAndSettle();
    expect(shop.booked, isEmpty);
    expect(shop.events.events.where((e) => e.id.startsWith('old-')).map((e) => e.status), everyElement(EventStatus.rejected));
    expect(_card, findsNothing);
  });

  testWidgets('what changed meanwhile is refused and read again', (tester) async {
    final shop = _Shop();
    await _open(tester, shop);
    shop.charge('new', 100);
    await tester.tap(_book);
    await tester.pumpAndSettle();
    expect(shop.booked, isEmpty, reason: 'nothing is booked that the person has not seen');
    expect(find.textContaining('This changed in the meantime'), findsOneWidget);
    expect(find.text('3 charges for Hugo, €25.50, were never booked'), findsOneWidget);
  });

  testWidgets('who recorded them does not read them where somebody else decides', (tester) async {
    await _open(tester, _Shop(marc: true));
    expect(_card, findsNothing);
  });

  group('recording a charge for a person without an account', () {
    Future<EventStatus> record(_Shop shop) async {
      final service = shop.money.services.first;
      final id = await shop.money.accountCommands.recordServiceCharge(ServiceChargeRequest(
        requestId: 'r-1',
        workspaceId: 'ws-1',
        subjectMemberId: 'member-2',
        serviceId: service.id,
        quantity: 1,
        period: '2026-10',
        expectedUnitCents: service.priceCents,
      ));
      return shop.events.events.firstWhere((e) => e.id == id).status;
    }

    final rule = ValidationPolicy.defaults('ws-1', 'service_charge');

    test('without a rule it is booked at once, also beside an administrator', () async {
      final shop = _Shop(marc: true, charges: const []);
      expect(await record(shop), EventStatus.confirmed);
      expect(shop.booked, hasLength(1));
    });

    test('a rule that finds somebody else makes it wait', () async {
      final shop = _Shop(marc: true, charges: const [])..events.policies.add(rule);
      expect(await record(shop), EventStatus.pending);
      expect(shop.booked, isEmpty);
    });

    test('a rule for two answers waits, also when only the owner is there, and is not offered', () async {
      final shop = _Shop(charges: const [])..events.policies.add(rule.copyWith(requiredCount: 2));
      expect(await record(shop), EventStatus.pending);
      expect(await shop.events.fetchStuckDecisions('ws-1'), isEmpty);
      expect(shop.booked, isEmpty);
    });

    test('Book them leaves what its rule keeps, and says how many', () async {
      final shop = _Shop(charges: const [])..events.policies.add(rule.copyWith(requiredCount: 2));
      await record(shop);
      shop.events.events.add(shop.events.events.first.copyWith(id: 'paid', type: EventType.payment));
      final seen = (await shop.events.fetchStuckDecisions('ws-1')).single;
      final told = await shop.events.settleStuckDecision('ws-1', seen, book: true, requestId: 'r-2');
      expect((told.settled, told.stayed), (1, 1));
      expect(shop.events.events.first.status, EventStatus.pending);
    });

    test('the yes of whoever recorded it is on record', () async {
      final shop = _Shop(charges: const []);
      await record(shop);
      expect(shop.events.decisions.single.memberId, 'member-1');
    });

    test('a rule that finds nobody else does not', () async {
      final shop = _Shop(charges: const [])..events.policies.add(rule);
      expect(await record(shop), EventStatus.confirmed);
      expect(shop.events.events.where((e) => e.type == EventType.soleDecision), hasLength(1));
    });
  });
}
