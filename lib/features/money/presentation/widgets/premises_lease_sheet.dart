// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/i18n/app_format.dart';
import '../../../../core/i18n/format_controller.dart';
import '../../../../core/i18n/money_format.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/navigation/needed_function.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/ui/app_sheet.dart';
import '../../../../core/ui/app_snack.dart';
import '../../../../core/ui/async_read_body.dart';
import '../../../../core/ui/form_sheet.dart';
import '../../../../core/ui/loading_view.dart';
import '../../../../l10n/app_localizations.dart';
import '../../domain/lease_entries.dart';
import '../../domain/lease_use.dart';
import '../../domain/premises_lease.dart';
import '../../providers/lease_rent_seam.dart';
import '../../providers/premises_lease_providers.dart';
import '../settlement_texts.dart';
import 'lease_commitments_sheet.dart';
import 'premises_lease_after.dart';
import 'premises_lease_dialogs.dart';
import 'premises_lease_flow.dart';
import 'premises_lease_notice_dialog.dart';
import 'premises_lease_places.dart';
import 'premises_lease_settlement_dialog.dart';
import 'premises_lease_term_dialogs.dart';
import 'premises_lease_use.dart';

/// Opens the premises lease of [workspaceId], or only the lease [leaseId] of it. The caller decides when to offer
/// it; the server decides who reads and who writes.
Future<void> showPremisesLeaseSheet(
  BuildContext context,
  String workspaceId, {
  required String currencyCode,
  required bool canManage,
  bool canMatch = false,
  String? leaseId,
}) => showAppSheet<void>(
  context: context,
  isScrollControlled: true,
  builder: (_) => PremisesLeaseView(
    workspaceId: workspaceId,
    currencyCode: currencyCode,
    canManage: canManage,
    canMatch: canMatch,
    leaseId: leaseId,
  ),
);

String _leaseStatusLabel(AppLocalizations l10n, LeaseStatus status) =>
    switch (status) {
      LeaseStatus.draft => l10n.purchasesStateDraft,
      LeaseStatus.active => l10n.leaseStatusActive,
      LeaseStatus.noticeGiven => l10n.leaseStatusNotice,
      LeaseStatus.ended => l10n.leaseStatusEnded,
    };

/// The leases, each with its terms and their history, and the doors to add a
/// lease, a term and notice for who may.
@visibleForTesting
class PremisesLeaseView extends ConsumerWidget {
  const PremisesLeaseView({
    required this.workspaceId,
    required this.currencyCode,
    required this.canManage,
    this.canMatch = false,
    this.leaseId,
    super.key,
  });

  final String workspaceId;
  final String currencyCode;
  final bool canManage;

  /// Whether the signed-in person may link supplier bills (managePurchases).
  final bool canMatch;

  /// The one lease to show, for whoever comes from a place it covers; null shows all.
  final String? leaseId;

  Future<void> _open(
    BuildContext context,
    WidgetRef ref,
    Future<bool?> Function() dialog,
  ) async {
    final saved = await dialog();
    if (saved != true) return;
    ref.invalidate(premisesLeasesProvider(workspaceId));
    if (context.mounted) AppSnack.success(context, context.l10n.leaseSaved);
  }

  /// Makes a change that may end a place's time, reads the leases again and says what ends with it.
  Future<void> _change(BuildContext context, WidgetRef ref, Future<LeaseEnding?> Function() dialog) async {
    final ending = await dialog();
    if (ending == null) return;
    ref.invalidate(premisesLeasesProvider(workspaceId));
    if (context.mounted) await sayLeaseEnding(context, ending);
  }

  /// Records a lease, or goes on with the draft [lease] at the step [at], and says what came of it.
  Future<void> _record(BuildContext context, {PremisesLease? lease, LeaseStep at = LeaseStep.premises}) async {
    final left = await showLeaseFlow(context, workspaceId, currencyCode: currencyCode, lease: lease, at: at);
    if (left == null || !context.mounted) return;
    final l10n = context.l10n;
    AppSnack.success(context, left.status == LeaseStatus.draft ? l10n.leaseDraftSaved : l10n.leaseRuns);
  }

