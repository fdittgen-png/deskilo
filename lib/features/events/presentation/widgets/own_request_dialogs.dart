// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The two questions asked before a person's own request changes: taking it back, and deciding it where nobody else can.
import 'package:flutter/material.dart';

import '../../../../core/l10n/context_l10n.dart';

/// Asks whether the reader's request is taken back: true for yes, false or null to leave it waiting.
class WithdrawRequestDialog extends StatelessWidget {
  const WithdrawRequestDialog({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return AlertDialog(
      title: Text(l10n.requestWithdrawTitle),
      content: Text(l10n.requestWithdrawBody),
      actions: [
        TextButton(
          key: const ValueKey('request-withdraw-cancel'),
          onPressed: () => Navigator.of(context).pop(false),
          child: Text(l10n.commonCancel),
        ),
        FilledButton(
          key: const ValueKey('request-withdraw-confirm'),
          onPressed: () => Navigator.of(context).pop(true),
          child: Text(l10n.requestWithdraw),
        ),
      ],
    );
  }
}

/// Asks the owner for the decision nobody else can give, or that they try on the test side: true to accept, false to decline, null to leave it waiting.
class DecideOwnRequestDialog extends StatelessWidget {
  const DecideOwnRequestDialog({required this.line, this.proposal, this.live, super.key});

  /// The request in one sentence.
  final String line;

  /// What it would change; null when [line] says all of it.
  final String? proposal;

  /// Who would decide it on the live side, as a sentence, when the owner may only because this is the test side.
  final String? live;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return AlertDialog(
      title: Text(live == null ? l10n.requestDecideYourself : l10n.testSideDecide),
      content: Text([line, ?proposal, live ?? l10n.requestDecideYourselfHint].join('\n\n')),
      actions: [
        TextButton(
          key: const ValueKey('request-decide-cancel'),
          onPressed: () => Navigator.of(context).pop(),
          child: Text(l10n.commonCancel),
        ),
        TextButton(
          key: const ValueKey('request-decide-decline'),
          onPressed: () => Navigator.of(context).pop(false),
          child: Text(l10n.eventReject),
        ),
        FilledButton(
          key: const ValueKey('request-decide-accept'),
          onPressed: () => Navigator.of(context).pop(true),
          child: Text(l10n.eventAccept),
        ),
      ],
    );
  }
}
