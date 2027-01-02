// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The inventory of What needs you, kept complete. Every kind of open work the
// design lists is a row here: in, naming the source the app registers for it,
// or out, with the reason it is not on the list. Every event type is
// classified: a decision (its pending events are lines), a condition read by
// a source (the condition stays on the list after its notice is read), or a
// notice only. A source registered without a row, a row naming no source, or
// a new event type nobody classified fails here, so the list cannot quietly
// fall behind the features that make work. Every decision has a question that
// says what is decided.
import 'dart:io';

import 'package:deskilo/app/attention_decision_words.dart';
import 'package:deskilo/core/l10n/context_l10n.dart';
import 'package:deskilo/features/events/domain/workspace_event.dart';
import 'package:deskilo/features/money/application/receivables_answers.dart';
import 'package:deskilo/features/workspace/providers/attention_sources.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/mock_providers.dart';

/// A row of the inventory: on the list through [source], or left out for
/// [reason].
typedef _Row = ({String? source, String? reason});

/// On the list, through the registered source [id].
_Row _in(String id) => (source: id, reason: null);

/// Left out, and why.
_Row _out(String reason) => (source: null, reason: reason);

/// The inventory, by the ids of the design (the issue that rebuilds What
/// needs you), and the lines that were there before it under their own names.
final Map<String, _Row> _inventory = {
  // The lines that were there before the inventory.
  'decisions': _in('events'),
  'admit': _in('members'),
  'heldBack': _in('features'),
  'setup': _in('setup'),
  'language': _in('language'),
  'reversals': _in('reversals'),
  // Money.
  'M1': _in('invoicing'),
  'M1-rentals': _in('rentals'),
  'M2': _in('purchaseApprovals'),
  'M3': _out(
    'the To pay sheet is not a registered route, and paying and releasing '
    'a held bill need two permissions that pair with different guards',
  ),
  'M4': _in('settlementReviews'),
  'M5': _in('eInvoiceInbox'),
  'M5-linked': _in('linkedInvoices'),
  'M6': _in('bankLines'),
  'M7': _in('vatReturns'),
  'M7-unconfirmed': _out(
    'a submission left unconfirmed is read only by the submit sheet of one '
    'return; no route shows that count',
  ),
  'M8': _out(
    'late deposits show only inside the Payments to match dialog: no route, '
    'and settling one depends on the billing-manager check, not a permission',
  ),
  'M9': _in('accountingConnections'),
  'M10': _out(
    'the till offline review is read per till session on this device: no '
    'read for the whole business and no route',
  ),
  'M11': _in('openClassPlaces'),
  'M19': _in('customerKinds'),
  'M20': _in('paymentsLeftOpen'),
  'M12': _in('goodsProofs'),
  // What stopped halfway outside DesKilo.
  'M13': _in('cardPayments'),
  'M14': _in('tillSignatures'),
  'M15': _in('invoiceMails'),
  'M16': _in('orderMails'),
  'M17': _in('accountingTransfers'),
  'M18': _in('accountingUnclear'),
  // Stock.
  'S1': _in('stockLow'),
  'S2': _in('stockCounts'),
  'S3': _in('stockCountTasks'),
  'S4': _in('stockTransfers'),
  // People, privacy, classes.
  'P1': _in('rightsRequests'),
  'P2': _out(
    'the inquiries page is opened with its business as an argument: its '
    'address alone lands on /me, it is shown by role (owner or '
    'administrator) and no permission, and it counts unread messages, '
    'not inquiries without an answer',
  ),
  'P3': _in('linkRequests'),
  // The links whose changes ask since taking over by itself has a limit.
  'P3-limits': _in('supplierLinkLimits'),
  'P3-limits-customers': _in('customerLinkLimits'),
  // Somebody a WhatsApp group is no longer meant for.
  'P3-whatsapp': _in('whatsappLeavers'),
  // A connection with a business on another server that needs this side.
  'P3-servers': _in('otherServers'),
  'P3-servers-customers': _in('otherServerCustomers'),
  'P3-servers-orders': _in('otherServerOrders'),
  // A pending late check-in is a decision on its event.
  'P4': _in('events'),
  // The sessions nobody gives while the person who leads them is away.
  'P5': _in('openSessions'),
  // A notice about a class that did not arrive.
  'P6': _in('classNotices'),
  // One about a pass that ends, and one about a room.
  'P7': _in('passNotices'),
  'P8': _in('roomNotices'),
  // Installation and assistant.
  'I1': _out(
    'while the schema is behind, the schema gate sends every route but the '
    'Server screen to the update page, so What needs you never shows',
  ),
  'I2': _out(
    'the eligibility review is for the database administrator, a role of '
    'the installation: no workspace permission or route guard stands for it, '
    'and knowing it costs every person a server read',
  ),
  'I3': _in('assistantAccess'),
  'I4': _in('oldRecords'),
  // A joined server that refused a message, for the operator.
  'I5': _in('refusedStatuses'),
  // The member's own work in this business: the "Yours" section, last.
  'Y1': _in('placeOffers'),
  'Y2': _in('lostBookings'),
  'Y3': _in('myDocuments'),
  'Y4': _in('messageRequests'),
};

