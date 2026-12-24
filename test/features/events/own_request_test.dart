// SPDX-License-Identifier: AGPL-3.0-or-later
//
// One's own waiting request on its page, at a phone's and a desk's width: what was proposed, for whom it waits, taken
// back (also after a failure, and not once somebody decided it), and decided by the owner nobody else can
// decide beside. A rule for two people stays one for two and is said to be short.
import 'package:deskilo/app/app.dart';
import 'package:deskilo/core/codes/dk_code.dart';
import 'package:deskilo/core/demo/data/event_visibility.dart';
import 'package:deskilo/core/demo/data/workspace_roles_repository.dart';
import 'package:deskilo/core/realtime/realtime_wiring.dart' show invalidationLookupProvider;
import 'package:deskilo/features/events/domain/request_waits_from_json.dart';
import 'package:deskilo/features/events/domain/validation_policy.dart';
import 'package:deskilo/features/events/domain/workspace_event.dart';
import 'package:deskilo/features/events/presentation/widgets/own_request_dialogs.dart';
import 'package:deskilo/features/money/domain/price_negotiation.dart';
import 'package:deskilo/features/workspace/domain/member.dart';
import 'package:deskilo/features/workspace/providers/attention_providers.dart';
import 'package:deskilo/l10n/app_localizations_en.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import '../../helpers/demo_money.dart';
import '../../helpers/fake_event_repository.dart';
import '../../helpers/fake_floor_plan_repository.dart';
import '../../helpers/go_route.dart';
import '../../helpers/mock_providers.dart';
import '../../helpers/navigation.dart';
import '../../helpers/screens/events.dart' show openWaitingForOthers;
import '../../helpers/screens/members_screen.dart' show openSheet;

/// The widths of the acceptance: a phone and a desk.
const _sizes = [Size(390, 1400), Size(1440, 1400)];

/// A repository that a withdrawal does not reach, or whose overview cannot be read, while a test says so.
class _Events extends FakeEventRepository {
  bool unreachable = false;
  bool failOverview = false;

  /// Whether another device's decision reached the server first.
  bool decidedMeanwhile = false;
  final withdrawnWith = <String>[];

  @override
  Future<void> withdraw(String workspaceId, String eventId, {required String requestId}) async {
    withdrawnWith.add(requestId);
    if (unreachable) throw StateError('the server was not reached');
    await super.withdraw(workspaceId, eventId, requestId: requestId);
  }

  @override
  Future<void> respond(String eventId, {required bool accept}) async {
    if (decidedMeanwhile) {
      await super.respond(eventId, accept: true);
      throw const PostgrestException(message: 'already decided', code: DkCode.dkd01);
    }
    await super.respond(eventId, accept: accept);
  }

  @override
  Future<DecisionOverview> fetchDecisionOverview(String workspaceId) async {
    if (failOverview) throw StateError('who decides could not be read');
    return super.fetchDecisionOverview(workspaceId);
  }
}

Member _member(String id, {bool owner = false, String? user}) => Member(
  id: id,
  workspaceId: 'ws-1',
  userId: user ?? 'user-$id',
  isAdmin: owner,
  isOwner: owner,
  status: MemberStatus.active,
);

/// Flo's price deal for Bo.
WorkspaceEvent _deal({String actor = 'member-1'}) => WorkspaceEvent(
  id: 'deal-1',
  workspaceId: 'ws-1',
  type: EventType.priceNegotiation,
  action: EventAction.submitted,
  actorMemberId: actor,
  subjectMemberId: 'member-3',
  payload: const {
    'fee_cents': 18000,
    'valid_from': '2027-01-01',
    'default': {'fee_cents': 22000},
  },
  status: EventStatus.pending,
  createdAt: kTestNow,
);

/// A payment Flo recorded for Bo.
final _payment = WorkspaceEvent(
  id: 'deal-1',
  workspaceId: 'ws-1',
  type: EventType.payment,
  action: EventAction.submitted,
  actorMemberId: 'member-1',
  subjectMemberId: 'member-3',
  payload: const {'amount_cents': 5000, 'period': '2027-01'},
  status: EventStatus.pending,
  createdAt: kTestNow,
);

