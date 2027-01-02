// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:flutter/widgets.dart';
import 'package:go_router/go_router.dart';

import '../../../core/navigation/list_detail_route.dart';
import '../../../core/navigation/record_addresses.dart';
import '../../../core/navigation/routes.dart';
import '../domain/party_roles_from_json.dart';
import '../domain/session_notice_from_json.dart';
import '../domain/sole_decision_from_json.dart';
import '../domain/workspace_event.dart';
import 'link_answer_line.dart';
import 'void_goods_lines.dart';

/// Where the row of [event] leads, or null when it leads nowhere: #4136 —
/// the notice that a payment could not be checked opens the account of the
/// member who pays it (named in its payload, never its subject); #4294 — the low-stock notice
/// opens the Reorder page, where what is low is listed with what to order.
@visibleForTesting
String? eventDestination(WorkspaceEvent event) =>
    switch ((event.type, event.payload['member_id'])) {
      (EventType.paymentAttemptUnreadable, final String member)
          when member.isNotEmpty =>
        '/invoices/customer/${Uri.encodeComponent(member)}',
      // the order that a cancelled credit note opened again
      (EventType.invoiceVoid, _) when orderOpenAgainIn(event) != null => Routes.moneyOrder(orderOpenAgainIn(event)!.orderId),
      (EventType.stockLow, _) => '/stock/reorder',
      // #4295 — the overdue count notice opens the cycle counts, where the open task is.
      (EventType.stockCountOverdue, _) => '/stock/cycle-counts',
      // #4168 — the link notice opens the links asked of this business.
      (EventType.billingPartyLinkRequested || EventType.partyLinkRequested, _) =>
        linkAnswerDestination(event) ?? '/settings/customer-links',
      // the settings of the business, where the link is replaced
      (EventType.whatsappLinkBroken || EventType.businessRest, _) => '/workspace-settings',
      // #3855 — the suppliers, where the link is seen and changed.
      (EventType.supplierPartyLink, _) => '/money/suppliers',
      // who left, with what is still open there
      (EventType.memberLeft, _) => '/members/${Uri.encodeComponent(event.subjectMemberId)}',
      // #4690 — the teachers first when one was left, else the suppliers.
      (EventType.memberRolesLeft, _) when RolesLeft.fromJson(event.payload).teachers.isNotEmpty =>
        '/sessions/practitioners',
      (EventType.memberRolesLeft, _) => '/money/suppliers',
      // the document that was decided, which lists every decision taken alone on it
      (EventType.soleDecision, _) when SoleDecisionNotice.fromJson(event.payload).purchaseId.isNotEmpty =>
        '/money/purchases/doc/${Uri.encodeComponent(SoleDecisionNotice.fromJson(event.payload).purchaseId)}',
      // #3639 -- a session notice opens Classes on the session it speaks about.
      (EventType.sessionBooked || EventType.sessionReminder || EventType.sessionPlaceOffered || EventType.sessionCalledOff ||
              EventType.sessionMoved || EventType.sessionRequestAccepted || EventType.sessionRequestDeclined,
          _) when noticeSessionIdOf(event) != null =>
        '/sessions/book?session=${Uri.encodeQueryComponent(noticeSessionIdOf(event)!)}',
      // What whoever teaches is told opens the session's people, where the change is seen.
      (EventType.sessionBookedLate || EventType.sessionCancelledLate || EventType.sessionBelowMinimum, _)
          when noticeSessionIdOf(event) != null =>
        Routes.sessionRosterOf(Uri.encodeComponent(noticeSessionIdOf(event)!)),
      // What a practitioner is told of a room opens that reservation among their own rooms.
      (EventType.sessionRoomReserved || EventType.sessionRoomMoved, _) => switch (noticedRoomOf(event)) {
        (:final reservationId?, :final startsAt, endsAt: _) => Routes.sessionMyRoomsOn(reservationId, startsAt),
        _ => Routes.sessionMyRooms,
      },
      // Whoever was linked to a teacher finds their classes on their own day list; a link taken back leads nowhere.
      (EventType.sessionTeacherAccount, _) when teacherAccountOf(event).linked => Routes.sessionRoster,
      // time away opens that absence, with the sessions it touches
      (EventType.memberAbsence, _) when askedAbsenceIdOf(event) != null => Routes.absenceOf(askedAbsenceIdOf(event)!),
      // A pass that ends soon opens what the person holds, where it is renewed.
      (EventType.sessionPassEnding, _) => Routes.sessionHoldings,
      _ => null,
    };

/// What tapping the row of [event] does: opens [eventDestination], if any.
VoidCallback? eventTap(BuildContext context, WorkspaceEvent event) =>
    switch (eventDestination(event)) {
      final to? when namesRecord(to) => () => openRecordFrom(context, to),
      final to? => () => context.push(to),
      null => null,
    };
