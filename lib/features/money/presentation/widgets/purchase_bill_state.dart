// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/i18n/app_format.dart';
import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/privacy/recording_providers.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../l10n/app_localizations.dart';
import '../../domain/purchase.dart';
import '../../domain/purchase_status.dart';
import '../../providers/purchase_approval_provider.dart';
import '../own_decision_words.dart';
import 'purchase_labels.dart';

/// The word for [state], the same on the page of the bill, in the list and on the supplier's page. [doc] gives the words
/// of a document that is no bill, or whose state this app does not know.
String billStateWord(AppLocalizations l10n, BillState state, {PurchaseSummary? doc}) => switch (state.kind) {
  BillStateKind.onHold => l10n.purchasesClaimHeld,
  BillStateKind.toPay => l10n.cashHubToPay,
  BillStateKind.paid => l10n.billStatePaid,
  BillStateKind.settledByCredit => l10n.billStateSettledByCredit,
  BillStateKind.withdrawn => state.replacedBy.isEmpty ? l10n.billStateWithdrawn : l10n.billStateWithdrawnFor(state.replacedBy),
  BillStateKind.draft => l10n.purchasesStateDraft,
  BillStateKind.waiting => l10n.purchasesStatePending,
  BillStateKind.approved => l10n.purchasesStateApproved,
  BillStateKind.rejected => l10n.purchasesStateRejected,
  BillStateKind.cancelled => l10n.purchasesStateCancelled,
  BillStateKind.otherDocument when doc != null && doc.kind == PurchaseKind.creditNote => switch (doc.state) {
    PurchaseState.draft => l10n.supplierCreditNoteStateWaiting,
    PurchaseState.approved => l10n.supplierCreditNoteStateApplied,
    _ => purchaseStateLabel(l10n, doc.state, wire: doc.stateWire),
  },
  BillStateKind.unknown || BillStateKind.otherDocument =>
    purchaseStateLabel(l10n, doc?.state ?? PurchaseState.unknown, wire: doc?.stateWire ?? ''),
};

/// [billStateWord] with what belongs to it: why a bill is held, what is left and when it is due, the day it was paid,
/// what the supplier owes.
String billStateText(AppLocalizations l10n, AppFormat format, BillState state, {required String currency, PurchaseSummary? doc}) {
  String amount(int cents) => format.moneyIn(currency).formatMinor(cents);
  String day(DateTime d) => format.dates(DateShape.date).format(d);
  if (state.paidOn case final paid?) return l10n.billStatePaidOn(day(paid));
  return [
    billStateWord(l10n, state, doc: doc),
    if (state.expectedCents case final expected?) l10n.billStateHeldBecause(amount(expected)),
    if (state.kind == BillStateKind.toPay)
      if (state.leftCents case final left?)
        if (state.partly) l10n.billStateLeft(amount(left)) else amount(left),
    if (state.dueOn case final due?) l10n.purchasesDueOn(day(due)),
    if (state.supplierOwesCents > 0) l10n.billStateSupplierOwes(amount(state.supplierOwesCents)),
  ].join(' · ');
}

/// The sign beside the words, so that a state is never told by colour alone.
IconData _stateIcon(BillStateKind kind) => switch (kind) {
  BillStateKind.draft => Icons.edit_outlined,
  BillStateKind.waiting => Icons.hourglass_empty,
  BillStateKind.onHold => Icons.pause_circle_outline,
  BillStateKind.toPay => Icons.payments_outlined,
  BillStateKind.paid || BillStateKind.approved => Icons.check_circle_outline,
  BillStateKind.settledByCredit => Icons.assignment_return_outlined,
  BillStateKind.withdrawn => Icons.swap_horiz,
  BillStateKind.rejected || BillStateKind.cancelled => Icons.block,
  BillStateKind.unknown => Icons.help_outline,
  BillStateKind.otherDocument => Icons.receipt_long_outlined,
};

/// The state [kind] as its sign and [text] on one line.
class BillStateMark extends StatelessWidget {
  const BillStateMark({required this.kind, required this.text, this.style, this.maxLines, super.key});

  final BillStateKind kind;
  final String text;
  final TextStyle? style;

  /// How many lines the words may take; null for as many as they need.
  final int? maxLines;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    spacing: AppSpacing.xs,
    children: [
      Icon(_stateIcon(kind), size: 18),
      Flexible(
        child: Text(text, style: style, maxLines: maxLines, overflow: maxLines == null ? null : TextOverflow.ellipsis),
      ),
    ],
  );
}

/// The first line of a bill's page: where [detail] stands, and for whom it waits when the reader cannot approve it.
class PurchaseBillStateLine extends ConsumerWidget {
  const PurchaseBillStateLine({required this.workspaceId, required this.detail, super.key});

  final String workspaceId;
  final PurchaseDetail detail;

  /// Who can approve the waiting bill, as the server says it; null while it is not known or when the reader can.
  DecisionWaits? _waits(WidgetRef ref) {
    if (detail.summary.state != PurchaseState.pending) return null;
    final read = ref.watch(purchaseDecisionProvider((workspaceId: workspaceId, purchaseId: detail.summary.id)));
    return switch (read) {
      AsyncData(isLoading: false, :final value) when !value.canApprove => value.waits,
      // An answer being read again may no longer hold, and a failure is said by the section with the buttons.
      _ => null,
    };
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final state = billStateOf(detail.summary, detail.obligations, dueOn: detail.dueOn, waits: _waits(ref));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        BillStateMark(
          key: const ValueKey('purchase-state'),
          kind: state.kind,
          text: billStateText(l10n, appFormatOf(context), state, currency: detail.summary.currency, doc: detail.summary),
          style: Theme.of(context).textTheme.titleSmall,
        ),
        if (state.waits case final waits?)
          Text(
            decisionWaitingText(l10n, waits, filming: ref.watch(recordingPrivacyProvider)),
            key: const ValueKey('purchase-waiting-for'),
          ),
      ],
    );
  }
}
