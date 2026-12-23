// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3829 — revoking sold guest passes from the records table: one question,
// then one pass after another, each with its own request id, and one
// outcome per pass. A pass the server refused stays as it was and says
// why; nothing is reported revoked that the server did not revoke. No money
// moves here: the invoice is corrected on its page. #3837 — each revoked
// pass says whether its invoice is corrected yet and opens it.
import 'package:flutter/material.dart';

import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/trace/refusal_text.dart';
import '../../../../core/ui/app_dialog.dart';
import '../../../../core/ui/kit/result_page.dart';
import '../../../../core/ui/open_modal.dart';
import '../../application/guest_pass_commands.dart';
import '../../domain/guest_pass.dart';
import 'guest_pass_invoice_line.dart';

/// Asks, then revokes [passes] of [workspaceId] through [commands], one
/// after another; [reading] names each pass's guest in the result, says
/// where its invoice stands and opens it; [onRevoked] runs once they were
/// sent.
Future<void> revokeGuestPasses(
  BuildContext context, {
  required GuestPassCommands commands,
  required String workspaceId,
  required List<GuestPassRecord> passes,
  required PassReading reading,
  required VoidCallback onRevoked,
}) async {
  final l10n = context.l10n;
  final ok = await showAppDialog<bool>(
    context: context,
    builder: (dialog) => AlertDialog(
      scrollable: true,
      title: Text(l10n.guestPassRevokeConfirmTitle(passes.length)),
      content: Text(l10n.guestPassRevokeConfirmBody),
      actions: [
        TextButton(
          key: const ValueKey('guest-pass-revoke-cancel'),
          onPressed: () => Navigator.of(dialog).pop(false),
          child: Text(MaterialLocalizations.of(dialog).cancelButtonLabel),
        ),
        FilledButton(
          key: const ValueKey('guest-pass-revoke-confirm'),
          onPressed: () => Navigator.of(dialog).pop(true),
          child: Text(l10n.badgeRevoke),
        ),
      ],
    ),
  );
  if (ok != true || !context.mounted) return;

  final outcomes = await commands.revokeEach(workspaceId, [
    for (final p in passes) p.id,
  ]);
  onRevoked();
  final byId = {for (final p in passes) p.id: p};
  final revoked = [
    for (final o in outcomes)
      if (o.cancelled case final cancelled?)
        (pass: byId[o.passId]!, cancelled: cancelled),
  ];
  final done = <ResultLine>[
    for (final r in revoked)
      (
        title: reading.holder(r.pass),
        detail: [
          l10n.guestPassRevokeCancelled(r.cancelled),
          ?passInvoiceWords(l10n, reading.invoiceOf(r.pass)),
        ].join(' · '),
        outcome: l10n.guestPassRevoked,
      ),
  ];
  final notDone = <ResultLine>[
    for (final o in outcomes)
      if (o.error case final error?)
        (
          title: reading.holder(byId[o.passId]!),
          detail: knownRefusalText(l10n, error) ?? l10n.guestPassRevokeFailed,
          outcome: '',
        ),
  ];
  if (!context.mounted) return;
  await showAppDialog<void>(
    context: context,
    builder: (dialog) => AppDialog.fullscreen(
      child: Scaffold(
        body: SafeArea(
          child: ResultPage(
            key: const ValueKey('guest-pass-revoke-result'),
            tone: notDone.isEmpty
                ? ResultTone.ok
                : done.isEmpty
                ? ResultTone.failed
                : ResultTone.partial,
            title: l10n.guestPassRevokeResultTitle(done.length),
            subtitle: l10n.guestPassRevokeResultSubtitle,
            done: done,
            notDone: notDone,
            doneActions: [
              for (final r in revoked)
                switch (reading.invoiceOf(r.pass).invoice) {
                  final invoice? => TextButton(
                    key: ValueKey('guest-pass-open-invoice-${r.pass.id}'),
                    onPressed: () {
                      Navigator.of(dialog).pop();
                      reading.open(invoice.id);
                    },
                    child: Text(l10n.guestPassOpenInvoice),
                  ),
                  _ => null,
                },
            ],
            notDoneHeading: l10n.guestPassRevokeNotDone,
            staysNote: l10n.guestPassRevokeStays,
            doneLabel: l10n.commonDone,
            onDone: () => Navigator.of(dialog).pop(),
          ),
        ),
      ),
    ),
  );
}
