// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/i18n/app_format.dart';
import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/privacy/recording_providers.dart';
import '../../../../core/state/keeps_shown_people.dart';
import '../../../../core/state/settled_value.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/ui/app_snack.dart';
import '../../../../core/ui/async_read_body.dart';
import '../../../../core/ui/loading_view.dart';
import '../../../../l10n/app_localizations.dart';
import '../../domain/purchase.dart';
import '../../domain/purchase_status.dart';
import '../../providers/money_providers.dart';
import '../../providers/purchase_providers.dart';
import '../../providers/supplier_balance_provider.dart';
import '../own_decision_words.dart';
import 'purchase_bill_state.dart';
import 'purchase_labels.dart';
import 'purchase_offset_dialog.dart';
import 'purchase_payment_dialogs.dart';

/// Where a claim stands, in words the person can act on: a supplier's as the
/// state of its bill, a member's as "Open · 50.00 remaining", "Applied to
/// invoice N" or "Paid".
String claimStatusLabel(
  AppLocalizations l10n,
  PurchaseObligation o,
  AppFormat format,
) {
  if (o.state == ObligationState.cancelled) return l10n.purchasesClaimCancelled;
  if (o.creditorKind == CreditorKind.supplier) {
    return billStateText(l10n, format, owedStateOf([o]), currency: o.currency);
  }
  if (o.state == ObligationState.held) return l10n.purchasesClaimHeld;
  final invoice = o.appliedInvoice;
  if (invoice != null && o.remainingCents == 0) {
    return l10n.purchasesClaimApplied(invoice.number);
  }
  if (o.remainingCents == 0) return l10n.billStatePaid;
  return l10n.purchasesClaimOpen(
    format.moneyIn(o.currency).formatMinor(o.remainingCents),
  );
}

/// Whether the next step on [o] waits for another person because it is a decision on the reader's own.
bool payableWaits(PurchaseObligation o) => (o.payable || o.releasable) && !o.stepAllowed;

/// Who would take the next step on [o] on the live side, when the reader may only because this is the test side; null
/// when there is no step or another reason allows it.
String? payableLiveText(AppLocalizations l10n, PurchaseObligation o, {bool filming = false}) =>
    o.payable || o.releasable
    ? liveDecisionText(l10n, o.own?.rule, o.own?.live ?? noDecisionWaits, filming: filming)
    : null;

/// The To-pay list: what the space still owes for approved purchases, one
/// group per kind of creditor. A row opens the document behind it.
class PurchasePayablesView extends ConsumerWidget {
  const PurchasePayablesView({
    required this.workspaceId,
    required this.onOpen,
    this.canPay = false,
    this.canOffset = false,
    this.supplierRows,
    this.onPayablesChanged,
    super.key,
  });

  final String workspaceId;
  final void Function(String purchaseId) onOpen;

  /// The signed-in person holds recordOutgoingPayments; the server decides
  /// again on every write.
  final bool canPay;

  /// The signed-in person may also settle an invoice (issueInvoices).
  final bool canOffset;

  /// A supplier-scoped page assembled by the explicit-continuation reader.
  /// Null keeps the existing workspace-wide list.
  final List<PayableRow>? supplierRows;
  final VoidCallback? onPayablesChanged;

  Future<void> _offset(
    BuildContext context,
    WidgetRef ref,
    PurchaseObligation claim,
  ) async {
    final saved = await showOffsetDialog(context, workspaceId, claim);
    ref
      ..invalidate(payablesProvider(workspaceId))
      ..invalidate(supplierBalancesProvider(workspaceId))
      ..invalidate(supplierPayablesPageProvider);
    onPayablesChanged?.call();
    if (saved != true || !context.mounted) return;
    ref.invalidate(invoiceMatchesProvider);
    AppSnack.success(context, context.l10n.purchasesOffsetSaved);
  }