  /// The card of [lease] with the changes it takes from who may.
  Widget _card(BuildContext context, WidgetRef ref, PremisesLease lease) => _LeaseCard(
    lease: lease,
    currencyCode: currencyCode,
    rentLine: lease.status == LeaseStatus.active || lease.status == LeaseStatus.noticeGiven
        ? ref.watch(leaseRentLineProvider)?.line(workspaceId, lease.id)
        : null,
    onCommitments: () async {
      await showLeaseCommitmentsSheet(
        context,
        workspaceId,
        lease.id,
        currencyCode: currencyCode,
        canMatch: canMatch,
        lessorSupplierId: lease.supplierId,
      );
      // a bill may have been linked there, or taken back
      if (context.mounted) ref.read(leaseRentLineProvider)?.readAgain(workspaceId, lease.id);
    },
    onUse: lease.status == LeaseStatus.draft || lease.places.isEmpty
        ? null
        : () => showLeaseUseSheet(context, workspaceId, lease),
    onTerm: !canManage || lease.terminated
        ? null
        : lease.status == LeaseStatus.draft
        ? () => _record(context, lease: lease, at: LeaseStep.start)
        : () => _open(
            context,
            ref,
            () => showLeaseTermDialog(
              context,
              workspaceId,
              lease,
            ),
          ),
    onNotice:
        !canManage || lease.status != LeaseStatus.active
        ? null
        : () => _change(
            context,
            ref,
            () => showLeaseNoticeDialog(
              context,
              workspaceId,
              lease,
            ),
          ),
    onSettle:
        !canManage ||
            lease.status == LeaseStatus.draft ||
            !lease.terms.any(
              (t) =>
                  t.kind ==
                  LeaseTermKind.serviceChargeAdvance,
            )
        ? null
        : () => _open(
            context,
            ref,
            () => showLeaseSettlementDialog(
              context,
              workspaceId,
              lease,
            ),
          ),
    onEdit: !canManage || lease.terminated
        ? null
        : lease.status == LeaseStatus.draft
        ? () => _record(context, lease: lease)
        : () => _change(
            context,
            ref,
            () => showLeaseDialog(
              context,
              workspaceId,
              lease: lease,
            ),
          ),
  );

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final leases = ref.watch(premisesLeasesProvider(workspaceId));
    return SheetShell(
      title: l10n.leaseTitle,
      children: [
        Text(l10n.leaseIntro, style: Theme.of(context).textTheme.bodySmall),
        if (canManage && leaseId == null)
          NeedsFunction(
            function: NeededFunction.expenses,
            button: (context, {required ready}) => FilledButton.icon(
              key: const ValueKey('lease-add'),
              onPressed: ready
                  ? () => _record(context)
                  : null,
              icon: const Icon(Icons.add),
              label: Text(l10n.leaseAdd),
            ),
          ),
        leases.when(
          loading: () => const LoadingView(),
          error: (e, _) => ReadFailureBanner(
            error: e,
            onRetry: () => ref.invalidate(premisesLeasesProvider(workspaceId)),
          ),
          data: (all) => switch ([for (final l in all) if (leaseId == null || l.id == leaseId) l]) {
            [] => Padding(
              padding: const EdgeInsets.only(top: AppSpacing.md),
              child: Text(l10n.leaseEmpty, key: const ValueKey('lease-empty')),
            ),
            final rows => Column(children: [for (final lease in rows) _card(context, ref, lease)]),
          },
        ),
      ],
    );
  }
}

class _LeaseCard extends StatelessWidget {
  const _LeaseCard({
    required this.lease,
    required this.currencyCode,
    required this.onTerm,
    required this.onNotice,
    required this.onSettle,
    required this.onEdit,
    required this.onCommitments,
    required this.rentLine,
    required this.onUse,
  });

  /// What spreads the rent; null for a lease that does not run, and for whoever may not read it.
  final Widget? rentLine;
  final PremisesLease lease;
  final String currencyCode;
  final VoidCallback? onTerm;
  final VoidCallback? onNotice;
  final VoidCallback? onSettle;
  final VoidCallback? onEdit;
  final VoidCallback onCommitments;

  /// Shows how its places are used; null while there is nothing to show.
  final VoidCallback? onUse;

  /// Whether the card offers any change of the lease.
  bool get _changes => [onEdit, onTerm, onSettle, onNotice].any((change) => change != null);

