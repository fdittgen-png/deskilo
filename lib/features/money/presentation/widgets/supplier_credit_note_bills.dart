// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The bills a supplier's credit note can name: the unpaid ones first, the paid ones under a heading of their own.
import 'package:flutter/material.dart';

import '../../../../core/i18n/app_format.dart';
import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../domain/purchase.dart';

/// The approved bills of [supplierId] among [purchases], split by whether [payables] says that nothing is owed any more.
({List<PurchaseSummary> open, List<PurchaseSummary> paid}) correctableBills(
  List<PurchaseSummary> purchases,
  List<PayableRow> payables, {
  required String? supplierId,
}) {
  final left = <String, int>{};
  for (final row in payables) {
    left.update(row.purchase.id, (sum) => sum + row.obligation.remainingCents, ifAbsent: () => row.obligation.remainingCents);
  }
  final bills = [
    for (final p in purchases)
      if (p.kind == PurchaseKind.bill && p.state == PurchaseState.approved && p.supplierId != null && p.supplierId == supplierId) p,
  ];
  return (
    open: [for (final b in bills) if (left[b.id] != 0) b],
    paid: [for (final b in bills) if (left[b.id] == 0) b],
  );
}

/// The bills to choose from, each with its number, date and amount.
class CreditNoteBillList extends StatelessWidget {
  const CreditNoteBillList({required this.open, required this.paid, required this.onPick, super.key});

  final List<PurchaseSummary> open;
  final List<PurchaseSummary> paid;

  /// Takes the id of the bill that was tapped.
  final ValueChanged<String> onPick;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final format = appFormatOf(context);
    if (open.isEmpty && paid.isEmpty) return Text(l10n.supplierCreditNoteNoBills, key: const ValueKey('credit-note-no-bills'));
    Widget heading(String text) => Text(text, style: Theme.of(context).textTheme.titleSmall);
    Widget tile(PurchaseSummary bill) => ListTile(
      key: ValueKey('credit-note-bill-${bill.id}'),
      contentPadding: EdgeInsets.zero,
      title: Text(bill.reference.isEmpty ? l10n.purchasesKindBill : bill.reference),
      subtitle: switch (bill.dated) {
        final day? => Text(format.dates(DateShape.date).format(day)),
        null => null,
      },
      trailing: Text(format.moneyIn(bill.currency).formatMinor(bill.grossCents)),
      onTap: () => onPick(bill.id),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (open.isNotEmpty) ...[heading(l10n.supplierCreditNoteOpenBills), for (final b in open) tile(b)],
        if (paid.isNotEmpty) ...[heading(l10n.supplierCreditNotePaidBills), for (final b in paid) tile(b)],
      ],
    );
  }
}
