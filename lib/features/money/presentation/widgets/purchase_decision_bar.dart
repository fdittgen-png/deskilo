// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/ids/request_id.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/realtime/saved_to.dart';
import '../../../../core/text/text_limits.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/trace/guarded.dart';
import '../../../../core/trace/trace_logger.dart';
import '../../../../core/ui/app_snack.dart';
import '../../../../core/ui/form_kit.dart';
import '../../../../core/ui/open_modal.dart';
import '../../application/purchase_bill_match.dart';
import '../../application/saved_bill.dart';
import '../../domain/purchase.dart';
import '../../domain/purchase_status.dart';
import '../../providers/purchase_approval_provider.dart';
import '../../providers/purchase_order_providers.dart';
import '../../providers/purchase_providers.dart';
import '../own_decision_words.dart';
import 'purchase_bill_date_missing.dart';
import 'purchase_dialogs.dart';

/// What can be done to a supplier bill from its detail: send a captured
/// draft for approval, or, as far as the server says the reader may, approve or
/// reject it, or apply a credit note to its bill. The server decides again on every write.
class PurchaseDecisionBar extends ConsumerWidget {
  const PurchaseDecisionBar({
    required this.workspaceId,
    required this.detail,
    required this.canCapture,
    required this.canDecide,
    this.canReject = true,
    this.rule,
    this.closeOnDecision = false,
    super.key,
  });

  final String workspaceId;
  final PurchaseDetail detail;
  final bool canCapture;
  final bool canDecide;
  final bool canReject;

  /// Why the reader decides their own document: the button says so when nobody else can.
  final OwnDecisionRule? rule;
  final bool closeOnDecision;

  void _refresh(WidgetRef ref) {
    ref
      ..invalidate(purchaseApprovalPageProvider)
      ..invalidate(purchaseApprovalDetailProvider)
      ..invalidate(purchaseDecisionProvider)
      ..invalidate(purchaseDetailProvider)
      ..invalidate(purchasesProvider(workspaceId))
      ..invalidate(payablesProvider(workspaceId))
      ..invalidate(toPayProvider);
  }

  /// Opens the form with everything the draft holds; the page is read again once it was saved.
  Future<void> _edit(BuildContext context, WidgetRef ref) async {
    SavedBill? saved;
    final ok = await runGuarded(
      context,
      domain: 'money',
      message: 'the draft bill was not opened',
      errorText: context.l10n.purchaseBillReadFailed,
      action: () async => saved = await readSavedBill(ref, workspaceId, detail),
    );
    final draft = saved;
    if (!ok || draft == null || !context.mounted) return;
    final saves = SavedTables(ref, const ['purchase_documents']);
    if (await showPurchaseBillDialog(context, workspaceId, saved: draft) != true || !context.mounted) return;
    _refresh(ref);
    await saves.readAgain();
  }

  /// Says that the bill has no date yet and leads to where it is given.
  Future<void> _askDate(BuildContext context, WidgetRef ref) async {
    final edit = await showAppDialog<bool>(
      context: context,
      builder: (_) => const PurchaseBillDateMissing(),
    );
    if (edit == true && context.mounted) await _edit(context, ref);
  }

  /// Sends the draft for approval; one without a date is refused with the way to give it.
  Future<void> _submit(BuildContext context, WidgetRef ref) async {
    var undated = false;
    final ok = await runGuarded(
      context,
      domain: 'money',
      message: 'bill submit failed',
      errorText: context.l10n.purchasesSubmitRefused,
      action: () async {
        try {
          await ref
              .read(purchaseCommandProvider)
              .submit(workspaceId, detail, newRequestId());
        } on Object catch (e, st) {
          if (!refusesUndatedBill(e)) rethrow;
          TraceLogger.instance.warn('money', 'a bill without a date was not sent', error: e, stackTrace: st);
          undated = true;
        }
      },
    );
    if (undated) {
      if (context.mounted) await _askDate(context, ref);
      return;
    }
    if (!context.mounted) return;
    _refresh(ref);
    if (ok && context.mounted) {
      AppSnack.success(context, context.l10n.purchasesSubmitted);
    }
  }

  Future<void> _applyCredit(BuildContext context, WidgetRef ref) async {
    final ok = await runGuarded(
      context,
      domain: 'money',
      message: 'credit note application failed',
      errorText: context.l10n.purchasesCreditRefused,
      action: () async {
        await ref
            .read(purchaseCommandProvider)
            .applyCredit(workspaceId, detail, newRequestId());
      },
    );
    _refresh(ref);
    if (ok && context.mounted) {
      AppSnack.success(context, context.l10n.purchasesCreditApplied);
    }
  }

