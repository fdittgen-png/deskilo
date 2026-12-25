// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What keeps a credit note one credit note: its entries rest while the server
// is asked, and one whose answer is outstanding is remembered with its request.
import 'package:flutter/material.dart';

import '../../application/credit_note_choices.dart';
import '../../application/issue_credit_note.dart';
import '../../domain/credit_note_check.dart';
import '../../providers/outstanding_attempts.dart';
import '../widgets/linked_delivery.dart';

/// A credit note that was sent and whose answer is not known: the attempt with
/// its request id, what the check showed of it, and whether it goes straight to
/// a linked customer.
typedef OutstandingCreditNote = ({
  CreditNoteAttempt attempt,
  CreditNotePreview? figures,
  CreditNoteChoices choices,
  LinkedDeliveryChoice straight,
});

/// The outstanding credit notes by the id of their invoice: an invoice opened
/// again by the account that sent one continues the same attempt, never a new one.
final outstandingCreditNotesProvider = outstandingAttemptsProvider<OutstandingCreditNote>();

/// The [child] of a form; while [held] it takes no tap and no key, and with
/// [staysOpen] the task is not left either.
class CreditNoteHeld extends StatelessWidget {
  const CreditNoteHeld({
    super.key,
    required this.held,
    required this.child,
    this.staysOpen = false,
  });

  final bool held;
  final bool staysOpen;
  final Widget child;

  @override
  Widget build(BuildContext context) => PopScope<Object?>(
    canPop: !(held && staysOpen),
    child: ExcludeFocus(
      excluding: held,
      child: AbsorbPointer(absorbing: held, child: child),
    ),
  );
}
