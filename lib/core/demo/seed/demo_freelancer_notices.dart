// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What the Demo's inbox holds about Kessler Conseil and the links between the Demo's businesses: a payment a customer
// declared, a link that was asked, and the answer to one.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show isoDay, yearMonth;

import '../../../features/events/domain/workspace_event.dart';
import '../data/fake_business_links.dart';
import '../demo_dataset.dart';
import '../demo_fixture.dart';
import '../demo_space_ids.dart';

/// The payment of [cents] that [customer] declared on [day] and the business has not confirmed.
WorkspaceEvent demoDeclaredPayment(String id, String customer, DateTime day, {required int cents, required ({String id, String number}) invoice}) => WorkspaceEvent(
  id: id,
  workspaceId: demoFreelancerSpaceId,
  type: EventType.payment,
  action: EventAction.submitted,
  actorMemberId: customer,
  subjectMemberId: customer,
  payload: {
    'amount_cents': cents,
    'note': '',
    'method': '',
    'paid_on': isoDay(day),
    'period': yearMonth(day.year, day.month),
    'claim': [
      {'invoice_id': invoice.id, 'number': invoice.number},
    ],
  },
  status: EventStatus.pending,
  createdAt: day,
);

/// A link asked of a business tells it in the inbox: its owner the actor and the subject, as the server tells it.
/// The Demo's businesses that can be asked with an owner to tell are the two of Ada: the reference business and the
/// practice. [at] is when it was asked, the Demo's now without it.
void demoTellLinkAsked(
  DemoFixture fixture,
  String targetWorkspaceId,
  String noticeId,
  String linkId,
  String type, {
  DateTime? at,
}) {
  if (targetWorkspaceId != demoPracticeSpaceId && targetWorkspaceId != demoFirstSpaceId) return;
  final owner = (workspaceId: targetWorkspaceId, memberId: demoCast.first.memberId);
  _tell(fixture, owner, noticeId, type, {'link': linkId}, at: at);
}

/// One notice in the business that asked, ended when it is written: an answer, no task. A seeded link names nobody to
/// tell.
void demoTellLinkAnswered(DemoFixture fixture, FakeLinkAnswer answer, String type) {
  final by = answer.by;
  if (by == null) return;
  _tell(fixture, (workspaceId: answer.asker, memberId: by.memberId), 'demo-link-answer-${answer.linkId}', type, {
    'answered_link': answer.linkId,
    'subject_kind': answer.subjectKind,
    'answer': answer.state.name,
    'ended': answer.state.name,
  });
}

/// The notice of a link that was answered or withdrawn ends.
void demoEndLinkNotice(DemoFixture fixture, String noticeId, String ended) {
  final events = fixture.events.events;
  for (var i = 0; i < events.length; i++) {
    if (events[i].id == noticeId) events[i] = events[i].copyWith(payload: {...events[i].payload, 'ended': ended});
  }
}

/// Writes one notice of the [type] in the inbox of the business and for the member [to] names; [at] is when, the Demo's now
/// without it.
void _tell(
  DemoFixture fixture,
  ({String workspaceId, String memberId}) to,
  String id,
  String type,
  Map<String, Object?> payload, {
  DateTime? at,
}) => fixture.events.events.add(
  WorkspaceEvent(
    id: id,
    workspaceId: to.workspaceId,
    type: EventType.fromDb(type),
    action: EventAction.created,
    actorMemberId: to.memberId,
    subjectMemberId: to.memberId,
    payload: payload,
    status: EventStatus.applied,
    createdAt: at ?? fixture.seededAt,
  ),
);
