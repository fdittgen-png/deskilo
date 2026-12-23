// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What keeps a credit note one credit note: its entries rest while the server
// is asked, and one whose answer is outstanding is remembered with its request.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../application/credit_note_choices.dart';
import '../../application/issue_credit_note.dart';
import '../../domain/credit_note_check.dart';

/// A credit note that was sent and whose answer is not known: the attempt with
/// its request id, and what the check showed of it.
typedef OutstandingCreditNote = ({
  CreditNoteAttempt attempt,
  CreditNotePreview? figures,
  CreditNoteChoices choices,
});

/// The outstanding credit notes by the id of their invoice, kept while the app
/// runs: an invoice opened again continues the same attempt, never a new one.
final outstandingCreditNotesProvider = Provider<Map<String, OutstandingCreditNote>>((_) => {});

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
