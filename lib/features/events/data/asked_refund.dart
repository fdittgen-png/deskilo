// SPDX-License-Identifier: AGPL-3.0-or-later
import '../domain/workspace_event.dart';

/// A refund that an event asks for: on which document, how much, on which day
/// and by which way (as the server writes it), where the request names one.
typedef AskedRefund = ({String documentId, int amountMinor, DateTime day, String? way});

/// The refunds that [events] ask for and nobody decided yet. A request that
/// names no day has the day it was made.
List<AskedRefund> askedRefundsOf(Iterable<WorkspaceEvent> events) => [
  for (final e in events)
    if (e.type == EventType.refund && e.status == EventStatus.pending)
      if (e.payload['invoice_id'] case final String documentId)
        (
          documentId: documentId,
          amountMinor: e.payloadAmountMinor?.abs() ?? 0,
          day: DateTime.tryParse('${e.payload['day'] ?? ''}') ?? e.createdAt,
          way: switch (e.payload['way']) {
            final String way => way,
            _ => null,
          },
        ),
];

/// The invoices, by id, of which a further payment waits for its approval among [events]. The first payment of an
/// invoice waits as the match of that invoice and is not named here.
Set<String> furtherPaymentsOf(Iterable<WorkspaceEvent> events) => {
  for (final e in events)
    if (e.type == EventType.invoicePayment && e.status == EventStatus.pending)
      if ((e.payload['additional'], e.payload['invoice_id']) case (true || 'true', final String invoiceId)) invoiceId,
};
