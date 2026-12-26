// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The two questions asked before a person's own request changes: taking it back, and deciding it where nobody else can.
import 'package:flutter/material.dart';

import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/theme/app_spacing.dart';
import 'decline_reason_form.dart';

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

/// What the owner answered to their own request: whether it is accepted, and the words of a decline, empty without any.
typedef OwnAnswer = ({bool accept, String reason});

/// Asks the owner for the decision nobody else can give, or that they try on the test side: the [OwnAnswer], or null to
/// leave it waiting. A decline is asked for its words first, which may stay empty.
class DecideOwnRequestDialog extends StatefulWidget {
  const DecideOwnRequestDialog({required this.line, this.proposal, this.live, super.key});

  /// The request in one sentence.
  final String line;

  /// What it would change; null when [line] says all of it.
  final String? proposal;

  /// Who would decide it on the live side, as a sentence, when the owner may only because this is the test side.
  final String? live;

  @override
  State<DecideOwnRequestDialog> createState() => _DecideOwnRequestDialogState();
}

class _DecideOwnRequestDialogState extends State<DecideOwnRequestDialog> {
  /// Whether the owner chose to decline, and is asked why.
  bool _declining = false;

  /// Closes the dialog with the answer.
  void _answer({required bool accept, String reason = ''}) =>
      Navigator.of(context).pop<OwnAnswer>((accept: accept, reason: reason));

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n, live = widget.live;
    final about = Text([widget.line, ?widget.proposal, live ?? l10n.requestDecideYourselfHint].join('\n\n'));
    return AlertDialog(
      scrollable: true,
      title: Text(live == null ? l10n.requestDecideYourself : l10n.testSideDecide),
      content: !_declining
          ? about
          : Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: AppSpacing.md,
              children: [
                about,
                DeclineReasonForm(
                  busy: false,
                  onDecline: (reason) => _answer(accept: false, reason: reason),
                  onCancel: () => Navigator.of(context).pop(),
                ),
              ],
            ),
      actions: [
        if (!_declining) ...[
          TextButton(
            key: const ValueKey('request-decide-cancel'),
            onPressed: () => Navigator.of(context).pop(),
            child: Text(l10n.commonCancel),
          ),
          TextButton(
            key: const ValueKey('request-decide-decline'),
            onPressed: () => setState(() => _declining = true),
            child: Text(l10n.eventReject),
          ),
          FilledButton(
            key: const ValueKey('request-decide-accept'),
            onPressed: () => _answer(accept: true),
            child: Text(l10n.eventAccept),
          ),
        ],
      ],
    );
  }
}
