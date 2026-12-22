// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The withdrawal notices a business received for passes bought online: on "Payments to match" the open ones, and on an
// invoice the one for its pass. Each names the person, what was received and when, what went back and what is open;
// whoever manages the billing gets the actions that apply there. The app moves no money.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/help/help_anchors.dart';
import '../../../../core/help/help_dot.dart';
import '../../../../core/i18n/app_format.dart';
import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/trace/refusal_text.dart';
import '../../../../core/trace/trace_logger.dart';
import '../../../../core/ui/app_snack.dart';
import '../../../../core/ui/async_read_body.dart';
import '../../../../core/ui/form_kit.dart';
import '../../../../core/ui/kit/kit_card.dart';
import '../../../../core/ui/open_modal.dart';
import '../../../../l10n/app_localizations.dart';
import '../../providers/money_workspace_seam.dart';
import '../../providers/withdrawal_providers.dart';
import '../widgets/withdrawal_words.dart';

/// The notices of [workspaceId]: the open ones, or every one for [invoiceId] when it is given, for whoever reads the
/// customers' invoices. Nothing shows while there is none; a read that failed says so.
class WithdrawalNoticesCard extends ConsumerWidget {
  const WithdrawalNoticesCard({super.key, required this.workspaceId, this.invoiceId});

  final String workspaceId;
  final String? invoiceId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final canIssue = ref.watch(mayIssueInvoicesProvider);
    if (!canIssue && !ref.watch(mayViewFinancesProvider)) return const SizedBox.shrink();
    final value = ref.watch(withdrawalNoticesProvider(workspaceId));
    if (value.hasError && !value.hasValue) {
      return Padding(
        padding: AppSpacing.mdAll,
        child: ReadFailureBanner(
          key: const ValueKey('withdrawals-failed'),
          error: value.error!,
          retryKey: const ValueKey('withdrawals-retry'),
          onRetry: () => ref.invalidate(withdrawalNoticesProvider(workspaceId)),
        ),
      );
    }
    final rows = [
      for (final n in value.value ?? const <WithdrawalNotice>[]) // empty-ok: a failed read is shown above; this is the wait
        if (invoiceId == null ? n.isOpen : n.invoiceId == invoiceId) n,
    ];
    if (rows.isEmpty) return const SizedBox.shrink();
    final l10n = context.l10n;
    final format = ref.watch(appFormatProvider);
    return Padding(
      padding: AppSpacing.mdAll,
      child: KitCard(
        key: const ValueKey('withdrawals'),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(children: [
              Expanded(child: KitLabel(l10n.withdrawalsTitle)),
              HelpDot(l10n.withdrawalsTitle, anchor: HelpAnchor.passWithdrawal),
            ]),
            QuietLine(l10n.withdrawalsIntro, icon: Icons.info_outline),
            for (final n in rows) ...[
              const SizedBox(height: AppSpacing.sm),
              _NoticeLine(notice: n, format: format, workspaceId: workspaceId, canSettle: ref.watch(mayManageBillingProvider), canIssue: canIssue),
            ],
          ],
        ),
      ),
    );
  }
}

/// One notice with the actions that apply where it stands.
class _NoticeLine extends ConsumerWidget {
  const _NoticeLine({
    required this.notice,
    required this.format,
    required this.workspaceId,
    required this.canSettle,
    required this.canIssue,
  });

  final WithdrawalNotice notice;
  final AppFormat format;
  final String workspaceId;
  final bool canSettle;

  /// Whether the reader may issue invoices, which the actions that can issue a credit note ask as well.
  final bool canIssue;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final actions = WithdrawalAction.of(notice.state);
    return Column(
      key: ValueKey('withdrawal-${notice.id}'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(notice.memberName, style: Theme.of(context).textTheme.titleSmall),
        for (final line in [...withdrawalLines(l10n, format, notice), ?withdrawalReason(l10n, notice)]) Text(line),
        if (canSettle)
          Wrap(
            spacing: AppSpacing.sm,
            children: [
              for (final action in actions)
                if (canIssue || !action.credits) OutlinedButton(
                  key: ValueKey('withdrawal-${action.name}-${notice.id}'),
                  onPressed: () => unawaited(_settle(context, ref, action)),
                  child: Text(_label(l10n, action)),
                ),
            ],
          ),
        if (canSettle && !canIssue && actions.any((a) => a.credits))
          Text(l10n.withdrawalNeedsIssuer, key: ValueKey('withdrawal-needs-issuer-${notice.id}')),
      ],
    );
  }

  String _label(AppLocalizations l10n, WithdrawalAction action) => switch (action) {
    WithdrawalAction.accept => l10n.withdrawalAccept,
    WithdrawalAction.decline => l10n.withdrawalDecline,
    WithdrawalAction.retry => l10n.withdrawalRetry,
    WithdrawalAction.byHand => l10n.withdrawalByHand,
    WithdrawalAction.refunded => l10n.lateDepositRefunded,
    WithdrawalAction.keptAsCredit => l10n.lateDepositKeptAsCredit,
  };

  /// Does [action], after asking what to tell the person where the action needs it; closing that question does nothing.
  Future<void> _settle(BuildContext context, WidgetRef ref, WithdrawalAction action) async {
    final l10n = context.l10n;
    var note = '';
    if (action.noted) {
      final said = await showAppDialog<String>(
        context: context,
        builder: (_) => WithdrawalNoteDialog(title: _label(l10n, action)),
      );
      if (said == null || !context.mounted) return;
      note = said;
    }
    try {
      await ref.read(withdrawalPortProvider(workspaceId))
          .settle(workspaceId, notice: notice.id, action: action, note: note);
      if (!context.mounted) return;
      ref.invalidate(withdrawalNoticesProvider(workspaceId));
      AppSnack.success(context, l10n.withdrawalUpdated);
    } on Object catch (e, st) {
      TraceLogger.instance.warn('sessions', 'a withdrawal notice was not settled', error: e, stackTrace: st);
      if (!context.mounted) return;
      AppSnack.error(context, knownRefusalText(l10n, e) ?? l10n.withdrawalNotUpdated);
    }
  }
}

/// Asks what to tell the person; pops the text, and only once there is one.
@visibleForTesting
class WithdrawalNoteDialog extends StatefulWidget {
  const WithdrawalNoteDialog({super.key, required this.title});

  final String title;

  @override
  State<WithdrawalNoteDialog> createState() => _WithdrawalNoteDialogState();
}

class _WithdrawalNoteDialogState extends State<WithdrawalNoteDialog> {
  final note = TextEditingController();

  @override
  void dispose() {
    note.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final material = MaterialLocalizations.of(context);
    return AlertDialog(
      title: Text(widget.title),
      content: AppTextField(
        controller: note,
        fieldKey: 'withdrawal-note',
        label: context.l10n.withdrawalNote,
        maxLength: withdrawalNoteMaxLength,
        onChanged: (_) => setState(() {}),
      ),
      actions: [
        TextButton(key: const ValueKey('withdrawal-note-cancel'), onPressed: () => Navigator.pop(context),
            child: Text(material.cancelButtonLabel)),
        FilledButton(
          key: const ValueKey('withdrawal-note-ok'),
          onPressed: note.text.trim().isEmpty ? null : () => Navigator.pop(context, note.text.trim()),
          child: Text(material.okButtonLabel),
        ),
      ],
    );
  }
}
