// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The events' part of What needs you: each request waiting for MY decision,
// one line per event, from the read the alerts list shows. Built here, where
// the features are composed, so that neither the events nor the workspace
// imports the other for it (attention_wiring.dart registers it).
import '../../features/events/domain/event_payload_from_json.dart';
import '../../features/events/domain/workspace_event.dart';
import '../../features/events/providers/event_providers.dart';
import '../../features/workspace/domain/attention.dart';
import '../../features/workspace/providers/attention_sources.dart';

/// Which kind of work the decision on [event] is.
///
/// A payment awaiting confirmation delays cash that comes in, an expense
/// money that leaves; a join request delays a person. All are decisions, and
/// the design ranks them differently because what the delay costs is
/// different. The refund of a credit note is recorded as a payment of it,
/// and is money that leaves all the same.
AttentionKind _kindOf(WorkspaceEvent event) => switch (event.type) {
  EventType.invoicePayment when event.paysBack => AttentionKind.money,
  EventType.payment || EventType.invoicePayment || EventType.serviceCharge => AttentionKind.moneyIn,
  EventType.expense || EventType.adjustment || EventType.refund => AttentionKind.money,
  _ => AttentionKind.person,
};

/// The events awaiting my decision. `myPendingEventsProvider` already
/// applies the validation policy and the caller's own permissions, so the
/// source asks for no permission of its own and trims nothing twice. A join
/// request names the person asking, so the members' count of people asking
/// to join does not say them a second time; a payment a customer declared
/// names its event, so the invoicing "Confirm payments" count leaves it out.
final pendingDecisionsAttention = AttentionSource(
  id: 'events',
  reads: [
    eventsProvider,
    eventDecisionsProvider,
    validationPoliciesProvider,
    decisionOverviewProvider,
    myPendingEventsProvider,
  ],
  lines: (ref) async => [
    for (final event in await ref.watch(myPendingEventsProvider.future))
      Attention(
        kind: _kindOf(event),
        // what is asked: the payment of a credit note is a refund
        subject: (event.paysBack ? EventType.refund : event.type).dbName,
        action: AttentionAction.decide,
        waitingSince: event.createdAt,
        record: event.id,
        about: (
          memberId: event.subjectMemberId,
          amountMinor: event.payloadAmountMinor,
          on: event.payloadStart,
          what: event.askedFor,
        ), // #4825
        waits: {
          if (event.type == EventType.memberJoin)
            'member:${event.subjectMemberId}': event.createdAt,
          if (event.type == EventType.payment)
            'event:${event.id}': event.createdAt,
        },
      ),
  ],
);