/// How an event type reaches What needs you.
sealed class _Event {
  const _Event();
}

/// Its pending events wait for a person's decision: one line each.
class _Decision extends _Event {
  const _Decision();
}

/// It tells of a condition that a source reads for as long as it lasts.
class _Condition extends _Event {
  const _Condition(this.source);
  final String source;
}

/// It only tells; nothing is decided on it, or no read of the client
/// keeps its condition ([why]).
class _Notice extends _Event {
  const _Notice([this.why = '']);
  final String why;
}

const _decision = _Decision();
const _notice = _Notice();

/// Every event type, classified.
const Map<EventType, _Event> _eventTypes = {
  EventType.reservation: _decision,
  EventType.payment: _decision,
  EventType.expense: _decision,
  EventType.adjustment: _Notice('nothing emits it'),
  EventType.serviceCharge: _decision,
  EventType.quota: _decision,
  EventType.roleChange: _decision,
  EventType.memberJoin: _decision,
  EventType.spaceReservation: _decision,
  EventType.invoicePayment: _decision,
  EventType.invoicePaymentReversed: _notice,
  EventType.reservationDelete: _decision,
  EventType.invoiceReminder: _notice,
  EventType.priceNegotiation: _decision,
  EventType.expenseSchedule: _decision,
  EventType.expenseRepartition: _decision,
  EventType.invoiceWriteoff: _decision,
  EventType.usageCorrection: _decision,
  EventType.usageRecordDelete: _decision,
  EventType.paymentTermsChange: _decision,
  EventType.invoiceIssue: _decision,
  EventType.invoiceVoid: _decision,
  EventType.refund: _decision,
  EventType.memberStatusChange: _decision,
  EventType.subscriptionChange: _decision,
  EventType.matrixChange: _decision,
  EventType.leaseChange: _decision,
  EventType.commitmentVariance: _decision,
  EventType.badgeSecurityAlert: _notice,
  EventType.paymentInstructionsChange: _notice,
  EventType.privacyIncident: _notice,
  EventType.settlementReview: _Condition('settlementReviews'),
  EventType.invoiceIssued: _notice,
  EventType.kioskDevice: _notice,
  EventType.credentialChange: _notice,
  EventType.paymentAttemptUnreadable: _Notice(
    'no client read lists the attempts that could not be read',
  ),
  EventType.stockCountOverdue: _Condition('stockCountTasks'),
  EventType.stockLow: _Condition('stockLow'),
  EventType.einvoiceOutcomeUnknown: _Notice(
    'no list of e-invoices that failed or whose outcome is unknown',
  ),
  EventType.billingPartyLinkRequested: _Condition('linkRequests'),
  EventType.supplierPartyLink: _notice,
  EventType.whatsappLinkBroken: _notice,
  EventType.businessRest: _notice,
  EventType.soleDecision: _notice,
  EventType.purchaseTaxQualified: _notice,
  EventType.purchaseHoldEnded: _notice,
  EventType.partyLinkRequested: _Condition('linkRequests'),
  EventType.memberRolesLeft: _notice,
  EventType.sessionBooked: _notice,
  EventType.sessionReminder: _notice,
  EventType.sessionPlaceOffered: _Condition('placeOffers'),
  EventType.sessionCalledOff: _notice,
  EventType.sessionMoved: _notice,
  EventType.sessionBookedLate: _notice,
  EventType.sessionCancelledLate: _notice,
  EventType.sessionBelowMinimum: _notice,
  EventType.sessionPassEnding: _notice,
  EventType.sessionRequestAccepted: _notice,
  EventType.sessionRequestDeclined: _notice,
  EventType.sessionRoomReserved: _notice,
  EventType.sessionRoomMoved: _notice,
  EventType.sessionTeacherAccount: _notice,
  EventType.sessionJoinRequest: _notice,
  EventType.sessionLateCheckIn: _decision,
  EventType.sessionSubstitute: _decision,
  EventType.memberAbsence: _decision,
  EventType.projectTime: _decision,
  EventType.sessionRoomReservation: _decision,
  EventType.unknown: _Notice('a type this build does not know'),
};

