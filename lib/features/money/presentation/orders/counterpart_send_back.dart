// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The reason a proposal of a linked business goes back with: the sender reads it on its own document.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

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
}) {
  final l10n = context.l10n;
  return askLinkedOrderReason(
    context,
    action: action,
    words: (hint: l10n.counterpartReasonHint(name), label: l10n.counterpartReason, missing: l10n.counterpartReasonMissing),
    send: (ref, reason) => ref.read(counterpartCommandProvider).refuse(workspaceId, proposal, reason),
  );
}

/// Asks why the change [ask] of the business called [name] is not taken, and refuses it. What the server answered, or
/// null when the person sent nothing.
Future<CommandOutcome<void>?> askChangeRefusal(
  BuildContext context, {
  required String workspaceId,
  required CounterpartAsk ask,
  required String name,
}) {
  final l10n = context.l10n;
  return askLinkedOrderReason(
    context,
    action: l10n.counterpartSendBack,
    words: (
      hint: l10n.counterpartReasonWhyHint(name),
      label: l10n.counterpartReasonWhy,
      missing: l10n.counterpartReasonWhyMissing,
    ),
    send: (ref, reason) => ref.read(counterpartCommandProvider).refuseChange(workspaceId, ask, reason),
  );
}

/// The sheet for a reason, called [action] with its [words]; it gives the reason to [send] and stays open on a refusal,
/// except where another version is there by now.
@visibleForTesting
Future<CommandOutcome<void>?> askLinkedOrderReason(
  BuildContext context, {
  required String action,
  required ({String hint, String label, String missing}) words,
  required Future<CommandOutcome<void>> Function(WidgetRef ref, String reason) send,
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
      validate: () => reason.values[_reason]!.isEmpty ? {_reason: words.missing} : const {},
      onSubmit: () async {
        final outcome = await send(ref, reason.values[_reason]!);
        answer = outcome;
        // a proposal that is another one by now is said on the proposal itself
        final overtaken = outcome is CommandRefused && outcome.refusal.code == DkCode.dkq20;
        return overtaken ? null : counterpartSaid(l10n, outcome);
      },
      builder: (context, refresh) => [
        Text(words.hint),
        AppTextField(
          key: const ValueKey('counterpart-reason'),
          controller: reason[_reason],
          fieldKey: _reason,
          label: words.label,
          maxLength: _reasonLength,
        ),
      ],
    ),
  );
  return answer;
}
