// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The one question before a customer becomes a member: what happens, what stays, and, where somebody has access to the
// invoices, whether that access stays. A refusal is said here; what the server knows better is read again and asked again.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/failure/app_failure.dart';
import '../../../../core/i18n/app_format.dart';
import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/time/clock.dart';
import '../../../../core/ui/adaptive/task_choice.dart';
import '../../../../core/ui/adaptive/task_surface.dart';
import '../../../../core/ui/form_choice_controls.dart';
import '../../../../core/ui/form_kit.dart';
import '../../../../core/ui/loading_view.dart';
import '../../application/billing_customer_commands.dart';
import '../../domain/billing_access.dart';
import '../../domain/billing_customer.dart';
import '../../providers/billing_customer_providers.dart';
import '../screens/money_view_data.dart';
import 'billing_access_texts.dart';
import 'billing_customer_sheet.dart' show billingCustomerProblemText;

/// How the question ended when it was not left.
enum MakeMemberEnd {
  /// The customer is a member now.
  member,

  /// They were a member already, or are gone: the record was read again.
  changed,

  /// The record has no name, and its form was asked for.
  edit,
}

/// Asks before [customer] of [workspaceId] becomes a member, and makes them one; null when it was left.
Future<MakeMemberEnd?> showCustomerBecomesMember(
  BuildContext context, {
  required String workspaceId,
  required BillingParty customer,
}) => showTask<MakeMemberEnd>(
  context,
  size: TaskSize.short,
  sessionKey: ('make-member', workspaceId, customer.subjectId),
  builder: (_) => _MakeMemberTask(workspaceId: workspaceId, customer: customer),
);

/// The question itself, with the providers it reads as long as it is open.
class _MakeMemberTask extends ConsumerStatefulWidget {
  const _MakeMemberTask({required this.workspaceId, required this.customer});

  final String workspaceId;
  final BillingParty customer;

  @override
  ConsumerState<_MakeMemberTask> createState() => _MakeMemberTaskState();
}

class _MakeMemberTaskState extends ConsumerState<_MakeMemberTask> {
  /// The record as it was read last.
  late BillingParty _customer = widget.customer;

  /// Keeps the request of an answer that got lost.
  final _attempt = BillingCustomerCreateAttempt();

  /// Who has access to the invoices today; null while it is read, or when it could not be.
  List<BillingAccessGrant>? _access;

  /// Why the access could not be read.
  String? _unread;

  /// The answer to the question about the access; null: not answered.
  bool? _keep;

