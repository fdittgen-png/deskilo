// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/i18n/app_format.dart';
import '../../../../core/i18n/format_controller.dart';
import '../../../../core/i18n/money_format.dart';
import '../../../../core/ids/request_id.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/text/text_limits.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/trace/guarded.dart';
import '../../../../core/ui/adaptive/task_surface.dart';
import '../../../../core/ui/app_snack.dart';
import '../../../../core/ui/async_read_body.dart';
import '../../../../core/ui/form_kit.dart';
import '../../../../core/ui/form_sheet.dart';
import '../../../../core/ui/loading_view.dart';
import '../../../../core/ui/open_modal.dart';
import '../../../../l10n/app_localizations.dart';
import '../../domain/expense_schedule.dart';
import '../../domain/lease_commitment.dart';
import '../../providers/premises_lease_providers.dart';
import 'lease_match_dialog.dart';

/// The rent a lease expects month by month, and the bills that replaced it.
Future<void> showLeaseCommitmentsSheet(
  BuildContext context,
  String workspaceId,
  String leaseId, {
  required String currencyCode,
  required bool canMatch,
  String? lessorSupplierId,
}) => showTask<void>(
  context,
  size: TaskSize.standard,
  builder: (_) => LeaseCommitmentsView(
    workspaceId: workspaceId,
    leaseId: leaseId,
    currencyCode: currencyCode,
    canMatch: canMatch,
    lessorSupplierId: lessorSupplierId,
  ),
);

/// #5203 -- what a contract the business pays itself expects at each due date, and its supplier's bills.
Future<void> showBusinessContractCommitmentsSheet(
  BuildContext context,
  ExpenseSchedule contract, {
  required String currencyCode,
  required bool canMatch,
}) => showTask<void>(
  context,
  size: TaskSize.standard,
  builder: (context) => LeaseCommitmentsView(
    workspaceId: contract.workspaceId,
    leaseId: contract.contractId ?? contract.id, // every price of a contract is listed under the contract
    currencyCode: currencyCode,
    canMatch: canMatch,
    lessorSupplierId: contract.supplierId,
    intro: context.l10n.businessContractCommitmentsIntro,
  ),
);

String _stateLabel(AppLocalizations l10n, CommitmentState s) => switch (s) {
  CommitmentState.expected => l10n.leaseCommitmentExpected,
  CommitmentState.partial => l10n.leaseCommitmentPartial,
  CommitmentState.matched => l10n.leaseCommitmentMatched,
};

/// The periods a contract expects, newest first, each with the bills matched to it: a sheet for a lease, a part of the
/// page for a recurring cost.
class LeaseCommitmentsView extends ConsumerWidget {
  const LeaseCommitmentsView({
    required this.workspaceId,
    required this.leaseId,
    required this.currencyCode,
    required this.canMatch,
    this.lessorSupplierId,
    this.intro,
    this.inPage = false,
    super.key,
  });

  final String workspaceId;
  final String leaseId;
  final String currencyCode;
  final bool canMatch;

  /// #5235 -- the contract's lessor: only its bills are offered to a month.
  final String? lessorSupplierId;

  /// #5203 -- what the sheet says first, for a contract that is not a lease; null: the lease's sentence.
  final String? intro;

  /// Whether the periods stand inside a record's page, under its own heading, instead of a sheet of their own.
  final bool inPage;

  ({String workspaceId, String leaseId}) get _key =>
      (workspaceId: workspaceId, leaseId: leaseId);

  Future<void> _match(
    BuildContext context,
    WidgetRef ref,
    CommitmentOccurrence occurrence,
  ) async {
    final saved = await showLeaseMatchDialog(
      context,
      workspaceId,
      occurrence,
      currencyCode,
      lessorSupplierId: lessorSupplierId,
    );
    if (saved != true) return;
    ref.invalidate(leaseCommitmentsProvider(_key));
    if (context.mounted) AppSnack.success(context, context.l10n.leaseMatchDone);
  }

