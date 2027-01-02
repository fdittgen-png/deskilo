// SPDX-License-Identifier: AGPL-3.0-or-later
//
// One workspace event in the Alerts feed: its line, when, how the money moved, the validation trail and the quorum's
// progress, and its outcome. Apart from the screen so the feed's page lays out its parts and this draws one row.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/theme/app_typography.dart';
import '../../../../core/time/clock.dart' show clockProvider;
import '../../../money/presentation/payment_method_labels.dart';
import '../../domain/event_decision.dart';
import '../../domain/event_payload_from_json.dart';
import '../../domain/validation_policy.dart';
import '../../domain/workspace_event.dart';
import '../../providers/member_left_seam.dart';
import '../event_destination.dart';
import '../event_lines.dart';
import '../event_person_name.dart';
import '../event_when.dart';
import 'event_feed_facts.dart';
import 'events_filter_bar.dart';
import 'validation_trail.dart';
import 'waiting_request.dart';

/// One event of the feed; [count] above one folds its repeats into one line.
class EventFeedTile extends ConsumerWidget {
  const EventFeedTile({
    super.key,
    required this.event,
    required this.unread,
    required this.facts,
    this.count = 1,
  });

  final WorkspaceEvent event;
  final bool unread;
  final EventFeedFacts facts;
  final int count;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final line = eventLine(l10n, event, facts.names, facts.targets, facts.currency, format: ref.watch(appFormatProvider));
    final when = eventWhen(event, ref.watch(appFormatProvider), now: ref.read(clockProvider).now());
    final decisions = facts.decisions[event.id] ?? const <EventDecision>[];
    // #636 -- an auto-settled deletion (#629) is a rule firing, not a colleague agreeing: the server stamps
    // `payload.auto_validated` on exactly those events, and the line says so with the pending card's `· suffix`.
    final autoValidated = event.payload['auto_validated'] == true ? l10n.eventAutoValidated : null;
    // #154 -- how the money moved; a payload without a known method (pre-#154, '' = not specified, a newer wire
    // name) renders no method line.
    final method = event.type == EventType.payment
        ? paymentMethodLabelOf(l10n, event.payload['method'] as String?)
        : null;
    // Quorum progress stays neutral: it only renders while the event is pending, i.e. before the quorum is
    // satisfied (#196).
    final progress = eventQuorumProgress(l10n, event, decisions, facts.policies);
    return ListTile(
      key: ValueKey('event-${event.id}'),
      onTap: eventTap(context, event),
      leading: Icon(_eventIcon(event)),
      title: Text(
        count > 1 ? l10n.eventLineRepeated(line, count) : line,
        style: unread ? const TextStyle().emphasised : null,
      ),
      subtitle: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(autoValidated == null ? when : '$when · $autoValidated'),
          if (method != null) Text(method),
          ValidationTrail(
            decisions: decisions,
            names: facts.names,
            sequential: policyFor(event.type.dbName, facts.policies).sequential,
            subjectLeft: event.subjectLeft,
          ),
          if (progress != null) Text(progress),
          if (event.isPending) WaitingRequest(event: event, line: line),
          if (event.type == EventType.memberLeft)
            ?ref.watch(memberLeftActionProvider)?.call(
              event.subjectMemberId,
              eventPersonName(l10n, facts.names, event.subjectMemberId),
            ),
        ],
      ),
      // #196 -- semantic outcome trailing: pending waits, applied/confirmed succeeded (green), rejected failed (red).
      // Expired events carry no outcome mark.
      trailing: eventOutcomeMark(context, event.status),
    );
  }
}

