// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Money in that may be a supplier's refund: the credits it could pay back, each
// matched with one click, and the undo of the refunds it carries already.
import 'package:flutter/material.dart';

import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/ui/form_kit.dart';
import '../../../../core/ui/open_modal.dart';
import '../../domain/bank/bank_records.dart';

/// What the person chose: a [credit] to match, [undo] of what the movement carries, or neither to decide otherwise.
typedef BankSupplierRefundChoice = ({SupplierRefund? credit, bool undo});

/// Asks which credit [line] pays back; [offerOthers] when the person may match it to something else. Null: closed.
Future<BankSupplierRefundChoice?> showBankSupplierRefundDialog(
  BuildContext context,
  StoredBankLine line, {
  required bool offerOthers,
}) => showAppDialog<BankSupplierRefundChoice>(
  context: context,
  builder: (context) {
    final l10n = context.l10n;
    final money = line.supplierMoney;
    void answer({SupplierRefund? credit, bool undo = false}) =>
        Navigator.of(context).pop<BankSupplierRefundChoice>((credit: credit, undo: undo));
    return AlertDialog(
      title: Text(l10n.bankSupplierRefundTitle),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(l10n.bankSupplierRefundBody),
            const FormGap.small(),
            for (final r in money.refunds)
              BankSupplierRefundTile(
                tileKey: ValueKey('bank-refund-carried-${r.creditId}'),
                refund: r,
                currency: line.currency,
              ),
            for (final c in money.credits)
              BankSupplierRefundTile(
                tileKey: ValueKey('bank-refund-credit-${c.creditId}'),
                refund: c,
                currency: line.currency,
                onTap: () => answer(credit: c),
              ),
          ],
        ),
      ),
      actions: [
        TextButton(
          key: const ValueKey('bank-refund-cancel'),
          onPressed: () => Navigator.of(context).pop(),
          child: Text(l10n.commonCancel),
        ),
        if (money.refunds.isNotEmpty)
          TextButton(
            key: const ValueKey('bank-refund-undo'),
            onPressed: () => answer(undo: true),
            child: Text(l10n.bankSupplierRefundUndo),
          )
        else if (offerOthers)
          TextButton(
            key: const ValueKey('bank-refund-else'),
            onPressed: answer,
            child: Text(l10n.bankPairElse),
          ),
      ],
    );
  },
);

/// One credit note a movement pays back, or could: a click on it matches the movement.
class BankSupplierRefundTile extends StatelessWidget {
  const BankSupplierRefundTile({
    required this.tileKey,
    required this.refund,
    required this.currency,
    this.onTap,
    super.key,
  });

  /// Names the control for tests and the task recorder.
  final Key tileKey;

  final SupplierRefund refund;
  final String currency;

  /// Null for a refund the movement carries already.
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => ListTile(
    key: tileKey,
    contentPadding: EdgeInsets.zero,
    leading: Icon(onTap == null ? Icons.check : Icons.assignment_return_outlined),
    title: Text(context.l10n.bankSupplierRefund(refund.supplier, refund.reference)),
    subtitle: Text(appFormatOf(context).moneyIn(currency).formatMinor(refund.amountCents)),
    onTap: onTap,
  );
}
