// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Keeps somebody who left as a customer: the task of its own, which any page of the person can open, and the one sending
// it shares with the task that ends a membership.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/failure/app_failure.dart';
import '../../../../core/help/help_anchors.dart';
import '../../../../core/help/help_dot.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/ui/adaptive/task_choice.dart';
import '../../../../core/ui/adaptive/task_surface.dart';
import '../../../../core/ui/app_snack.dart';
import '../../../../core/ui/form_kit.dart';
import '../../application/billing_customer_commands.dart';
import '../../domain/billing_customer.dart';
import '../../providers/billing_customer_providers.dart';
import '../../providers/former_member_providers.dart';
import 'billing_customer_sheet.dart' show billingCustomerProblemText;

/// What the way back is called: an archived customer is brought back, anybody else is kept.
String formerMemberActionText(BuildContext context, FormerMemberFacts facts) => switch (facts.record) {
  FormerMemberRecord.archived => context.l10n.formerMemberBringBack,
  _ => context.l10n.formerMemberKeep,
};

/// Asks before [name], who left, is a customer of [workspaceId] again, and makes them one from the [facts] that were read.
Future<void> showKeepFormerMember(
  BuildContext context, {
  required String workspaceId,
  required String memberId,
  required String name,
  required FormerMemberFacts facts,
}) async {
  final kept = await showTask<bool>(
    context,
    size: TaskSize.short,
    sessionKey: ('keep-former-member', workspaceId, memberId),
    builder: (_) => _KeepTask(workspaceId: workspaceId, memberId: memberId, name: name, facts: facts),
  );
  if (kept == true && context.mounted) AppSnack.success(context, context.l10n.formerMemberKept(name));
}

/// The question itself, with what one attempt remembers.
class _KeepTask extends ConsumerStatefulWidget {
  const _KeepTask({required this.workspaceId, required this.memberId, required this.name, required this.facts});

  final String workspaceId;
  final String memberId;
  final String name;
  final FormerMemberFacts facts;

  @override
  ConsumerState<_KeepTask> createState() => _KeepTaskState();
}

class _KeepTaskState extends ConsumerState<_KeepTask> {
  late FormerMemberFacts _facts = widget.facts;

  /// Keeps the request of an answer that got lost.
  final _attempt = BillingCustomerCreateAttempt();
  String? _problem;
  bool _busy = false;

  /// Sends the choice; a record somebody else changed is read again first, so that the next try can go through.
  Future<void> _send() async {
    setState(() => _busy = true);
    final outcome = await keepFormerMember(ref, widget.workspaceId, widget.memberId, facts: _facts, attempt: _attempt);
    if (!mounted) return;
    readFormerMembersAgain(ref, widget.workspaceId);
    setState(() {
      _busy = false;
      _facts = outcome.facts;
      _problem = billingCustomerProblemText(context.l10n, outcome.answer);
    });
    if (outcome.answer is! CommandDone) return;
    TaskSession.maybeOf(context)?.completed();
    Navigator.of(context).pop(true);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return TaskChoice(
      key: const ValueKey('keep-former-member'),
      title: l10n.formerMemberKeepTitle(widget.name),
      help: HelpDot(l10n.formerMemberKeep, anchor: HelpAnchor.membersLeaving),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(l10n.formerMemberStaysEnded),
          const FormGap.small(),
          Text(l10n.endMembershipCustomerYesNote),
          if (_problem case final problem?) ...[const FormGap(), FormerMemberProblem(problem)],
        ],
      ),
      actions: [
        TextButton(
          key: const ValueKey('keep-former-member-cancel'),
          onPressed: _busy ? null : () => Navigator.of(context).maybePop(),
          child: Text(l10n.commonCancel),
        ),
        FilledButton(
          key: const ValueKey('keep-former-member-confirm'),
          onPressed: _busy ? null : _send,
          child: Text(formerMemberActionText(context, widget.facts)),
        ),
      ],
    );
  }
}

/// Why something did not go through, in the colour of an error and read out when it appears.
class FormerMemberProblem extends StatelessWidget {
  const FormerMemberProblem(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) => Semantics(
    liveRegion: true,
    child: Text(
      text,
      key: const ValueKey('former-member-problem'),
      style: TextStyle(color: Theme.of(context).colorScheme.error),
    ),
  );
}

/// Keeps [memberId] as a customer and answers how it went, with the facts the next try starts from. A record that changed
/// since it was read is read again; when it made them a customer meanwhile, that is what was asked for.
Future<({CommandOutcome<bool> answer, FormerMemberFacts facts})> keepFormerMember(
  WidgetRef ref,
  String workspaceId,
  String memberId, {
  required FormerMemberFacts facts,
  required BillingCustomerCreateAttempt attempt,
}) async {
  final commands = ref.read(billingCustomerCommandProvider);
  final answer = await commands.staysCustomer(workspaceId, memberId, facts: facts, attempt: attempt);
  if (answer case CommandRefused(refusal: Refusal(cause: BillingCustomerRefusal(kind: BillingCustomerRefusalKind.stale)))) {
    if (await commands.formerMemberFacts(workspaceId, memberId) case CommandDone(value: final now)) {
      return (answer: now.asks ? answer : const CommandDone(false), facts: now);
    }
  }
  return (answer: answer, facts: facts);
}