/// The ids of every source the app registers, as the test helpers wire them.
Set<String> _registered() {
  final container = ProviderContainer(overrides: standardTestOverrides());
  try {
    return {for (final s in container.read(attentionSourcesProvider)) s.id};
  } finally {
    container.dispose();
  }
}

void main() {
  test('every registered source is a row of the inventory, and every row '
      'marked in has a registered source', () {
    final registered = _registered();
    final named = {for (final row in _inventory.values) ?row.source};
    expect(
      registered.difference(named),
      isEmpty,
      reason: 'a source on the list with no row in the inventory',
    );
    expect(
      named.difference(registered),
      isEmpty,
      reason: 'a row marked in whose source is not registered',
    );
  });

  test('every row left out says why', () {
    for (final MapEntry(:key, :value) in _inventory.entries) {
      if (value.source != null) continue;
      expect(value.reason, isNotNull, reason: key);
      expect(value.reason!.trim(), isNotEmpty, reason: key);
    }
  });

  test('every decision asks a question that says what is decided, and nothing '
      'else does', () {
    const facts = (who: 'Ann', mine: false, amount: '1', what: 'Coffee');
    expect(
      {
        for (final type in EventType.values)
          if (decisionQuestion(englishL10n, type, facts) != null) type,
      },
      {
        for (final MapEntry(:key, :value) in _eventTypes.entries)
          if (value is _Decision) key,
      },
      reason: 'a decision without a question reads "Decide: Payment"; add '
          'it to attention_decision_words.dart',
    );
  });

  test('every event type is classified, and a condition names a registered '
      'source', () {
    expect(
      EventType.values.toSet().difference(_eventTypes.keys.toSet()),
      isEmpty,
      reason:
          'a new event type: say whether it is a decision, a condition '
          'a source reads, or a notice only',
    );
    final registered = _registered();
    for (final MapEntry(:key, :value) in _eventTypes.entries) {
      if (value case _Condition(:final source)) {
        expect(registered, contains(source), reason: key.name);
      }
    }
  });

  test('every entry of the invoicing "To do" has a sentence on the list', () {
    // The month's invoices are the "Invoice n members" line; every other
    // entry is worded by its kind's name in the screen's own switch.
    final screen = File(
      'lib/features/workspace/presentation/widgets/attention_lines.dart',
    ).readAsStringSync();
    for (final kind in TodoKind.values) {
      if (kind == TodoKind.invoiceTheMonth) continue;
      expect(screen, contains("'${kind.name}' =>"), reason: kind.name);
    }
  });
}
