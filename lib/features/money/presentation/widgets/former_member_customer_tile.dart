// SPDX-License-Identifier: AGPL-3.0-or-later
//
// On the page of somebody who left: that they are still a customer, or the way to keep them as one. The task it opens
// stands on its own, so that another page can offer the same way.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/failure/app_failure.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/state/settled_value.dart';
import '../../../../core/ui/adaptive/task_choice.dart';
import '../../../../core/ui/adaptive/task_surface.dart';
import '../../../../core/ui/app_snack.dart';
import '../../../../core/ui/form_kit.dart';
import '../../application/billing_customer_commands.dart';
import '../../domain/billing_customer.dart';
import '../../providers/billing_customer_providers.dart';
import '../../providers/former_member_providers.dart';
import '../../providers/money_workspace_seam.dart';
import '../was_member_text.dart';
import 'billing_customer_sheet.dart' show billingCustomerProblemText;

/// The customer somebody who left is or can be, on the page of [memberId]; nothing for a member, for whoever may not keep
/// customers, and for a person who cannot be one.
class FormerMemberCustomerTile extends ConsumerWidget {
  const FormerMemberCustomerTile({required this.workspaceId, required this.memberId, super.key});

  final String workspaceId;
  final String memberId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // before any read, so that no refused request is made either
    if (!ref.watch(mayKeepFormerMembersProvider)) return const SizedBox.shrink();
    final member = ref.watch(workspaceMembersProvider).settled?.where((m) => m.id == memberId).firstOrNull;
    if (member == null || member.status != MemberStatus.exited || member.isKiosk) return const SizedBox.shrink();
    final l10n = context.l10n;
    final who = (workspaceId: workspaceId, memberId: memberId);
    final read = ref.watch(formerMemberFactsProvider(who));
    if (read.hasError && !read.isLoading) {
      return ListTile(
        key: const ValueKey('former-member-unread'),
        contentPadding: EdgeInsets.zero,
        leading: const Icon(Icons.receipt_long_outlined),
        title: Text(l10n.formerMemberUnread),
        trailing: TextButton(
          key: const ValueKey('former-member-retry'),
          onPressed: () => ref.invalidate(formerMemberFactsProvider(who)),
          child: Text(l10n.billingCustomersRetry),
        ),
      );
    }
    final facts = read.settled;
    if (facts == null || !facts.possible) return const SizedBox.shrink();
    final was = wasMemberText(context, (until: facts.leftOn));
    if (!facts.asks) {
      return ListTile(
        key: const ValueKey('former-member-customer'),
        contentPadding: EdgeInsets.zero,
        leading: const Icon(Icons.receipt_long_outlined),
        title: Text(l10n.formerMemberIsCustomer),
        subtitle: was == null ? null : Text(was),
      );
    }
    return ListTile(
      key: const ValueKey('former-member-keep'),
      contentPadding: EdgeInsets.zero,
      leading: const Icon(Icons.receipt_long_outlined),
      title: Text(_actionText(context, facts)),
      subtitle: was == null ? null : Text(was),
      trailing: const Icon(Icons.chevron_right),
      onTap: () => showKeepFormerMember(
        context,
        workspaceId: workspaceId,
        memberId: memberId,
        name: ref.read(memberNamesProvider).value?[memberId] ?? '',
        facts: facts,
      ),
    );
  }
}

/// What the way back is called: an archived customer is brought back, anybody else is kept.
String _actionText(BuildContext context, FormerMemberFacts facts) => switch (facts.record) {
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
          child: Text(_actionText(context, widget.facts)),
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
