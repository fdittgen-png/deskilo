// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Ends the membership of one person, for whoever manages the members: what ends, what stays, and whether the person stays
// a customer, and which other roles end with it. One action for the reader, two commands for the server: the leaving, then the choice. When only the first
// went through the task says so and stays open for the second.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/data/app_failure_from.dart';
import '../../core/failure/app_failure.dart';
import '../../core/failure/problem_report.dart';
import '../../core/help/help_anchors.dart';
import '../../core/help/help_dot.dart';
import '../../core/l10n/context_l10n.dart';
import '../../core/parties/roles_left_seam.dart';
import '../../core/ui/adaptive/task_choice.dart';
import '../../core/ui/adaptive/task_surface.dart';
import '../../core/ui/app_snack.dart';
import '../../core/ui/form_choice_controls.dart';
import '../../core/ui/form_kit.dart';
import '../../core/ui/loading_view.dart';
import '../../features/money/application/billing_customer_commands.dart';
import '../../features/money/domain/billing_customer.dart';
import '../../features/money/presentation/widgets/billing_customer_sheet.dart' show billingCustomerProblemText;
import '../../features/money/presentation/widgets/former_member_customer_task.dart';
import '../../features/money/providers/billing_customer_providers.dart';
import '../../features/money/providers/former_member_providers.dart';
import '../../features/workspace/application/member_admin_commands.dart';
import '../../features/workspace/domain/member.dart';
import '../../features/workspace/providers/member_admin_providers.dart';
import '../../features/workspace/providers/workspace_providers.dart';
import '../person_roles/roles_left.dart';

/// Asks before the membership of [memberId] in [workspaceId], shown as [name], ends, and ends it.
Future<void> showEndMembership(
  BuildContext context, {
  required String workspaceId,
  required String memberId,
  required String name,
}) async {
  final left = rolesLeftOf(
    context,
    holder: (workspaceId: workspaceId, personId: memberId, name: name),
    ending: PersonRole.member,
  );
  var sent = false;
  final stays = await showTask<bool>(
    context,
    size: TaskSize.short,
    sessionKey: ('end-membership', workspaceId, memberId),
    builder: (_) => _EndMembershipTask(
      workspaceId: workspaceId,
      memberId: memberId,
      name: name,
      left: left,
      onSent: () => sent = true,
    ),
  );
  if (stays != null && context.mounted) {
    final l10n = context.l10n;
    AppSnack.success(context, stays ? l10n.endMembershipDoneCustomer(name) : l10n.endMembershipDone(name));
  }
  // also when the task was left with a question open: what was ticked was asked for by itself
  if (sent) await left.endTicked();
}

/// How far the task got.
enum _Step {
  /// Nothing is sent yet, or nothing went through.
  asking,

  /// The person has left; the choice to stay a customer is still to go through.
  left,

  /// A validator decides the leaving.
  waits,
}

/// The task, with what it read and what it sent.
class _EndMembershipTask extends ConsumerStatefulWidget {
  const _EndMembershipTask({
    required this.workspaceId,
    required this.memberId,
    required this.name,
    required this.left,
    required this.onSent,
  });

  final String workspaceId;
  final String memberId;
  final String name;

  /// The other roles of the person.
  final RolesLeft left;

  /// Told once the leaving went through or waits for a validator.
  final VoidCallback onSent;

  @override
  ConsumerState<_EndMembershipTask> createState() => _EndMembershipTaskState();
}

class _EndMembershipTaskState extends ConsumerState<_EndMembershipTask> {
  /// Whether the question is this person's to answer; settled when the task opens.
  late final bool _mayKeep = ref.read(mayKeepFormerMembersProvider);

  /// Keeps the request of the leaving across its tries.
  final _ending = EndMembershipAttempt();

  /// Keeps the request of the choice across its tries.
  final _attempt = BillingCustomerCreateAttempt();

  /// What the server knows of the person; null while it is read, or when it could not be.
  FormerMemberFacts? _facts;
  bool _unread = false;

