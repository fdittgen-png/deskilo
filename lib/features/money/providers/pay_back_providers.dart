// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What is known of paying credit notes back: every part that was given back,
// and the payouts that wait for a second person.
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../events/domain/workspace_event.dart';
import '../../events/providers/event_providers.dart';
import '../application/invoice_action.dart';
import 'money_providers.dart';
import 'outstanding_attempts.dart';

/// Whether a payout of one credit note waits for a second person.
enum PayBackWait {
  /// None waits: the refund due can be paid back.
  none,

  /// One waits: no other is offered until it is decided.
  waiting,

  /// Not read yet.
  reading,

  /// It could not be read, so it is not known.
  unread,
}

/// The payouts read so far. What waits is spread over three reads (the match
/// of the credit note, its parts, and the requests to pay it back): one of them
/// that says a payout waits is enough, none waits only when all three were read.
class PayBackRead {
  const PayBackRead({
    required this.parts,
    required this.asked,
    required this.matchesWaiting,
    required this.isRead,
    required this.isFailed,
    required this.isRefreshing,
  });

  /// The recorded parts by credit note, the first day first.
  final Map<String, List<CreditNoteRefund>> parts;

  /// The payout asked for by credit note, not recorded before it is approved.
  final Map<String, CreditNoteRefund> asked;

  /// The documents whose match waits.
  final Set<String> matchesWaiting;

  /// Whether every read answered, one of them failed, or one is running.
  final bool isRead, isFailed, isRefreshing;

  /// Whether a payout of credit note [noteId] waits.
  PayBackWait waitOf(String noteId) {
    if (matchesWaiting.contains(noteId) ||
        asked.containsKey(noteId) ||
        (parts[noteId] ?? const []).any((p) => p.pending)) {
      return PayBackWait.waiting;
    }
    if (isFailed) return PayBackWait.unread;
    return isRead ? PayBackWait.none : PayBackWait.reading;
  }
}

/// The payouts that [events] ask for and nobody decided yet, by credit note. A
/// request that names no day is told with the day it was made.
Map<String, CreditNoteRefund> askedPayBacks(
  Iterable<WorkspaceEvent> events,
) => {
  for (final e in events)
    if (e.type == EventType.refund && e.status == EventStatus.pending)
      if (e.payload['invoice_id'] case final String noteId)
        noteId: CreditNoteRefund(
          invoiceId: noteId,
          amountCents: switch (e.payload['amount_cents']) {
            final num cents => cents.toInt().abs(),
            _ => 0,
          },
          paidAt: DateTime.tryParse('${e.payload['day'] ?? ''}') ?? e.createdAt,
          way: switch (e.payload['way']) {
            final String way => RefundWay.fromWire(way),
            _ => null,
          },
          pending: true,
        ),
};

/// What is known of paying credit notes back, now.
final payBackReadProvider = Provider.autoDispose<PayBackRead>((ref) {
  final matches = ref.watch(invoiceMatchesProvider);
  final parts = ref.watch(creditNoteRefundsProvider);
  final events = ref.watch(eventsProvider);
  final reads = [matches, parts, events];
  return PayBackRead(
    parts: parts.hasValue ? parts.requireValue : const {},
    asked: events.hasValue ? askedPayBacks(events.requireValue) : const {},
    matchesWaiting: {
      if (matches.hasValue)
        for (final m in matches.requireValue.values)
          if (m.pending) m.invoiceId,
    },
    isRead: reads.every((r) => r.hasValue),
    isFailed: reads.any((r) => r.hasError),
    isRefreshing: reads.any((r) => r.isLoading),
  );
});

/// The payouts that were sent and whose answer is not known, by credit note: a
/// form opened again by the account that sent one goes on with its request.
final outstandingPayBacksProvider =
    outstandingAttemptsProvider<InvoiceActionAttempt>();
