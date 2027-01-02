// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The Demo answers the actions on a member as the server does: who may pause somebody or change their subscription, whom
// it refuses, what waits for a decision and what follows it, whose account becomes a terminal and who gets a badge.
import 'package:deskilo/core/codes/dk_code.dart';
import 'package:deskilo/core/demo/demo_fixture.dart';
import 'package:deskilo/core/demo/demo_persona.dart';
import 'package:deskilo/core/demo/demo_session.dart';
import 'package:deskilo/core/validation/pending_validation.dart';
import 'package:deskilo/features/events/domain/workspace_event.dart';
import 'package:deskilo/features/workspace/domain/member.dart';
import 'package:deskilo/features/workspace/domain/member_term_change.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import '../../helpers/test_clock.dart';

/// A refusal of the server with [code].
Matcher _refusedWith(String code) => throwsA(isA<PostgrestException>().having((e) => e.code, 'code', code));

void main() {
  late ProviderContainer container;
  late DemoFixture fixture;

  /// The Demo seen as [persona], with no change of a member waiting for a decision but those of [confirmed].
  void open(DemoPersona persona, {Set<EventType> confirmed = const {}}) {
    container.read(demoSessionControllerProvider.notifier).viewAs(persona);
    fixture = container.read(demoSessionControllerProvider).fixture;
    final rule = fixture.events.policies.first;
    const kinds = {EventType.memberStatusChange, EventType.subscriptionChange};
    fixture.events.policies
      ..removeWhere((p) => kinds.any((k) => k.dbName == p.eventType))
      ..addAll([for (final kind in confirmed) rule.copyWith(eventType: kind.dbName)]);
  }

  Member person(String id) => fixture.workspaces.memberRow(id)!;

  /// An active member who is neither an owner, a co-owner nor a terminal, and not the viewer.
  Member ordinary() => fixture.workspaces.otherMembers.firstWhere(
    (m) => m.status == MemberStatus.active && !m.isOwner && !m.isKiosk && m.coOwner == CoOwnerStatus.none,
  );

  setUp(() => container = ProviderContainer());
  tearDown(() => container.dispose());

  test('an administrator pauses a member and changes the subscription; an ordinary member is refused', () async {
    open(DemoPersona.admin);
    final id = ordinary().id;
    await fixture.workspaces.updateMemberStatus(id, MemberStatus.paused);
    expect(person(id).status, MemberStatus.paused);
    await fixture.workspaces.updateMemberStatus(id, MemberStatus.active);
    await fixture.workspaces.requestMemberShare(id, 40, requestId: 'share-1');

    open(DemoPersona.member);
    final other = ordinary().id;
    await expectLater(fixture.workspaces.updateMemberStatus(other, MemberStatus.paused), _refusedWith(DkCode.dkn01));
    await expectLater(fixture.workspaces.updateMemberSubscription(other, 60), _refusedWith(DkCode.dkn01));
    await expectLater(fixture.workspaces.setMemberKiosk(other, isKiosk: true), _refusedWith(DkCode.dkn01));
    await expectLater(fixture.workspaces.issueMemberBadge('ws-1', other), _refusedWith(DkCode.dkn01));
    expect(person(other).status, MemberStatus.active);
  });

  test('who waits to be let in, or left and is taken back, is let in by the join decision', () async {
    open(DemoPersona.admin);
    final rule = fixture.events.policies.first;
    fixture.events.policies.removeWhere((p) => p.eventType == EventType.memberJoin.dbName);
    final id = ordinary().id;
    await fixture.workspaces.applyMemberStatus(id, MemberStatus.pending);
    for (final status in [MemberStatus.active, MemberStatus.paused, MemberStatus.exited]) {
      await expectLater(fixture.workspaces.updateMemberStatus(id, status), _refusedWith(DkCode.dkm02));
    }
    // no joining is confirmed: at once
    await fixture.workspaces.applyMemberStatus(id, MemberStatus.exited);
    await fixture.workspaces.updateMemberStatus(id, MemberStatus.active);
    expect(person(id).status, MemberStatus.active);
    // joining is confirmed: one request, which whoever asked does not decide
    fixture.events.policies.add(rule.copyWith(eventType: EventType.memberJoin.dbName));
    await fixture.workspaces.applyMemberStatus(id, MemberStatus.exited);
    await expectLater(
      fixture.workspaces.updateMemberStatus(id, MemberStatus.active),
      throwsA(isA<PendingValidationException>()),
    );
    expect(person(id).status, MemberStatus.pending);
    const kinds = {EventType.memberJoin, EventType.memberStatusChange};
    final asked = fixture.events.events.where((e) => e.isPending && e.subjectMemberId == id && kinds.contains(e.type));
    expect(asked.map((e) => e.type), [EventType.memberJoin]);
  });

  test('a declined return leaves the person as they were, an accepted one lets a new member in', () async {
    open(DemoPersona.admin);
    final rule = fixture.events.policies.first;
    fixture.events.policies
      ..removeWhere((p) => p.eventType == EventType.memberJoin.dbName)
      ..add(rule.copyWith(eventType: EventType.memberJoin.dbName));
    final all = [fixture.workspaces.myMember, ...fixture.workspaces.otherMembers];
    final owner = all.firstWhere((m) => m.isOwner).id;
    final id = ordinary().id;
    final others = fixture.workspaces.otherMembers;
    final at = others.indexWhere((m) => m.id == id);
    for (final accept in [false, true]) {
      others[at] = others[at].copyWith(isAdmin: true, status: MemberStatus.pending);
      fixture.events.events.add(
        WorkspaceEvent(
          id: 'return-$accept',
          workspaceId: fixture.events.workspaceId,
          type: EventType.memberJoin,
          action: EventAction.submitted,
          actorMemberId: owner,
          subjectMemberId: id,
          payload: const {'returning': true},
          status: EventStatus.pending,
          createdAt: kTestNow,
        ),
      );
      await fixture.events.respond('return-$accept', accept: accept);
      expect(person(id).status, accept ? MemberStatus.active : MemberStatus.exited);
      expect(person(id).isAdmin, !accept, reason: 'a right of before ends when they are let in');
    }
  });

  /// Sets whether joining is confirmed, by one yes, beside what [open] confirms.
  void joinConfirmed({required bool on}) {
    final rule = fixture.events.policies.first;
    fixture.events.policies.removeWhere((p) => p.eventType == EventType.memberJoin.dbName);
    if (on) fixture.events.policies.add(rule.copyWith(eventType: EventType.memberJoin.dbName));
  }

  /// The open requests about the membership of [id].
  List<WorkspaceEvent> openFor(String id) => [
    for (final e in fixture.events.events)
      if (e.isPending &&
          e.subjectMemberId == id &&
          const {EventType.memberJoin, EventType.memberStatusChange}.contains(e.type))
        e,
  ];

  for (final (join, status, joinSince, waitsAs) in const [
    (false, false, false, null),
    (true, false, true, EventType.memberJoin),
    (false, true, false, EventType.memberStatusChange),
    (true, true, true, EventType.memberJoin),
    (false, true, true, EventType.memberStatusChange),
  ]) {
    test('a return with joining confirmed: $join, later: $joinSince, a change of status confirmed: $status', () async {
      final confirmed = {if (status) EventType.memberStatusChange};
      open(DemoPersona.admin, confirmed: confirmed);
      joinConfirmed(on: join);
      final id = ordinary().id;
      final at = fixture.workspaces.otherMembers.indexWhere((m) => m.id == id);
      fixture.workspaces.otherMembers[at] = person(id).copyWith(isAdmin: true, status: MemberStatus.exited);
      final asked = fixture.workspaces.updateMemberStatus(id, MemberStatus.active);
      if (waitsAs == null) {
        await asked;
      } else {
        await expectLater(asked, throwsA(isA<PendingValidationException>()));
        expect(openFor(id).map((e) => e.type), [waitsAs]);
        expect(person(id).status, waitsAs == EventType.memberJoin ? MemberStatus.pending : MemberStatus.exited);
        expect(person(id).isAdmin, isTrue);
        open(DemoPersona.owner, confirmed: confirmed);
        joinConfirmed(on: joinSince);
        await fixture.events.respond(openFor(id).single.id, accept: true);
      }
      expect(openFor(id), isEmpty);
      expect(person(id).status, MemberStatus.active);
      expect(person(id).isAdmin, isFalse);
    });
  }

  test('a pause without a rule applies or is planned, and one entry tells the member its days', () async {
    open(DemoPersona.admin);
    final spaces = fixture.workspaces;
    final id = ordinary().id;
    final today = spaces.termToday;
    final from = DateTime(today.year, today.month, today.day + 10);
    await spaces.scheduleMemberPause(id, from, DateTime(today.year, today.month, today.day + 20), 'r-plain');
    final told = fixture.events.events.where((e) => e.type == EventType.memberStatusChange && e.subjectMemberId == id);
    expect(told.single.status, EventStatus.applied);
    expect(told.single.payload['until'], isNotNull);
  });

  test('a change of status is confirmed for nobody who waits: the request stays open and is declined', () async {
    const confirmed = {EventType.memberStatusChange};
    open(DemoPersona.admin, confirmed: confirmed);
    final id = ordinary().id;
    await expectLater(
      fixture.workspaces.updateMemberStatus(id, MemberStatus.paused),
      throwsA(isA<PendingValidationException>()),
    );
    await fixture.workspaces.applyMemberStatus(id, MemberStatus.pending);
    open(DemoPersona.owner, confirmed: confirmed);
    final request = openFor(id).single.id;
    await expectLater(fixture.events.respond(request, accept: true), _refusedWith(DkCode.dkm02));
    expect(openFor(id).single.id, request);
    expect(person(id).status, MemberStatus.pending);
    await fixture.events.respond(request, accept: false);
    expect(openFor(id), isEmpty);
    expect(person(id).status, MemberStatus.pending);
  });

  test('an owner is not paused, and who left is not either', () async {
    open(DemoPersona.admin);
    final all = [fixture.workspaces.myMember, ...fixture.workspaces.otherMembers];
    final owner = all.firstWhere((m) => m.isOwner).id;
    await expectLater(fixture.workspaces.updateMemberStatus(owner, MemberStatus.paused), _refusedWith(DkCode.dkn01));
    expect(person(owner).status, MemberStatus.active);
    final id = ordinary().id;
    await fixture.workspaces.applyMemberStatus(id, MemberStatus.exited);
    await expectLater(fixture.workspaces.updateMemberStatus(id, MemberStatus.paused), _refusedWith(DkCode.dkm01));
  });

  test('where such changes are confirmed they wait, asked twice stay one, and hold once agreed', () async {
    open(DemoPersona.admin, confirmed: const {EventType.memberStatusChange, EventType.subscriptionChange});
    final id = ordinary().id;
    final share = person(id).subscriptionPct;
    List<WorkspaceEvent> waiting(EventType type) => [
      for (final e in fixture.events.events)
        if (e.isPending && e.type == type && e.subjectMemberId == id) e,
    ];
    for (var i = 0; i < 2; i++) {
      await expectLater(
        fixture.workspaces.updateMemberStatus(id, MemberStatus.paused),
        throwsA(isA<PendingValidationException>()),
      );
    }
    await expectLater(
      fixture.workspaces.updateMemberSubscription(id, share == 40 ? 60 : 40),
      throwsA(isA<PendingValidationException>()),
    );
    expect(person(id).status, MemberStatus.active);
    expect(person(id).subscriptionPct, share);
    expect(waiting(EventType.subscriptionChange), hasLength(1));

    final pause = waiting(EventType.memberStatusChange).single;
    open(DemoPersona.owner, confirmed: const {EventType.memberStatusChange, EventType.subscriptionChange});
    await fixture.events.respond(pause.id, accept: true);
    expect(person(id).status, MemberStatus.paused);
  });

  test('a planned pause waits where it is confirmed, is carried out when accepted and dropped when declined', () async {
    const confirmed = {EventType.memberStatusChange};
    open(DemoPersona.admin, confirmed: confirmed);
    final spaces = fixture.workspaces;
    final id = ordinary().id;
    final today = spaces.termToday;
    final later = DateTime(today.year, today.month, today.day + 10);
    final end = DateTime(today.year, today.month, today.day + 20);

    /// Plans a pause from [from], has it decided and returns how its start and its end stand.
    Future<List<(DateTime, MemberTermState)>> decided(DateTime from, {required bool accept}) async {
      open(DemoPersona.admin, confirmed: confirmed);
      final before = spaces.memberTermChanges.length;
      final answer = await spaces.scheduleMemberPause(id, from, end, 'r-$before');
      expect(answer.state, MemberTermState.pending);
      final planned = spaces.memberTermChanges.skip(before);
      expect([for (final c in planned) c.state], [MemberTermState.pending, MemberTermState.pending]);
      expect(person(id).status, MemberStatus.active);
      final request = fixture.events.events.singleWhere((e) => e.isPending && e.payload['change_id'] == planned.first.id);
      expect(request.subjectMemberId, id);
      open(DemoPersona.owner, confirmed: confirmed);
      await fixture.events.respond(request.id, accept: accept);
      return [for (final c in spaces.memberTermChanges.skip(before)) (c.dueOn, c.state)];
    }

    expect(await decided(today, accept: false), [(today, MemberTermState.refused), (end, MemberTermState.refused)]);
    expect(person(id).status, MemberStatus.active);
    expect(await decided(later, accept: true), [(later, MemberTermState.scheduled), (end, MemberTermState.scheduled)]);
    expect(person(id).status, MemberStatus.active);
    expect(await decided(today, accept: true), [(today, MemberTermState.applied), (end, MemberTermState.scheduled)]);
    expect(person(id).status, MemberStatus.paused);
  });

  test('no owner and no co-owner becomes a terminal, also not one who is only named', () async {
    open(DemoPersona.owner);
    final id = ordinary().id;
    final row = fixture.workspaces.otherMembers.indexWhere((m) => m.id == id);
    for (final status in [CoOwnerStatus.passive, CoOwnerStatus.active]) {
      fixture.workspaces.otherMembers[row] = person(id).copyWith(coOwner: status);
      for (final kiosk in [true, false]) {
        await expectLater(
          fixture.workspaces.setMemberKiosk(id, isKiosk: kiosk),
          throwsA(isA<PostgrestException>()),
          reason: '$status $kiosk',
        );
      }
    }
    await expectLater(
      fixture.workspaces.setMemberKiosk(fixture.workspaces.myMember.id, isKiosk: true),
      throwsA(isA<PostgrestException>()),
    );
  });
}
