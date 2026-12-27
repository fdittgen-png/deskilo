// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The Demo's rule on one's own request with its real people, roles and activity log, as the server keeps it: beside
// others who can decide, the owner's price deal waits and names them; a rule for two people stays one for two; once
// nobody else can, the owner decides it and the log holds that one entry; a request taken back changes nothing.
import 'package:deskilo/app/app.dart';
import 'package:deskilo/core/codes/dk_code.dart';
import 'package:deskilo/core/codes/pg_code.dart';
import 'package:deskilo/core/demo/data/event_repository.dart';
import 'package:deskilo/core/demo/demo_link.dart';
import 'package:deskilo/features/events/domain/event_repository.dart';
import 'package:deskilo/features/events/domain/validation_policy.dart';
import 'package:deskilo/features/events/domain/workspace_event.dart';
import 'package:deskilo/features/events/providers/event_providers.dart';
import 'package:deskilo/features/money/providers/money_providers.dart';
import 'package:deskilo/features/workspace/domain/member.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import '../../helpers/demo_journey.dart';

/// The refusal [code] of the server.
Matcher _refuses(String code) => throwsA(isA<PostgrestException>().having((e) => e.code, 'code', code));

/// Opens the Demo's main space as its owner.
Future<ProviderContainer> _open(WidgetTester tester) async {
  tester.view.physicalSize = const Size(1280, 900);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final journey = DemoJourney.start();
  addTearDown(journey.dispose);
  journey.root
      .read(pendingDemoLinkProvider.notifier)
      .hold(DemoLink.parse({'space': 'pezenas', 'persona': 'owner', 'to': '/money/purchases'}));
  await tester.pumpWidget(UncontrolledProviderScope(container: journey.root, child: const DeskiloRoot()));
  for (var i = 0; i < 15; i++) {
    await tester.pump(const Duration(milliseconds: 150));
  }
  return ProviderScope.containerOf(tester.element(find.byType(DeskiloApp)));
}

/// The rule for price deals: [required] people.
Future<void> _rule(EventRepository events, int required) => events.upsertValidationPolicy(
  ValidationPolicy(
    workspaceId: 'ws-1',
    eventType: 'price_negotiation',
    requiredCount: required,
    adminsMayValidate: true,
    eligibleAdminIds: const [],
    ownerRequired: false,
  ),
);

