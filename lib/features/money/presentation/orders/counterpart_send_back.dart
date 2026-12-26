// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The reason a proposal of a linked business goes back with: the sender reads it on its own document.
import 'package:flutter/material.dart';

import '../../../../core/codes/dk_code.dart';
import '../../../../core/failure/app_failure.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/ui/form_kit.dart';
import '../../domain/counterpart.dart';
import '../../providers/counterpart_providers.dart';
import 'counterpart_answer.dart';

const _reason = 'reason';

/// The longest reason the server keeps.
const _reasonLength = 500;

/// Asks for the reason and sends the version of [proposal] back to the business called [name]; [action] is what this
/// is called on the button. What the server answered, or null when the person sent nothing.
Future<CommandOutcome<void>?> askCounterpartReason(
  BuildContext context, {
  required String workspaceId,
  required Counterpart proposal,
  required String name,
  required String action,
}) async {
  final l10n = context.l10n;
  final reason = FormControllers();
  CommandOutcome<void>? answer;
  await showScopedFormSheet(
    context,
    (ref) => AppFormSheet(
      title: action,
      submitLabel: action,
      submitKey: const ValueKey('counterpart-reason-send'),
      onDispose: reason.dispose,
      validate: () => reason.values[_reason]!.isEmpty ? {_reason: l10n.counterpartReasonMissing} : const {},
      onSubmit: () async {
        final outcome = await ref
            .read(counterpartCommandProvider)
            .refuse(workspaceId, proposal, reason.values[_reason]!);
        answer = outcome;
        // a proposal that is another one by now is said on the proposal itself
        final overtaken = outcome is CommandRefused && outcome.refusal.code == DkCode.dkq20;
        return overtaken ? null : counterpartSaid(l10n, outcome);
      },
      builder: (context, refresh) => [
        Text(l10n.counterpartReasonHint(name)),
        AppTextField(
          key: const ValueKey('counterpart-reason'),
          controller: reason[_reason],
          fieldKey: _reason,
          label: l10n.counterpartReason,
          maxLength: _reasonLength,
        ),
      ],
    ),
  );
  return answer;
}