  Future<void> _reverse(
    BuildContext context,
    WidgetRef ref,
    CommitmentMatch match,
  ) async {
    final reason = await _askReason(context);
    if (reason == null || reason.trim().isEmpty || !context.mounted) return;
    final ok = await runGuarded(
      context,
      domain: 'money',
      message: 'commitment reversal failed',
      errorText: context.l10n.leaseMatchRefused,
      action: () async {
        await ref
            .read(commitmentCommandProvider)
            .reverse(
              workspaceId,
              matchId: match.id,
              reason: reason,
              requestId: newRequestId(),
            );
      },
    );
    ref.invalidate(leaseCommitmentsProvider(_key));
    if (ok && context.mounted) {
      AppSnack.success(context, context.l10n.leaseMatchReversed);
    }
  }

  /// #2575 — accepts what is left of [match]'s line on a fully matched
  /// month, with the reason the validators read.
  Future<void> _acceptVariance(
    BuildContext context,
    WidgetRef ref,
    CommitmentOccurrence occurrence,
    CommitmentMatch match,
  ) async {
    final l10n = context.l10n;
    final reason = await _askReason(
      context,
      title: l10n.leaseVarianceTitle(
        appFormatOf(context).moneyIn(currencyCode).formatMinor(match.lineUnallocatedCents),
      ),
      label: l10n.leaseVarianceReason,
      action: l10n.leaseVarianceAccept,
    );
    if (reason == null || reason.trim().isEmpty || !context.mounted) return;
    ({bool held})? sent;
    final ok = await runGuarded(
      context,
      domain: 'money',
      message: 'commitment variance failed',
      errorText: l10n.leaseMatchRefused,
      action: () async {
        sent = await ref
            .read(commitmentCommandProvider)
            .acceptVariance(
              workspaceId,
              occurrenceId: occurrence.id,
              match: match,
              reason: reason,
              requestId: newRequestId(),
            );
      },
    );
    ref.invalidate(leaseCommitmentsProvider(_key));
    final outcome = sent;
    if (ok && outcome != null && context.mounted) {
      AppSnack.success(
        context,
        outcome.held ? l10n.leaseVarianceSent : l10n.leaseVarianceDone,
      );
    }
  }

  Future<String?> _askReason(
    BuildContext context, {
    String? title,
    String? label,
    String? action,
  }) {
    final controller = TextEditingController();
    return showAppDialog<String>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: Text(title ?? dialog.l10n.leaseMatchReverseTitle),
        content: AppTextField(
          key: const ValueKey('match-reverse-reason'),
          controller: controller,
          label: label ?? dialog.l10n.leaseMatchReverseReason,
          maxLength: TextLimits.commitmentReverseReason,
        ),
        actions: [
          TextButton(
            key: const ValueKey('match-reverse-cancel'),
            onPressed: () => Navigator.of(dialog).pop(),
            child: Text(MaterialLocalizations.of(dialog).cancelButtonLabel),
          ),
          FilledButton(
            key: const ValueKey('match-reverse-confirm'),
            onPressed: () => Navigator.of(dialog).pop(controller.text),
            child: Text(action ?? dialog.l10n.leaseMatchReverseAction),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final money = appFormatOf(context).moneyIn(currencyCode);
    final page = ref.watch(leaseCommitmentsProvider(_key));
    final children = [
        Text(
          intro ?? l10n.leaseCommitmentsIntro,
          style: Theme.of(context).textTheme.bodySmall,
        ),
        page.when(
          loading: () => const LoadingView(),
          error: (e, _) => ReadFailureBanner(
            error: e,
            onRetry: () => ref.invalidate(leaseCommitmentsProvider(_key)),
          ),
          data: (p) => p.occurrences.isEmpty
              ? Text(
                  l10n.leaseCommitmentsEmpty,
                  key: const ValueKey('commitments-empty'),
                )
              : Column(
                  children: [
                    for (final o in p.occurrences)
                      _OccurrenceCard(
                        occurrence: o,
                        money: money,
                        canMatch: canMatch,
                        onMatch: () => _match(context, ref, o),
                        onReverse: (m) => _reverse(context, ref, m),
                        onAcceptVariance: (m) =>
                            _acceptVariance(context, ref, o, m),
                      ),
                  ],
                ),
        ),
    ];
    return inPage
        ? Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: children)
        : SheetShell(title: l10n.leaseCommitments, children: children);
  }
}

class _OccurrenceCard extends StatelessWidget {
  const _OccurrenceCard({
    required this.occurrence,
    required this.money,
    required this.canMatch,
    required this.onMatch,
    required this.onReverse,
    required this.onAcceptVariance,
  });