  Future<void> _decide(
    BuildContext context,
    WidgetRef ref, {
    required bool approve,
  }) async {
    final reason = approve ? '' : await _askReason(context);
    if (!approve && (reason == null || reason.trim().isEmpty)) return;
    if (!context.mounted) return;
    if (approve && await _matchWorsened(ref)) {
      if (context.mounted) AppSnack.error(context, context.l10n.purchaseMatchChanged);
      return;
    }
    if (!context.mounted) return;
    final reads = ref.read(purchaseDecisionReadsProvider);
    final commands = ref.read(purchaseCommandProvider);
    final ok = await runGuarded(
      context,
      domain: 'money',
      message: 'bill decision failed',
      errorText: context.l10n.purchasesDecisionRefused,
      action: () async {
        // asked again before it is sent: who may decide can have changed since the page was read
        final current = await reads.decision(workspaceId, detail.summary.id);
        if (!context.mounted ||
            current.revision != detail.revision ||
            (approve ? !current.canApprove : !current.canReject)) {
          throw StateError('purchase approval changed');
        }
        await commands.decide(
          workspaceId,
          detail,
          approve: approve,
          reason: reason ?? '',
          requestId: newRequestId(),
        );
      },
    );
    if (!context.mounted) return;
    _refresh(ref);
    if (ok && closeOnDecision) {
      Navigator.of(context).pop();
    }
    if (ok && !closeOnDecision) {
      final held = approve && await _waitsForItsGoods(ref);
      if (!context.mounted) return;
      final l10n = context.l10n;
      AppSnack.success(
        context,
        !approve
            ? l10n.purchasesRejectedDone
            : held
            ? l10n.purchasesApprovedHeld
            : l10n.purchasesApprovedDone,
      );
    }
  }

  /// Whether the bill approved a moment ago may not be paid yet, because it differs from the goods accepted. An answer
  /// that did not come says no: the page shows the state once it is read.
  Future<bool> _waitsForItsGoods(WidgetRef ref) async {
    try {
      final now = await ref.read(purchaseDetailProvider((workspaceId: workspaceId, purchaseId: detail.summary.id)).future);
      return billStateOf(now.summary, now.obligations).kind == BillStateKind.onHold;
    } on Object catch (e, st) {
      TraceLogger.instance.warn('money', 'the approved bill was not read again', error: e, stackTrace: st);
      return false;
    }
  }

  /// #4964 -- the comparison the person saw, read again before approving: a bill approved meanwhile against the
  /// same goods stops the approval, and the comparison is shown anew. The server decides again (its variance hold).
  Future<bool> _matchWorsened(WidgetRef ref) async {
    final s = detail.summary;
    final key = (workspaceId: workspaceId, purchaseId: s.id, currency: s.currency);
    final seen = ref.read(billMatchProvider(key)).value;
    if (seen == null || seen.of == null) return false;
    final BillMatchView fresh;
    try {
      fresh = await ref.read(billMatchNowProvider)(key, ref.read(purchaseUnitStepProvider(workspaceId)).value);
    } on Object catch (e, st) {
      // not read again: the server's variance hold still decides the approval
      TraceLogger.instance.warn('money', 'the bill comparison was not read again', error: e, stackTrace: st);
      return false;
    }
    if (!billMatchWorsened(seen.comparison, fresh.comparison)) return false;
    ref.invalidate(billMatchProvider(key));
    return true;
  }

  Future<String?> _askReason(BuildContext context) {
    final controller = TextEditingController();
    return showAppDialog<String>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: Text(dialog.l10n.purchasesRejectTitle),
        content: AppTextField(
          key: const ValueKey('purchase-reject-reason'),
          controller: controller,
          label: dialog.l10n.purchasesRejectReason,
          maxLength: TextLimits.purchaseRejectReason,
        ),
        actions: [
          TextButton(
            key: const ValueKey('purchase-reject-cancel'),
            onPressed: () => Navigator.of(dialog).pop(),
            child: Text(MaterialLocalizations.of(dialog).cancelButtonLabel),
          ),
          FilledButton(
            key: const ValueKey('purchase-reject-confirm'),
            onPressed: () => Navigator.of(dialog).pop(controller.text),
            child: Text(dialog.l10n.purchasesRejectAction),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final s = detail.summary;
    if (s.kind == PurchaseKind.creditNote) {
      if (!canDecide || s.state != PurchaseState.draft) {
        return const SizedBox.shrink();
      }
      return Padding(
        padding: const EdgeInsets.only(top: AppSpacing.sm),
        child: FilledButton(
          key: const ValueKey('purchase-apply-credit'),
          onPressed: () => _applyCredit(context, ref),
          child: Text(ownActionLabel(l10n, l10n.purchasesApplyCreditAction, rule)),
        ),
      );
    }
    if (s.kind != PurchaseKind.bill) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: AppSpacing.sm),
      child: Wrap(
        spacing: AppSpacing.sm,
        children: [
          if (canCapture && s.state == PurchaseState.draft) ...[
            FilledButton(
              key: const ValueKey('purchase-submit'),
              onPressed: () => _submit(context, ref),
              child: Text(l10n.purchasesSubmitAction),
            ),
            OutlinedButton(
              key: const ValueKey('purchase-edit'),
              onPressed: () => _edit(context, ref),
              child: Text(l10n.taskWizardEdit),
            ),
          ],
          if (canDecide && s.state == PurchaseState.pending) ...[
            FilledButton(
              key: const ValueKey('purchase-approve'),
              onPressed: () => _decide(context, ref, approve: true),
              child: Text(ownActionLabel(l10n, l10n.purchasesApproveAction, rule)),
            ),
            if (canReject)
              OutlinedButton(
                key: const ValueKey('purchase-reject'),
                onPressed: () => _decide(context, ref, approve: false),
                child: Text(l10n.purchasesRejectAction),
              ),
          ],
        ],
      ),
    );
  }
}