void main() {
  testWidgets('the owner decides their own price deal only while nobody else can', (tester) async {
    final app = await _open(tester);
    final events = app.read(eventRepositoryProvider);
    final terms = app.read(commercialTermsProvider);
    final spaces = app.read(workspaceRepositoryProvider);
    final me = (await app.read(myMemberProvider.future))!.id;
    final others = [
      for (final m in await spaces.fetchMembers('ws-1'))
        if (m.id != me && m.status == MemberStatus.active) m,
    ];
    final subject = others.firstWhere((m) => !m.isAdmin && !m.isOwner).id;
    Future<WorkspaceEvent> proposed() async {
      await terms.proposePriceNegotiation(memberId: subject, feeCents: 18000);
      return (await events.fetchEvents('ws-1')).firstWhere(
        (e) => e.isPending && e.type == EventType.priceNegotiation && e.subjectMemberId == subject,
      );
    }

    Future<List<WorkspaceEvent>> alone() async => [
      for (final e in await events.fetchEvents('ws-1'))
        if (e.type == EventType.soleDecision && e.payload['event_id'] != null) e,
    ];

    // a rule for one person: another one decides, and is named
    await _rule(events, 1);
    final first = await proposed();
    final beside = (await events.fetchDecisionOverview('ws-1')).requests[first.id]!;
    expect((beside.alone, beside.short, beside.canWithdraw), (false, false, true));
    expect(beside.waits.who, isNotEmpty);
    await expectLater(events.respond(first.id, accept: true), _refuses(PgCode.insufficientPrivilege));
    expect(await alone(), isEmpty, reason: 'a refusal leaves no entry');

    for (final m in others) {
      await spaces.updateMemberStatus(m.id, MemberStatus.paused);
    }

    // two people stay two people, and the rule is said to be short
    await _rule(events, 2);
    final forTwo = (await events.fetchDecisionOverview('ws-1')).requests[first.id]!;
    expect((forTwo.alone, forTwo.short, forTwo.required), (false, true, 2));
    await expectLater(events.respond(first.id, accept: true), _refuses(PgCode.insufficientPrivilege));

    // alone under a rule for one: decided, applied and recorded once
    await _rule(events, 1);
    final now = await events.fetchDecisionOverview('ws-1');
    expect((now.requests[first.id]!.alone, now.alone.contains(first.id)), (true, true));
    await events.respond(first.id, accept: true);
    expect((await terms.fetchPriceNegotiation(subject)).active?.feeCents, 18000);
    final entry = (await alone()).single;
    expect((entry.actorMemberId, entry.status, entry.payload['what']), (me, EventStatus.applied, 'request_accepted'));
    expect(entry.payload['event_type'], 'price_negotiation');
    expect(entry.payload.containsKey('amount_cents'), isFalse, reason: 'not everybody who reads the log reads deals');

    // somebody is back: the next one waits again
    for (final m in others) {
      await spaces.updateMemberStatus(m.id, MemberStatus.active);
    }
    final second = await proposed();
    expect((await events.fetchDecisionOverview('ws-1')).requests[second.id]!.alone, isFalse);
    expect(await alone(), hasLength(1));
  });

  testWidgets('a request about a person with an account waits for that person while they are a member', (tester) async {
    final app = await _open(tester);
    final events = app.read(eventRepositoryProvider) as FakeEventRepository;
    final spaces = app.read(workspaceRepositoryProvider);
    final me = (await app.read(myMemberProvider.future))!.id;
    final others = [
      for (final m in await spaces.fetchMembers('ws-1'))
        if (m.id != me && m.status == MemberStatus.active) m,
    ];
    final subject = others.firstWhere((m) => !m.isAdmin && !m.isOwner && !m.isManaged).id;
    for (final status in [MemberStatus.paused, MemberStatus.pending]) {
      for (final m in others) {
        await spaces.updateMemberStatus(m.id, status);
      }
      for (final type in [EventType.payment, EventType.reservation, EventType.serviceCharge, EventType.usageRecordDelete]) {
        final id = '${type.name}-${status.name}';
        events.events.add(
          WorkspaceEvent(
            id: id,
            workspaceId: 'ws-1',
            type: type,
            action: EventAction.submitted,
            actorMemberId: me,
            subjectMemberId: subject,
            reservationId: type == EventType.reservation ? id : null,
            payload: const {'amount_cents': 900},
            status: EventStatus.pending,
            createdAt: events.now(),
          ),
        );
        final read = (await events.fetchDecisionOverview('ws-1')).requests[id]!;
        expect((read.alone, read.short, read.away, read.waits.who.length), (false, false, true, 1), reason: id);
        await expectLater(events.respond(id, accept: true), _refuses(PgCode.insufficientPrivilege));
        // a booking's request ends with the booking, the others are taken back where they are listed
        if (type == EventType.reservation) {
          events.endBookingRequest(id);
        } else {
          await events.withdraw('ws-1', id, requestId: 'back-$id');
        }
        expect((await events.fetchEvent(id))!.status, EventStatus.withdrawn, reason: id);
      }
    }
  });

  testWidgets('who left is not waited for: the business decides, and the request keeps why they were not asked', (tester) async {
    final app = await _open(tester);
    final events = app.read(eventRepositoryProvider) as FakeEventRepository;
    final spaces = app.read(workspaceRepositoryProvider);
    final me = (await app.read(myMemberProvider.future))!.id;
    final others = [
      for (final m in await spaces.fetchMembers('ws-1'))
        if (m.id != me && m.status == MemberStatus.active) m,
    ];
    final subject = others.firstWhere((m) => !m.isAdmin && !m.isOwner && !m.isManaged).id;
    for (final m in others) {
      await spaces.updateMemberStatus(m.id, MemberStatus.exited);
    }
    for (final (type, yes) in [(EventType.payment, true), (EventType.serviceCharge, false)]) {
      events.events.add(
        WorkspaceEvent(
          id: type.name,
          workspaceId: 'ws-1',
          type: type,
          action: EventAction.submitted,
          actorMemberId: me,
          subjectMemberId: subject,
          payload: const {'amount_cents': 900},
          status: EventStatus.pending,
          createdAt: events.now(),
        ),
      );
      final read = (await events.fetchDecisionOverview('ws-1')).requests[type.name]!;
      expect((read.alone, read.short, read.away), (true, false, false), reason: 'nobody else is there to decide');
      await events.respond(type.name, accept: yes);
      final decided = (await events.fetchEvent(type.name))!;
      expect(decided.status, yes ? EventStatus.confirmed : EventStatus.rejected);
      expect(decided.payload['subject_left'], isTrue);
    }
  });

  testWidgets('a request is taken back by whoever asked, once, while nobody decided it', (tester) async {
    final app = await _open(tester);
    final events = app.read(eventRepositoryProvider);
    final terms = app.read(commercialTermsProvider);
    final me = (await app.read(myMemberProvider.future))!.id;
    final subject = (await app.read(workspaceRepositoryProvider).fetchMembers(
      'ws-1',
    )).firstWhere((m) => m.id != me && m.status == MemberStatus.active && !m.isAdmin && !m.isOwner).id;
    final before = (await terms.fetchPriceNegotiation(subject)).active?.feeCents;
    await terms.proposePriceNegotiation(memberId: subject, feeCents: 17000);
    final all = await events.fetchEvents('ws-1');
    final mine = all.firstWhere((e) => e.isPending && e.payload['fee_cents'] == 17000);

    await events.withdraw('ws-1', mine.id, requestId: 'back-1');
    expect((await events.fetchEvent(mine.id))!.status, EventStatus.withdrawn);
    final deal = await terms.fetchPriceNegotiation(subject);
    expect((deal.pending, deal.active?.feeCents), (null, before), reason: 'nothing changed');
    expect((await events.fetchDecisionOverview('ws-1')).requests.containsKey(mine.id), isFalse);

    // the answer was lost: the same step answers again, and another request never takes its id
    await events.withdraw('ws-1', mine.id, requestId: 'back-1');
    final theirs = all.where((e) => e.isPending && e.actorMemberId != me).firstOrNull;
    if (theirs != null) await expectLater(events.withdraw('ws-1', theirs.id, requestId: 'back-2'), _refuses(DkCode.dkn01));

    // decided meanwhile: said, and the decision stands
    final decided = all.firstWhere((e) => e.type == EventType.priceNegotiation && e.id == mine.id);
    await terms.proposePriceNegotiation(memberId: subject, feeCents: 16000);
    final next = (await events.fetchEvents('ws-1')).firstWhere((e) => e.isPending && e.payload['fee_cents'] == 16000);
    expect(next.id, isNot(decided.id));
    await expectLater(events.withdraw('ws-1', next.id, requestId: 'back-1'), _refuses(DkCode.dkg30));
  });
}