/// Opens the app as Flo, the owner, beside Bo and [others].
Future<(_Events, FakeWorkspaceRepository)> _pump(
  WidgetTester tester,
  Size size, {
  List<Member> others = const [],
  int required = 1,
  DemoMoney? money,
  _Events? repository,
  bool testSide = false,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final workspace = FakeWorkspaceRepository.withWorkspace(featureFlags: const {'memberPage': false})
    ..memberNames = {'member-1': 'Flo', 'member-2': 'Ana', 'member-3': 'Bo'}
    ..otherMembers.addAll([_member('member-3'), ...others]);
  if (testSide) workspace.workspaces[0] = workspace.workspaces[0].copyWith(environment: 'dev');
  final roles = FakeWorkspaceRoles();
  final events = (repository ?? _Events())
    ..events.add(_deal())
    ..policies.add(
      ValidationPolicy(
        workspaceId: 'ws-1',
        requiredCount: required,
        adminsMayValidate: true,
        eligibleAdminIds: const [],
        ownerRequired: false,
      ),
    );
  events.decider = () => workspace.memberOf(events.respondingMemberId);
  wireEventPeople(events, workspace, roles, 'ws-1', () => events.respondingMemberId);
  await tester.pumpWidget(
    ProviderScope(
      overrides: standardTestOverrides(
        events: events,
        workspace: workspace,
        roles: roles,
        money: money,
        floorPlan: FakeFloorPlanRepository()..seedSmallPlan(),
      ),
      child: const DeskiloApp(),
    ),
  );
  await tester.pumpAndSettle();
  return (events, workspace);
}

final _record = find.byKey(const ValueKey('waiting-request-deal-1'));
final _withdraw = find.byKey(const ValueKey('request-withdraw-deal-1'));
final _accept = find.byKey(const ValueKey('pending-decisions-section-event-accept-deal-1'));

/// [text] inside the record.
Finder _says(String text) => find.descendant(of: _record, matching: find.textContaining(text));

/// Opens the alerts and, where the request waits for somebody else, the folded section it stands in.
Future<void> _openAlerts(WidgetTester tester) async {
  await openAlertsTab(tester);
  if (_accept.evaluate().isEmpty) await openWaitingForOthers(tester);
}

Future<void> _tap(WidgetTester tester, Finder what) async {
  await tester.ensureVisible(what);
  await tester.pumpAndSettle();
  await tester.tap(what);
  await tester.pumpAndSettle();
}

void main() {
  for (final size in _sizes) {
    final at = '${size.width.toInt()} px';

    testWidgets('$at: it says what was proposed and names whom it waits for', (tester) async {
      await _pump(tester, size, others: [_member('member-2', owner: true)]);
      await _openAlerts(tester);
      expect(_says('€180.00 instead of €220.00 a month, from '), findsOneWidget);
      expect(_says('Waiting for: Ana'), findsOneWidget);
      expect(_accept, findsNothing, reason: 'with a second person nobody decides their own');
      expect(_withdraw, findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('$at: taken back after one question', (tester) async {
      final (events, _) = await _pump(tester, size, others: [_member('member-2', owner: true)]);
      await _openAlerts(tester);
      await _tap(tester, _withdraw);
      await _tap(tester, find.text('Cancel').last);
      expect(events.withdrawnWith, isEmpty, reason: 'nothing happens without a yes');

      await _tap(tester, _withdraw);
      expect(find.byType(WithdrawRequestDialog), findsOneWidget);
      await _tap(tester, find.byKey(const ValueKey('request-withdraw-confirm')));
      expect(events.events.single.status, EventStatus.withdrawn);
      expect(find.textContaining('Withdrawn: '), findsOneWidget);
      expect(_withdraw, findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('$at: alone, the owner decides it, and it is recorded once', (tester) async {
      // somebody kept without a login is nobody who could decide
      final (events, _) = await _pump(tester, size, others: [_member('member-2', owner: true, user: '')]);
      await _openAlerts(tester);
      expect(_says('Nobody else can decide this request.'), findsOneWidget);
      expect(_says('Waiting for'), findsNothing);
      await _tap(tester, _accept);
      expect(events.events.first.status, EventStatus.confirmed);
      expect(
        [for (final e in events.events) if (e.type == EventType.soleDecision) e.payload['what']],
        ['request_accepted'],
      );
      expect(find.textContaining('decided as the only person who could: Own request accepted'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('on the test side the owner decides their own beside another owner, and the record says where', (tester) async {
    final (events, _) = await _pump(
      tester,
      const Size(390, 844),
      others: [_member('member-2', owner: true)],
      testSide: true,
    );
    await _openAlerts(tester);
    expect(_says('On the live side another person decides: Ana'), findsOneWidget);
    expect(_says('Waiting for'), findsNothing);
    await _tap(tester, _accept);
    expect(events.events.first.status, EventStatus.confirmed);
    expect(find.textContaining('decided alone on the test side: Own request accepted'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('What needs you lists the own request only while nobody else can decide it', (tester) async {
    final (_, workspace) = await _pump(tester, _sizes.first);
    final container = ProviderScope.containerOf(tester.element(find.byType(Scaffold).first));
    final keep = container.listen(attentionProvider, (_, _) {});
    addTearDown(keep.close);
    Future<List<String?>> listed() async {
      await tester.pumpAndSettle();
      return [for (final a in await container.read(attentionProvider.future)) if (a.record == 'deal-1') a.record];
    }

    expect(await listed(), ['deal-1']);

    workspace.otherMembers.add(_member('member-2', owner: true));
    container.read(invalidationLookupProvider)('members').providers.forEach(container.invalidate);
    expect(await listed(), isEmpty);
  });

  testWidgets('a rule for two people stays as it is and is said to be short', (tester) async {
    await _pump(tester, _sizes.first, required: 2);
    await _openAlerts(tester);
    expect(_accept, findsNothing);
    expect(_says('2 approvals, but nobody can approve'), findsOneWidget);
    expect(_withdraw, findsOneWidget);
  });

  testWidgets('a payment for a paused person waits for them: named, said, and taken back', (tester) async {
    final (events, workspace) = await _pump(tester, _sizes.first);
    events.events[0] = _payment;
    await workspace.updateMemberStatus('member-3', MemberStatus.paused);
    final container = ProviderScope.containerOf(tester.element(find.byType(Scaffold).first));
    for (final table in ['members', 'events']) {
      container.read(invalidationLookupProvider)(table).providers.forEach(container.invalidate);
    }
    await tester.pumpAndSettle();
    await _openAlerts(tester);
    expect(_accept, findsNothing, reason: 'the owner does not answer for a person with an account');
    expect(_says('Waiting for: Bo'), findsOneWidget);
    expect(_says('is not active at the moment'), findsOneWidget);
    expect(_says('nobody can'), findsNothing);
    await _tap(tester, _withdraw);
    await _tap(tester, find.byKey(const ValueKey('request-withdraw-confirm')));
    expect(events.events.single.status, EventStatus.withdrawn);
    expect(tester.takeException(), isNull);
  });

  testWidgets('decided by somebody meanwhile: said, and the list shows the decision', (tester) async {
    final (events, _) = await _pump(tester, _sizes.first, others: [_member('member-2', owner: true)]);
    await _openAlerts(tester);
    events.events[0] = events.events[0].copyWith(status: EventStatus.rejected);
    await _tap(tester, _withdraw);
    await _tap(tester, find.byKey(const ValueKey('request-withdraw-confirm')));
    expect(find.byType(SnackBar), findsOneWidget);
    expect(find.textContaining('Withdrawn: '), findsNothing);
    expect(events.events.single.status, EventStatus.rejected);
    expect(_withdraw, findsNothing, reason: 'the list was read again');
  });

  testWidgets('a withdrawal that failed: trying again sends the same request id', (tester) async {
    final (events, _) = await _pump(tester, _sizes.first, others: [_member('member-2', owner: true)]);
    await _openAlerts(tester);
    events.unreachable = true;
    await _tap(tester, _withdraw);
    await _tap(tester, find.byKey(const ValueKey('request-withdraw-confirm')));
    expect(find.byType(SnackBar), findsOneWidget, reason: 'the failure is said');
    expect(events.events.single.status, EventStatus.pending);

    events.unreachable = false;
    await _tap(tester, _withdraw);
    await _tap(tester, find.byKey(const ValueKey('request-withdraw-confirm')));
    expect(events.events.single.status, EventStatus.withdrawn);
    expect(events.withdrawnWith, hasLength(2));
    expect(events.withdrawnWith.toSet(), hasLength(1), reason: 'one step, asked for twice');
  });

  testWidgets('who decides cannot be read: said on the own request, and read again', (tester) async {
    final (events, _) = await _pump(
      tester,
      _sizes.first,
      others: [_member('member-2', owner: true)],
      repository: _Events()..failOverview = true,
    );
    await _openAlerts(tester);
    final retry = find.descendant(of: _record, matching: find.byKey(const ValueKey('inline-banner-action')));
    expect(retry, findsOneWidget);
    expect(_accept, findsNothing);
    events.failOverview = false;
    await _tap(tester, retry);
    expect(_says('Waiting for: Ana'), findsOneWidget);
  });

  testWidgets('a second owner joins: the next look no longer offers the decision', (tester) async {
    final (_, workspace) = await _pump(tester, _sizes.last);
    await _openAlerts(tester);
    expect(_accept, findsOneWidget);
    workspace.otherMembers.add(_member('member-2', owner: true));
    final container = ProviderScope.containerOf(tester.element(find.byType(Scaffold).first));
    for (final provider in container.read(invalidationLookupProvider)('members').providers) {
      container.invalidate(provider);
    }
    await tester.pumpAndSettle();
    expect(_accept, findsNothing);
    await openWaitingForOthers(tester);
    expect(_says('Waiting for: Ana'), findsOneWidget);
  });

  testWidgets('in the proposal sheet the owner alone decides it there, and the prices follow', (tester) async {
    final money = DemoMoney()
      ..negotiations['member-3'] = PriceNegotiation(
        defaultFeeCents: 22000,
        defaultOverageFeeCents: 1200,
        pending: NegotiationDeal(feeCents: 18000, validFrom: DateTime(2027), status: 'pending'),
      );
    final (events, _) = await _pump(tester, const Size(800, 2200), money: money);
    await goToRoute(tester, '/members');
    await openSheet(tester, 'Bo');
    await _tap(tester, find.byKey(const ValueKey('member-negotiation-member-3')));
    expect(_says('Waiting since '), findsOneWidget);
    await _tap(tester, find.byKey(const ValueKey('request-decide-deal-1')));
    expect(find.byType(DecideOwnRequestDialog), findsOneWidget);
    await _tap(tester, find.byKey(const ValueKey('request-decide-accept')));
    expect(events.events.first.status, EventStatus.confirmed);
    expect(find.byKey(const ValueKey('negotiation-sheet-pending')), findsNothing, reason: 'the sheet closed');
  });

  testWidgets('the own request decided already on another device is done here too, not an error', (tester) async {
    final money = DemoMoney()
      ..negotiations['member-3'] = PriceNegotiation(
        defaultFeeCents: 22000,
        defaultOverageFeeCents: 1200,
        pending: NegotiationDeal(feeCents: 18000, validFrom: DateTime(2027), status: 'pending'),
      );
    final (events, _) = await _pump(tester, const Size(800, 2200), money: money);
    await goToRoute(tester, '/members');
    await openSheet(tester, 'Bo');
    await _tap(tester, find.byKey(const ValueKey('member-negotiation-member-3')));
    events.decidedMeanwhile = true;
    await _tap(tester, find.byKey(const ValueKey('request-decide-deal-1')));
    await _tap(tester, find.byKey(const ValueKey('request-decide-accept')));
    expect(find.text(AppLocalizationsEn().requestDecideFailed), findsNothing);
    expect(find.textContaining('Accepted: '), findsNothing, reason: 'what was asked for is not claimed');
    expect(find.text(AppLocalizationsEn().refusalAlreadyDecided), findsOneWidget);
    expect(find.byKey(const ValueKey('negotiation-sheet-pending')), findsNothing, reason: 'the sheet closed');
  });
}