  /// Why the customer is no member yet, in words, and the kind of the refusal where a way out is offered.
  String? _problem;
  BillingCustomerRefusalKind? _refusal;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    unawaited(_readAccess());
  }

  /// Reads who has access today; an answer given before belongs to what was read before and is dropped.
  Future<void> _readAccess() async {
    setState(() {
      _access = null;
      _unread = null;
      _keep = null;
    });
    final outcome = await ref.read(billingAccessCommandProvider).grantsOf(widget.workspaceId, _customer.subjectId);
    if (!mounted) return;
    final now = ref.read(clockProvider).now();
    setState(() {
      if (outcome case CommandDone(:final value)) {
        _access = [
          for (final grant in value)
            if (grant.stateAt(now) case BillingGrantState.active || BillingGrantState.invited) grant,
        ];
      } else {
        _unread = billingAccessProblemText(context.l10n, outcome);
      }
    });
  }

  /// Closes the question with [end]; nothing in it is left to lose.
  void _close(MakeMemberEnd end) {
    TaskSession.maybeOf(context)?.completed();
    Navigator.of(context).pop(end);
  }

  /// Has the lists of the customers and the members read again.
  void _refresh() {
    ref.invalidate(billingCustomersProvider(widget.workspaceId));
    MoneyViewData.refreshMembers(ref);
  }

  /// Runs [send] while the buttons wait; what it answered is taken over by [after]. Null when the question is gone.
  Future<CommandOutcome<T>?> _run<T>(
    Future<CommandOutcome<T>> Function() send, {
    void Function(CommandOutcome<T> outcome)? after,
  }) async {
    setState(() => _busy = true);
    final outcome = await send();
    if (!mounted) return null;
    setState(() {
      _busy = false;
      after?.call(outcome);
    });
    return outcome;
  }

  /// Takes over why [outcome] did not succeed; nothing is said of one that did.
  void _say(CommandOutcome<void> outcome) {
    final l10n = context.l10n;
    _refusal = switch (outcome) {
      CommandRefused(refusal: Refusal(cause: BillingCustomerRefusal(:final kind))) => kind,
      _ => null,
    };
    _problem = _refusal == BillingCustomerRefusalKind.stale
        ? l10n.billingCustomerMemberReadAgain
        : billingCustomerProblemText(l10n, outcome);
  }

  /// Sends the answer once, and goes on as the server decided.
  Future<void> _send() async {
    final outcome = await _run(
      () => ref
          .read(billingCustomerCommandProvider)
          .becomeMember(widget.workspaceId, _customer, attempt: _attempt, keepAccess: _keep),
      after: _say,
    );
    if (outcome == null) return;
    if (outcome is CommandDone) {
      _refresh();
      return _close(MakeMemberEnd.member);
    }
    switch (_refusal) {
      case BillingCustomerRefusalKind.unknownCustomer:
        _refresh();
        _close(MakeMemberEnd.changed);
      case BillingCustomerRefusalKind.stale:
        await _readRecord();
      case BillingCustomerRefusalKind.accessUnanswered:
        await _readAccess();
      case _:
        return;
    }
  }

  /// Reads the record that somebody else changed, and who has access to it.
  Future<void> _readRecord() async {
    _refresh();
    final read = await _run(
      () => ref.read(billingCustomerCommandProvider).readAgain(widget.workspaceId, _customer.subjectId),
    );
    if (read == null) return;
    if (read case CommandDone(:final value)) {
      if (value == null || !value.isCustomerOnly) return _close(MakeMemberEnd.changed);
      _customer = value;
    }
    await _readAccess();
  }

  /// Keeps a customer met once, after which they can become a member.
  Future<void> _keepCustomer() async {
    final outcome = await _run(
      () => ref.read(billingCustomerCommandProvider).keepOneTime(widget.workspaceId, _customer.subjectId),
      after: _say,
    );
    if (outcome != null) _refresh();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final access = _access;
    final missing = access != null && access.isNotEmpty && _keep == null;
    return TaskChoice(
      key: const ValueKey('make-member'),
      title: l10n.billingCustomerMakeMemberTitle(_customer.displayName),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(l10n.billingCustomerMakeMemberGets),
          const FormGap.small(),
          Text(l10n.billingCustomerMakeMemberStays),
          const FormGap.small(),
          Text(l10n.billingCustomerMakeMemberFinal),
          const FormGap(),
          if (_unread case final unread?) ...[
            Text(unread, style: TextStyle(color: theme.colorScheme.error)),
            TextButton(
              key: const ValueKey('make-member-retry'),
              onPressed: _busy ? null : _readAccess,
              child: Text(l10n.billingCustomersRetry),
            ),
          ] else if (access == null)
            const LoadingView()
          else if (access.isNotEmpty)
            ..._question(access),
          if (_problem case final problem?) ...[
            Semantics(
              liveRegion: true,
              child: Text(
                problem,
                key: const ValueKey('make-member-problem'),
                style: TextStyle(color: theme.colorScheme.error),
              ),
            ),
            ?_wayOut(),
          ],
        ],
      ),
      actions: [
        TextButton(
          key: const ValueKey('make-member-cancel'),
          onPressed: _busy ? null : () => Navigator.of(context).maybePop(),
          child: Text(l10n.commonCancel),
        ),
        Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            FilledButton(
              key: const ValueKey('make-member-confirm'),
              onPressed: _busy || access == null || missing ? null : _send,
              child: Text(l10n.billingCustomerMakeMember),
            ),
            if (missing) Text(l10n.billingCustomerMemberAccessMissing, style: theme.textTheme.bodySmall),
          ],
        ),
      ],
    );
  }

  /// Who has [access] today, a line for each, and the one question for all of them.
  List<Widget> _question(List<BillingAccessGrant> access) {
    final l10n = context.l10n;
    final dates = personalFormatOf(context).dates(DateShape.date);
    final small = Theme.of(context).textTheme.bodySmall;
    return [
      Text(l10n.billingCustomerMemberAccessWho, style: Theme.of(context).textTheme.titleSmall),
      const FormGap.small(),
      for (final grant in access) ...[
        if (grant.acceptedAt case final since?) ...[
          if (grant.account.isNotEmpty) Text(grant.account),
          Text(l10n.billingAccessActive(dates.format(since)), style: grant.account.isEmpty ? null : small),
        ] else
          Text(l10n.billingCustomerMemberAccessWaiting),
        const FormGap.small(),
      ],
      Text(l10n.billingCustomerMemberAccessAsk),
      AppRadioRows<bool?>(
        key: const ValueKey('make-member-access'),
        selected: _keep,
        onSelected: _busy ? null : (keep) => setState(() => _keep = keep),
        rows: [
          AppRadioRow(
            value: true,
            key: const ValueKey('make-member-keep'),
            title: Text(l10n.billingCustomerMemberAccessKeep),
            subtitle: Text(l10n.billingCustomerMemberAccessKeepNote),
          ),
          AppRadioRow(
            value: false,
            key: const ValueKey('make-member-end'),
            title: Text(l10n.billingCustomerMemberAccessEnd),
            subtitle: Text(l10n.billingCustomerMemberAccessEndNote),
          ),
        ],
      ),
      const FormGap(),
    ];
  }

  /// The way out of a refusal that has one: keep a customer met once, or give the record a name.
  Widget? _wayOut() => switch (_refusal) {
    BillingCustomerRefusalKind.metOnce => TextButton(
      key: const ValueKey('make-member-keep-customer'),
      onPressed: _busy ? null : _keepCustomer,
      child: Text(context.l10n.orderOneTimeKeep),
    ),
    BillingCustomerRefusalKind.nameNeeded => TextButton(
      key: const ValueKey('make-member-edit'),
      onPressed: _busy ? null : () => _close(MakeMemberEnd.edit),
      child: Text(context.l10n.taskWizardEdit),
    ),
    _ => null,
  };
}