IconData _eventIcon(WorkspaceEvent event) {
  if (event.type == EventType.reservation) {
    return event.action == EventAction.cancelled ? Icons.event_busy : Icons.event_seat;
  }
  const icons = <EventType, IconData>{
    EventType.payment: Icons.payments_outlined,
    EventType.expense: Icons.receipt_long_outlined,
    EventType.adjustment: Icons.tune,
    EventType.serviceCharge: Icons.room_service_outlined,
    EventType.quota: Icons.hourglass_top_outlined,
    EventType.memberJoin: Icons.person_add_alt,
    EventType.spaceReservation: Icons.meeting_room_outlined,
    EventType.roleChange: Icons.admin_panel_settings_outlined,
    EventType.invoicePayment: Icons.price_check_outlined,
    EventType.reservationDelete: Icons.delete_outline,
    EventType.invoiceWriteoff: Icons.money_off_csred_outlined,
    EventType.invoiceReminder: Icons.notification_important_outlined,
    EventType.invoiceIssued: Icons.receipt_outlined,
    EventType.priceNegotiation: Icons.handshake_outlined,
    EventType.expenseSchedule: Icons.event_repeat_outlined,
    EventType.expenseRepartition: Icons.call_split,
    EventType.usageCorrection: Icons.timelapse_outlined,
    EventType.usageRecordDelete: Icons.playlist_remove_outlined,
    EventType.paymentTermsChange: Icons.request_quote_outlined,
    EventType.leaseChange: Icons.request_quote_outlined,
    EventType.commitmentVariance: Icons.request_quote_outlined,
    EventType.invoiceIssue: Icons.receipt_long_outlined,
    EventType.invoiceVoid: Icons.cancel_presentation_outlined,
    EventType.refund: Icons.undo_outlined,
    EventType.memberStatusChange: Icons.person_off_outlined,
    EventType.memberLeft: Icons.person_off_outlined,
    EventType.subscriptionChange: Icons.percent_outlined,
    EventType.matrixChange: Icons.admin_panel_settings_outlined,
    EventType.badgeSecurityAlert: Icons.security_outlined,
    EventType.privacyIncident: Icons.privacy_tip_outlined,
    EventType.settlementReview: Icons.rule_outlined,
    EventType.kioskDevice: Icons.tablet_outlined,
    EventType.paymentInstructionsChange: Icons.account_balance_outlined,
    EventType.credentialChange: Icons.key_outlined,
    EventType.paymentAttemptUnreadable: Icons.sync_problem_outlined,
    EventType.stockCountOverdue: Icons.fact_check_outlined,
    EventType.stockLow: Icons.inventory_2_outlined,
    EventType.whatsappLinkBroken: Icons.link_off_outlined,
    EventType.businessRest: Icons.pause_circle_outline,
    EventType.einvoiceOutcomeUnknown: Icons.mark_email_unread_outlined,
    EventType.billingPartyLinkRequested: Icons.link_outlined, EventType.supplierPartyLink: Icons.link_outlined,
    EventType.purchaseTaxQualified: Icons.receipt_long_outlined, EventType.purchaseHoldEnded: Icons.receipt_long_outlined, EventType.soleDecision: Icons.person_outlined, EventType.sessionBooked: Icons.event_available_outlined, EventType.sessionReminder: Icons.alarm_outlined, EventType.sessionPlaceOffered: Icons.event_seat_outlined, EventType.sessionRoomReserved: Icons.meeting_room_outlined, EventType.sessionRoomMoved: Icons.edit_calendar_outlined, EventType.sessionTeacherAccount: Icons.manage_accounts_outlined, EventType.sessionCalledOff: Icons.event_busy_outlined, EventType.sessionMoved: Icons.edit_calendar_outlined, EventType.sessionBookedLate: Icons.person_add_alt_outlined, EventType.sessionCancelledLate: Icons.person_remove_outlined, EventType.sessionBelowMinimum: Icons.group_off_outlined, EventType.sessionPassEnding: Icons.card_membership_outlined, EventType.sessionRequestAccepted: Icons.event_available_outlined, EventType.sessionRequestDeclined: Icons.event_busy_outlined, EventType.sessionJoinRequest: Icons.how_to_reg_outlined, EventType.sessionRoomReservation: Icons.meeting_room_outlined, EventType.sessionLateCheckIn: Icons.how_to_reg_outlined, EventType.sessionSubstitute: Icons.person_search_outlined, EventType.memberAbsence: Icons.event_busy_outlined,
  };
  return icons[event.type] ?? Icons.info_outline;
}