  /// The answer to the question; preset from the facts.
  bool _keep = false;
  _Step _step = _Step.asking;

  /// Whether the choice went through while the leaving waits.
  bool _choiceSaved = false;
  String? _problem;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    if (_mayKeep) unawaited(_readFacts());
  }

  /// The buttons wait, and what was said before is gone.
  void _begin() => setState(() {
    _busy = true;
    _problem = null;
  });

  /// Reads what decides whether the question is asked and how it is preset.
  Future<void> _readFacts() async {
    _begin();
    final read = await ref.read(billingCustomerCommandProvider).formerMemberFacts(widget.workspaceId, widget.memberId);
    if (!mounted) return;
    setState(() {
      _busy = false;
      _unread = read is! CommandDone;
      if (read case CommandDone(:final value)) {
        _facts = value;
        _keep = value.asks && value.proposed;
      }
    });
  }

  /// Has everything that shows this person read again.
  void _refresh() {
    ref.invalidate(workspaceMembersProvider);
    readFormerMembersAgain(ref, widget.workspaceId);
  }

  /// Closes the task; [stays] says whether the person is a customer now.
  void _close({required bool stays}) {
    TaskSession.maybeOf(context)?.completed();
    Navigator.of(context).pop(stays);
  }

  /// Ends the membership, then sends the choice.
  Future<void> _send() async {
    _begin();
    final ended = await runCommand(
      () => ref.read(memberAdminCommandsProvider).endMembership(widget.memberId, _ending),
      what: 'membership not ended',
    );
    _ending.settled(ended);
    if (!mounted) return;
    // an answer that got lost says nothing: the members do
    final left = ended is CommandDone || (ended is CommandUnreached && await _hasLeft());
    if (!mounted) return;
    final l10n = context.l10n;
    final step = left ? _Step.left : (ended is CommandHeld ? _Step.waits : _Step.asking);
    setState(() {
      _step = step;
      _busy = false;
      _problem = switch (ended) {
        _ when step != _Step.asking => null,
        CommandRefused() => causeUnknown(l10n, l10n.endMembershipRefused),
        CommandDone() || CommandHeld() || CommandUnreached() => l10n.endMembershipUnknown,
      };
    });
    if (step == _Step.asking) return;
    widget.onSent();
    _refresh();
    if (_keep) return _sendChoice();
    if (left) _close(stays: _facts?.record == FormerMemberRecord.live);
  }

  /// Whether the members, read now, show that the person has left.
  Future<bool> _hasLeft() async {
    final read = await runCommand(
      () => ref.refresh(workspaceMembersProvider.future),
      what: 'members not read after a leaving without an answer',
    );
    return switch (read) {
      CommandDone(:final value) => value.any((m) => m.id == widget.memberId && m.status == MemberStatus.exited),
      _ => false,
    };
  }

  /// Sends the choice to stay a customer, the first time and again after a failure.
  Future<void> _sendChoice() async {
    _begin();
    final kept = await keepFormerMember(ref, widget.workspaceId, widget.memberId, facts: _facts!, attempt: _attempt);
    if (!mounted) return;
    _refresh();
    setState(() {
      _busy = false;
      _facts = kept.facts;
      _problem = billingCustomerProblemText(context.l10n, kept.answer);
      _choiceSaved = kept.answer is CommandDone;
    });
    if (_choiceSaved && _step == _Step.left) _close(stays: true);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return TaskChoice(
      key: const ValueKey('end-membership'),
      title: l10n.endMembershipTitle(widget.name),
      help: HelpDot(l10n.endMembership, anchor: HelpAnchor.membersLeaving),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ...switch (_step) {
            _Step.asking => [
              Text(l10n.endMembershipEnds(widget.name)),
              const FormGap.small(),
              Text(l10n.endMembershipStays),
              const FormGap(),
              widget.left.section(),
              if (_mayKeep) ...[const FormGap(), ..._customer()],
            ],
            _Step.left => [
              Text(l10n.endMembershipNotYetCustomer(widget.name), key: const ValueKey('end-membership-left')),
            ],
            _Step.waits => [
              Text(l10n.endMembershipWaits(widget.name), key: const ValueKey('end-membership-waits')),
              if (_choiceSaved) ...[
                const FormGap.small(),
                Text(l10n.endMembershipWaitsChoice, key: const ValueKey('end-membership-waits-choice')),
              ] else if (_keep && _problem != null) ...[
                const FormGap.small(),
                Text(l10n.endMembershipWaitsNoChoice),
              ],
            ],
          },
          if (_problem case final problem?) ...[const FormGap(), FormerMemberProblem(problem)],
        ],
      ),
      actions: _step == _Step.asking ? _askingActions() : _afterActions(),
    );
  }

  /// Leaves the task, or ends the membership; the button waits for the facts, never for a read that failed.
  List<Widget> _askingActions() => [
    TextButton(
      key: const ValueKey('end-membership-cancel'),
      onPressed: _busy ? null : () => Navigator.of(context).maybePop(),
      child: Text(context.l10n.commonCancel),
    ),
    FilledButton(
      key: const ValueKey('end-membership-confirm'),
      onPressed: _busy ? null : _send,
      child: Text(context.l10n.endMembership),
    ),
  ];

  /// After the leaving: the choice again where it failed, and the way out.
  List<Widget> _afterActions() => [
    TextButton(
      key: const ValueKey('end-membership-close'),
      onPressed: _busy ? null : () => Navigator.of(context).pop(),
      child: Text(context.l10n.commonClose),
    ),
    if (_problem != null)
      FilledButton(
        key: const ValueKey('end-membership-choice-retry'),
        onPressed: _busy ? null : _sendChoice,
        child: Text(context.l10n.billingCustomersRetry),
      ),
  ];

  /// The question, or what stands in its place.
  List<Widget> _customer() {
    final l10n = context.l10n;
    final facts = _facts;
    if (_unread) {
      return [
        Text(l10n.endMembershipCustomerUnread(widget.name), key: const ValueKey('end-membership-unread')),
        TextButton(
          key: const ValueKey('end-membership-read-again'),
          onPressed: _busy ? null : _readFacts,
          child: Text(l10n.billingCustomersRetry),
        ),
      ];
    }
    if (facts == null) return const [LoadingView()];
    if (!facts.possible) return const [];
    if (facts.record == FormerMemberRecord.unknown) return const [];
    if (!facts.asks) {
      return [Text(l10n.endMembershipCustomerAlready(widget.name), key: const ValueKey('end-membership-already'))];
    }
    final why = switch ((facts.openInvoice, facts.runningOrder)) {
      (true, true) => l10n.endMembershipWhyBoth,
      (true, false) => l10n.endMembershipWhyInvoice,
      (false, true) => l10n.endMembershipWhyOrder,
      (false, false) => null,
    };
    return [
      Text(l10n.endMembershipCustomerAsk, style: Theme.of(context).textTheme.titleSmall),
      AppRadioRows<bool>(
        key: const ValueKey('end-membership-customer'),
        selected: _keep,
        onSelected: _busy ? null : (keep) => setState(() => _keep = keep),
        rows: [
          AppRadioRow(
            value: true,
            key: const ValueKey('end-membership-keep'),
            title: Text(l10n.endMembershipCustomerYes),
            subtitle: Text(l10n.endMembershipCustomerYesNote),
          ),
          AppRadioRow(
            value: false,
            key: const ValueKey('end-membership-let-go'),
            title: Text(l10n.endMembershipCustomerNo),
            subtitle: Text(l10n.endMembershipCustomerNoNote),
          ),
        ],
      ),
      if (why != null)
        Text(why, key: const ValueKey('end-membership-why'), style: Theme.of(context).textTheme.bodySmall),
    ];
  }
}