  Future<void> _pay(
    BuildContext context,
    WidgetRef ref,
    PurchaseObligation claim,
  ) async {
    final saved = await showReimbursementDialog(context, workspaceId, claim);
    // Saved or not, the claim is read again: a lost answer may have landed.
    ref
      ..invalidate(payablesProvider(workspaceId))
      ..invalidate(supplierBalancesProvider(workspaceId))
      ..invalidate(supplierPayablesPageProvider);
    onPayablesChanged?.call();
    if (saved != true || !context.mounted) return;
    AppSnack.success(context, context.l10n.purchasesPaySaved);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final payables = supplierRows == null
        ? ref.watch(payablesProvider(workspaceId)).shownRead(keep: ref.watch(keepsShownPeopleProvider))
        : AsyncValue.data(supplierRows!);
    final names = ref.watch(memberLabelsProvider);
    final filming = ref.watch(recordingPrivacyProvider);
    final rows = payables.value;
    if (rows == null) {
      // A failed read is said, never shown as nothing owed.
      return payables.hasError
          ? ReadFailureBanner(
              error: payables.error!,
              onRetry: () => ref.invalidate(payablesProvider(workspaceId)),
            )
          : const LoadingView();
    }
    Widget group(String title, CreditorKind kind) {
      final mine = [
        for (final r in rows)
          if (r.obligation.creditorKind == kind) r,
      ];
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: theme.textTheme.titleSmall),
          if (mine.isEmpty)
            Text(
              l10n.purchasesOwedEmpty,
              key: ValueKey('payables-empty-${kind.wire}'),
            ),
          for (final r in mine)
            ListTile(
              key: ValueKey('payable-${r.obligation.id}'),
              contentPadding: EdgeInsets.zero,
              title: Text(
                l10n.purchasesClaimOwedTo(
                  r.obligation.creditorName ??
                      names[r.obligation.creditorId] ??
                      l10n.seatDayMine,
                ),
              ),
              subtitle: Text(
                [
                  purchaseKindLabel(l10n, r.purchase.kind),
                  if (r.purchase.category.isNotEmpty) r.purchase.category,
                  claimStatusLabel(l10n, r.obligation, appFormatOf(context)),
                  if (payableWaits(r.obligation)) decisionWaitingText(l10n, r.obligation.own!.waits, filming: filming),
                  ?payableLiveText(l10n, r.obligation, filming: filming),
                ].join(' · '),
              ),
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    appFormatOf(context).moneyIn(r.obligation.currency).formatMinor(r.obligation.amountCents),
                  ),
                  if (canPay && r.obligation.payable && r.obligation.stepAllowed)
                    IconButton(
                      key: ValueKey('payable-pay-${r.obligation.id}'),
                      tooltip: ownActionLabel(l10n, l10n.purchasesPayAction, r.obligation.own?.rule),
                      icon: const Icon(Icons.payments_outlined),
                      onPressed: () => _pay(context, ref, r.obligation),
                    ),
                  if (canPay &&
                      canOffset &&
                      r.obligation.payable &&
                      r.obligation.offsetAllowed &&
                      r.obligation.creditorKind == CreditorKind.member)
                    IconButton(
                      key: ValueKey('payable-offset-${r.obligation.id}'),
                      tooltip: ownActionLabel(l10n, l10n.purchasesOffsetAction, r.obligation.own?.offsetRule),
                      icon: const Icon(Icons.swap_horiz),
                      onPressed: () => _offset(context, ref, r.obligation),
                    ),
                ],
              ),
              onTap: () => onOpen(r.purchase.id),
            ),
        ],
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          l10n.purchasesToPayIntro,
          style: theme.textTheme.bodySmall?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: AppSpacing.md),
        if (supplierRows == null) ...[
          group(l10n.purchasesOwedMembers, CreditorKind.member),
          const SizedBox(height: AppSpacing.md),
        ],
        group(l10n.purchasesOwedSuppliers, CreditorKind.supplier),
      ],
    );
  }
}