  final CommitmentOccurrence occurrence;
  final MoneyFormat money;
  final bool canMatch;
  final VoidCallback onMatch;
  final ValueChanged<CommitmentMatch> onReverse;
  final ValueChanged<CommitmentMatch> onAcceptVariance;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final o = occurrence;
    return Card(
      key: ValueKey('commitment-${o.id}'),
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.sm),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '${appFormatOf(context).dates(DateShape.date).format(o.dueOn)} · '
              '${_stateLabel(l10n, o.state)}',
              key: ValueKey('commitment-state-${o.id}'),
              style: Theme.of(context).textTheme.titleSmall,
            ),
            Text(
              l10n.leaseCommitmentLine(
                money.formatMinor(o.expectedCents),
                money.formatMinor(o.matchedCents),
              ),
            ),
            for (final m in o.matches) ...[
              _MatchTile(
                match: m,
                money: money,
                canReverse: canMatch && !m.reversed,
                onReverse: () => onReverse(m),
              ),
              // #2575 — the bill is above a month matched in full: the
              // difference is a decision, never absorbed in silence.
              if (canMatch &&
                  !m.isVariance &&
                  !m.reversed &&
                  m.lineUnallocatedCents > 0 &&
                  o.remainingCents <= 0)
                TextButton(
                  key: ValueKey('commitment-variance-${m.id}'),
                  onPressed: () => onAcceptVariance(m),
                  child: Text(l10n.leaseVarianceAccept),
                ),
            ],
            if (canMatch && o.remainingCents > 0)
              TextButton(
                key: ValueKey('commitment-match-add-${o.id}'),
                onPressed: onMatch,
                child: Text(l10n.leaseMatchAction),
              ),
          ],
        ),
      ),
    );
  }
}

class _MatchTile extends StatelessWidget {
  const _MatchTile({
    required this.match,
    required this.money,
    required this.canReverse,
    required this.onReverse,
  });

  final CommitmentMatch match;
  final MoneyFormat money;
  final bool canReverse;
  final VoidCallback onReverse;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final m = match;
    return ListTile(
      key: ValueKey('commitment-match-${m.id}'),
      dense: true,
      contentPadding: EdgeInsets.zero,
      title: Text(
        m.isVariance
            ? l10n.leaseVarianceLineText(
                m.reference,
                money.formatMinor(m.allocatedCents),
              )
            : l10n.leaseMatchLineText(
                m.reference,
                money.formatMinor(m.allocatedCents),
              ),
      ),
      subtitle: m.reversed
          ? Text(l10n.leaseMatchWasReversed)
          : m.isVariance
          ? Text(m.reason)
          : m.lineUnallocatedCents > 0
          ? Text(l10n.leaseMatchVariance(money.formatMinor(m.lineUnallocatedCents)))
          : null,
      trailing: canReverse
          ? TextButton(
              key: ValueKey('commitment-reverse-${m.id}'),
              onPressed: onReverse,
              child: Text(l10n.leaseMatchReverse),
            )
          : null,
    );
  }
}
