// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Paying a supplier's bill with what the supplier owes: the offer on the page of the bill, and the dialog that asks for the
// amount once.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/i18n/format_controller.dart';
import '../../../../core/ids/request_id.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/trace/guarded.dart';
import '../../../../core/ui/form_kit.dart';
import '../../../../core/ui/open_modal.dart';
import '../../domain/purchase.dart';
import '../../providers/purchase_providers.dart';
import '../own_decision_words.dart';

/// Says what the supplier of [claim] owes and offers it for the bill; nothing while no credit of theirs is left in the
/// currency of the bill.
class SupplierCreditOffer extends ConsumerWidget {
  const SupplierCreditOffer({required this.workspaceId, required this.claim, required this.onUse, super.key});

  final String workspaceId;
  final PurchaseObligation claim;

  /// Asks for the amount to use of the credit, and is told what the supplier owes with all their credits in this currency.
  final void Function(SupplierCredit credit, int owedCents) onUse;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final credits = switch (ref.watch(supplierCreditsProvider(workspaceId))) {
      AsyncData(:final value) => usableSupplierCredits(value, supplierId: claim.creditorId, currency: claim.currency),
      // Whoever may not read what suppliers owe can still pay the bill: the payment stands beside this.
      _ => const <SupplierCredit>[],
    };
    final credit = credits.firstOrNull;
    if (credit == null) return const SizedBox.shrink();
    final amount = appFormatOf(context).moneyIn(credit.currency).formatMinor(credit.leftCents);
    return Wrap(
      spacing: AppSpacing.sm,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        Text(
          l10n.supplierCreditOffer(credit.supplierName ?? claim.creditorName ?? l10n.purchasesSupplier, amount),
          key: ValueKey('supplier-credit-offer-${claim.id}'),
        ),
        OutlinedButton.icon(
          key: ValueKey('supplier-credit-use-${claim.id}'),
          onPressed: () => onUse(credit, credits.fold(0, (sum, c) => sum + c.leftCents)),
          icon: const Icon(Icons.assignment_return_outlined),
          label: Text(ownActionLabel(l10n, l10n.supplierCreditUse, claim.own?.rule)),
        ),
      ],
    );
  }
}

/// Asks how much of [credit] settles [claim], and settles it. The amount that was used; null when it was left. A refusal
/// keeps the dialog and what was typed, and the same amount sent again is the same request, so it never settles twice.
Future<int?> showSupplierCreditDialog(
  BuildContext context,
  String workspaceId,
  PurchaseObligation claim,
  SupplierCredit credit,
) => showAppDialog<int>(
  context: context,
  builder: (_) => _UseCreditDialog(workspaceId: workspaceId, claim: claim, credit: credit),
);

/// The dialog of [showSupplierCreditDialog].
class _UseCreditDialog extends ConsumerStatefulWidget {
  const _UseCreditDialog({required this.workspaceId, required this.claim, required this.credit});

  final String workspaceId;
  final PurchaseObligation claim;
  final SupplierCredit credit;

  @override
  ConsumerState<_UseCreditDialog> createState() => _UseCreditDialogState();
}

class _UseCreditDialogState extends ConsumerState<_UseCreditDialog> {
  late final _amount = TextEditingController(
    text: amountInputText(_most, currency: widget.claim.currency, locale: appFormatOf(context).locale),
  );
  var _invalid = false;
  int? _attempted;
  var _requestId = newRequestId();

  /// The smaller of what the bill and what the supplier owes.
  int get _most =>
      widget.credit.leftCents < widget.claim.remainingCents ? widget.credit.leftCents : widget.claim.remainingCents;

  /// The typed amount; null when it is none, not above zero, or more than can be used.
  int? get _cents {
    final cents = appFormatOf(context).readAmount(_amount.text, currency: widget.claim.currency, allowNegative: false).minor;
    return cents == null || cents <= 0 || cents > _most ? null : cents;
  }

  @override
  void dispose() {
    _amount.dispose();
    super.dispose();
  }

  /// Settles the bill with the typed amount.
  Future<void> _save() async {
    final cents = _cents;
    setState(() => _invalid = cents == null);
    if (cents == null) return;
    // the same amount retried answers once; another amount is another request
    if (_attempted != null && _attempted != cents) _requestId = newRequestId();
    _attempted = cents;
    final navigator = Navigator.of(context);
    final id = _requestId;
    PurchaseObligation? settled;
    final ok = await runGuarded(
      context,
      domain: 'money',
      message: 'supplier credit use failed',
      requestId: id,
      errorText: context.l10n.supplierCreditUseRefused,
      action: () async {
        settled = await ref
            .read(purchaseCommandProvider)
            .useCredit(widget.workspaceId, widget.claim, widget.credit, amountCents: cents, requestId: id);
      },
    );
    if (!ok || !mounted) return;
    // nothing was sent: the amount no longer fits, and nothing is said to be settled
    if (settled == null) return setState(() => _invalid = true);
    navigator.pop(cents);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final money = appFormatOf(context).moneyIn(widget.claim.currency);
    final credit = widget.credit;
    final cents = _cents;
    return AlertDialog(
      scrollable: true,
      title: Text(l10n.supplierCreditUseTitle),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: AppSpacing.md,
        children: [
          Text(l10n.supplierCreditUseHint(money.formatMinor(credit.leftCents))),
          if (credit.reference.isNotEmpty) Text(l10n.supplierCreditUseFrom(credit.reference)),
          AppAmountField(
            key: const ValueKey('supplier-credit-amount'),
            controller: _amount,
            label: l10n.supplierCreditUseAmount,
            currency: widget.claim.currency,
            allowNegative: false,
            error: _invalid ? l10n.purchasesPayInvalid(money.formatMinor(_most)) : null,
            onChanged: (_) => setState(() => _invalid = false),
          ),
          if (cents != null)
            Text(
              l10n.supplierCreditUseThenOwes(money.formatMinor(widget.claim.remainingCents - cents)),
              key: const ValueKey('supplier-credit-then'),
            ),
        ],
      ),
      actions: [
        TextButton(
          key: const ValueKey('supplier-credit-cancel'),
          onPressed: () => Navigator.of(context).pop(),
          child: Text(MaterialLocalizations.of(context).cancelButtonLabel),
        ),
        FilledButton(
          key: const ValueKey('supplier-credit-save'),
          onPressed: _save,
          child: Text(l10n.supplierCreditUse),
        ),
      ],
    );
  }
}