  /// What can be done with the lease: its commitments at any time, and the changes it takes, active while [ready].
  Widget _buttons(BuildContext context, {required bool ready}) {
    final l10n = context.l10n;
    final draft = lease.status == LeaseStatus.draft;
    return Wrap(
      spacing: AppSpacing.sm,
      children: [
        TextButton(
          key: ValueKey('lease-commitments-${lease.id}'),
          onPressed: onCommitments,
          child: Text(l10n.leaseCommitments),
        ),
        if (onUse != null)
          TextButton(key: ValueKey('lease-use-${lease.id}'), onPressed: onUse, child: Text(l10n.leaseUseTitle)),
        for (final (key, change, label) in [
          ('lease-edit', onEdit, draft ? l10n.leaseContinue : l10n.taskWizardEdit),
          ('lease-term-add', onTerm, draft ? l10n.leaseActivate : l10n.leaseAddTerm),
          ('lease-settle', onSettle, l10n.leaseSettle),
          ('lease-notice', onNotice, l10n.leaseGiveNotice),
        ])
          if (change != null)
            TextButton(
              key: ValueKey('$key-${lease.id}'),
              onPressed: ready ? change : null,
              child: Text(label),
            ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final money = appFormatOf(context).moneyIn(currencyCode);
    String day(DateTime d) => appFormatOf(context).dates(DateShape.date).format(d);
    return Card(
      key: ValueKey('lease-${lease.id}'),
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.md),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              lease.premises,
              style: Theme.of(context).textTheme.titleMedium,
            ),
            Text(
              '${l10n.leaseLessor(lease.supplierName)} · '
              '${_leaseStatusLabel(l10n, lease.status)}',
              key: ValueKey('lease-status-${lease.id}'),
            ),
            Text(l10n.leaseStarted(day(lease.startsOn))),
            if (lease.fixedUntil != null)
              Text(l10n.leaseFixedUntil(day(lease.fixedUntil!))),
            if (lease.noticeDeadline != null && !lease.terminated)
              Text(
                l10n.leaseNoticeDeadline(day(lease.noticeDeadline!)),
                key: ValueKey('lease-deadline-${lease.id}'),
              ),
            if (lease.depositCents > 0)
              Text(l10n.leaseDeposit(money.formatMinor(lease.depositCents))),
            if (lease.indexationNote.isNotEmpty) Text(lease.indexationNote),
            const SizedBox(height: AppSpacing.sm),
            LeasePlaceLines(lease: lease),
            const SizedBox(height: AppSpacing.sm),
            Text(
              l10n.leaseTermsHeading,
              style: Theme.of(context).textTheme.labelLarge,
            ),
            for (final t in lease.terms)
              ListTile(
                key: ValueKey('lease-term-${t.id}'),
                dense: true,
                contentPadding: EdgeInsets.zero,
                title: Text(
                  t.effectiveTo == null
                      ? l10n.leaseTermLine(
                          t.kind == LeaseTermKind.other
                              ? leaseTermLabel(l10n, day, t)
                              : leaseTermKindLabel(l10n, t.kind),
                          money.formatMinor(t.amountCents),
                          day(t.effectiveFrom),
                        )
                      : l10n.leaseTermLineClosed(
                          t.kind == LeaseTermKind.other
                              ? leaseTermLabel(l10n, day, t)
                              : leaseTermKindLabel(l10n, t.kind),
                          money.formatMinor(t.amountCents),
                          day(t.effectiveFrom),
                          day(t.effectiveTo!),
                        ),
                ),
              ),
            ?rentLine,
            _SettlementLines(lease: lease, money: money),
            if (lease.terminated) ...[
              Text(
                l10n.leaseEndsOn(
                  day(lease.effectiveEnd!),
                  lease.terminationReason,
                ),
                key: ValueKey('lease-end-${lease.id}'),
              ),
              if (lease.depositDueBackCents > 0)
                Text(
                  l10n.leaseDepositBack(
                    money.formatMinor(lease.depositDueBackCents),
                  ),
                  key: ValueKey('lease-deposit-back-${lease.id}'),
                ),
              if (lease.occurrencesAfterEnd > 0)
                Text(l10n.leaseOccurrencesAfter(lease.occurrencesAfterEnd)),
            ],
            // reading what is due needs nothing more; only a card that offers a change says what a change needs
            if (_changes)
              NeedsFunction(function: NeededFunction.expenses, button: _buttons)
            else
              _buttons(context, ready: false),
          ],
        ),
      ),
    );
  }
}

/// The settlements of the service charges: what was billed against the
/// advances, and what is owed or credited.
class _SettlementLines extends StatelessWidget {
  const _SettlementLines({required this.lease, required this.money});

  final PremisesLease lease;
  final MoneyFormat money;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    String day(DateTime d) => appFormatOf(context).dates(DateShape.date).format(d);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final s in lease.settlements)
          Text(
            key: ValueKey('lease-settlement-${s.id}'),
            s.creditCents > 0
                ? l10n.leaseSettlementCredit(
                    day(s.periodStart),
                    day(s.periodEnd),
                    money.formatMinor(s.creditCents),
                  )
                : l10n.leaseSettlementOwed(
                    day(s.periodStart),
                    day(s.periodEnd),
                    money.formatMinor(s.owedCents),
                    day(s.dueOn),
                  ),
          ),
      ],
    );
  }
}
