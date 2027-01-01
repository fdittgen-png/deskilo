// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The decision on a purchase document as its page shows it, from every entrance: the same read says what the reader can
// do now, for whom it waits otherwise, and what was decided alone. A read that failed is said and offers no decision.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/i18n/app_format.dart';
import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/navigation/feature_sheets.dart';
import '../../../../core/privacy/recording_providers.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/time/business_calendar.dart';
import '../../../../core/ui/async_read_body.dart';
import '../../../../core/ui/loading_view.dart';
import '../../../../l10n/dictionary_labels.dart';
import '../../domain/purchase.dart';
import '../../providers/purchase_approval_provider.dart';
import '../../providers/purchase_providers.dart';
import '../own_decision_words.dart';
import 'purchase_decision_bar.dart';

/// The setting that lets one person decide their own up to an amount.
const _ownLimitKey = 'purchase.single_approval_below_units';

/// What can be done with [detail], for whom it waits, and what was decided alone.
class PurchaseDecisionSection extends ConsumerWidget {
  const PurchaseDecisionSection({
    required this.workspaceId,
    required this.detail,
    required this.canCapture,
    required this.canDecide,
    this.closeOnDecision = false,
    super.key,
  });

  final String workspaceId;
  final PurchaseDetail detail;
  final bool canCapture;

  /// False where the page only shows the document: nothing is offered, whatever the reader could do.
  final bool canDecide;
  final bool closeOnDecision;

  /// A bill not sent yet has nothing to decide, and a receipt is decided as an expense: it is asked only for what was
  /// done with the claim it gave.
  bool get _asks => switch (detail.summary.kind) {
    PurchaseKind.bill => detail.summary.state != PurchaseState.draft,
    PurchaseKind.creditNote => true,
    PurchaseKind.memberReceipt => detail.obligations.isNotEmpty,
  };

  /// The document waits for a decision (a credit note, to be applied to its bill).
  bool get _open => switch (detail.summary.kind) {
    PurchaseKind.bill => detail.summary.state == PurchaseState.pending,
    PurchaseKind.creditNote => detail.summary.state == PurchaseState.draft,
    PurchaseKind.memberReceipt => false,
  };

  /// Changes the amount one person decides alone, then asks again: this document may be below it now.
  Future<void> _setLimit(BuildContext context, WidgetRef ref) async {
    final saved = await openSettingEdit(context, ref, workspaceId: workspaceId, key: _ownLimitKey);
    if (!saved || !context.mounted) return;
    ref
      ..invalidate(purchaseDecisionProvider)
      ..invalidate(purchaseApprovalPageProvider)
      ..invalidate(purchaseDetailProvider)
      ..invalidate(payablesProvider(workspaceId))
      ..invalidate(toPayProvider);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final key = (workspaceId: workspaceId, purchaseId: detail.summary.id);
    // a withdrawn bill and its withdrawal are decided: only who did it alone is told
    final over = detail.summary.withdrawal != null;
    if (!_asks) return _bar(null);
    final read = ref.watch(purchaseDecisionProvider(key));
    if (read.hasError) {
      return ReadFailureBanner(
        error: read.error!,
        retryKey: const ValueKey('purchase-decision-retry'),
        onRetry: () => ref.invalidate(purchaseDecisionProvider(key)),
      );
    }
    final state = read.value;
    if (state == null) return const LoadingView();
    if (read.isLoading) {
      // an answer being read again may no longer hold: nothing is offered on it. The bar keeps its place in the tree,
      // because the reason for a rejection is asked from it (#5851)
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [if (!over) _bar(null), const LoadingView()],
      );
    }
    final l10n = context.l10n;
    final waits = _open && !state.canApprove;
    final live = liveDecisionText(l10n, state.rule, state.live, filming: ref.watch(recordingPrivacyProvider));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (!over) _bar(state),
        if (live != null && !over) Text(live, key: const ValueKey('purchase-live-decides')),
        // the state line of a bill names them already
        if (waits && detail.summary.kind != PurchaseKind.bill)
          Text(
            decisionWaitingText(l10n, state.waits, filming: ref.watch(recordingPrivacyProvider)),
            key: const ValueKey('purchase-waiting-for'),
          ),
        if (waits && canDecide && state.maySetLimit)
          TextButton.icon(
            key: const ValueKey('purchase-allow-limit'),
            onPressed: () => _setLimit(context, ref),
            icon: const Icon(Icons.tune),
            label: Text(l10n.decideAllowLimit),
          ),
        if (state.history.isNotEmpty) PurchaseSoleHistory(history: state.history),
      ],
    );
  }

  Widget _bar(PurchaseDecisionState? state) => PurchaseDecisionBar(
    workspaceId: workspaceId,
    detail: detail,
    canCapture: canCapture,
    canDecide: canDecide && (state?.canApprove ?? false),
    canReject: state?.canReject ?? false,
    rule: state?.rule,
    closeOnDecision: closeOnDecision,
  );
}

/// The decisions somebody took alone on the document: as the only person who could, or on the test side.
@visibleForTesting
class PurchaseSoleHistory extends ConsumerWidget {
  const PurchaseSoleHistory({required this.history, super.key});

  final List<SoleDecision> history;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final format = appFormatOf(context);
    final filming = ref.watch(recordingPrivacyProvider);
    final calendar = ref.watch(businessCalendarProvider);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: AppSpacing.sm),
        Text(
          // on the test side somebody else could have decided: the heading says only what is true of every line
          history.any((h) => h.testSide) ? l10n.testSideHistoryTitle : l10n.decideHistoryTitle,
          style: Theme.of(context).textTheme.titleSmall,
        ),
        for (final h in history)
          ListTile(
            key: ValueKey('purchase-sole-${h.id}'),
            contentPadding: EdgeInsets.zero,
            dense: true,
            title: Text(
              l10n.decideHistoryLine(
                l10n.soleDecisionLabel(SoleDecisionKind.nameOf(h.what)),
                format.moneyIn(h.currency).formatMinor(h.amountCents),
              ),
            ),
            subtitle: Text(
              [
                if (h.who.isNotEmpty) decisionPeople(l10n, (who: [h.who], more: 0), filming: filming),
                if (h.at case final at?) format.dates(DateShape.date).format(businessDayOf(calendar, at)),
                if (h.testSide) l10n.testSideDecidedAlone,
              ].join(' · '),
            ),
          ),
      ],
    );
  }
}
