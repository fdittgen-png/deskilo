// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/ui/kit/select_row.dart';
import '../../../../l10n/app_localizations.dart';
import '../../application/issue_month.dart';
import '../../providers/money_providers.dart';
import '../widgets/e_invoice_sheet.dart' show channelGapText;
import 'customer_details_way.dart';
import 'invoice_month_parts.dart';
import 'invoice_month_state.dart';

/// One customer of the month to invoice: ticked or not, what is invoiced, what is missing, and the one step beside it --
/// the Fix, the check again, or a look at the invoice.
class InvoiceMonthLine extends ConsumerWidget {
  const InvoiceMonthLine({
    super.key,
    required this.entry,
    required this.title,
    required this.amount,
    required this.state,
    required this.workspaceId,
    required this.onFix,
    required this.onCheckAgain,
    required this.onProforma,
  });

  final ToInvoiceEntry entry;

  /// The customer, told apart from others of the same name.
  final String title;
  final String amount;

  /// The month under way; whoever shows this row hears it.
  final MonthFlowState state;
  final String workspaceId;
  final VoidCallback onFix;
  final VoidCallback onCheckAgain;
  final VoidCallback onProforma;

  /// #4105 -- what this customer's e-invoice will still need; a warning.
  Widget _gapsCaption(AppLocalizations l10n, String memberId) {
    final gaps = state.readiness.customerGaps(memberId);
    if (gaps.isEmpty) return const SizedBox.shrink();
    return Text(
      l10n.invoiceMonthEInvoiceGapsLine([for (final g in gaps) channelGapText(l10n, g)].join(', ')),
      key: ValueKey('invoice-month-gaps-$memberId'),
    );
  }

  /// #4948 -- a check still running or failed says so: that customer is not in the run.
  Widget _checkCaption(AppLocalizations l10n, String memberId) => state.isChecking(memberId)
      ? Text(l10n.invoiceMonthChecking, key: ValueKey('invoice-month-checking-$memberId'))
      : state.isUnchecked(memberId)
      ? Text(l10n.invoiceMonthNotChecked, key: ValueKey('invoice-month-unchecked-$memberId'))
      : _gapsCaption(l10n, memberId);

  /// The step beside the row. A detail nobody here can enter has none: what is missing is said in the row.
  Widget _step(BuildContext context, WidgetRef ref, {required bool fix}) {
    final l10n = context.l10n;
    final id = entry.memberId;
    if (fix) {
      final way = customerDetailsWay(ref.watch, workspaceId, id);
      if (way == CustomerDetailsWay.none) return const SizedBox.shrink();
      return TextButton(
        key: ValueKey('invoice-month-fix-$id'),
        style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
        onPressed: state.busy ? null : onFix,
        child: Text(l10n.invoiceMonthFix),
      );
    }
    if (state.isUnchecked(id)) {
      return TextButton(
        key: ValueKey('invoice-month-check-again-$id'),
        style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
        onPressed: state.busy ? null : onCheckAgain,
        child: Text(l10n.invoiceMonthCheckAgain),
      );
    }
    return IconButton(
      key: ValueKey('invoice-month-proforma-$id'),
      tooltip: l10n.invoiceMonthProforma,
      constraints: const BoxConstraints.tightFor(width: 48, height: 48),
      icon: const Icon(Icons.visibility_outlined),
      onPressed: state.busy ? null : onProforma,
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final id = entry.memberId;
    final fix = state.needsFix(id);
    final issuing = state.progressOf(id) == MonthLineProgress.issuing;
    return Row(
      key: ValueKey('invoice-month-line-$id'),
      children: [
        Expanded(
          child: SelectRow(
            key: ValueKey('invoice-month-select-$id'),
            selected: state.isSelected(id),
            enabled: state.isEligible(id), // #4948 only a verified customer can be ticked
            onChanged: state.busy || !state.isEligible(id) ? (_) {} : (on) => state.toggle(id, on: on),
            title: title,
            caption: fix
                ? Text(
                    l10n.invoiceMonthNeedsFixLine(monthMissingWords(l10n, state.customerMissing(id))),
                    key: ValueKey('invoice-month-status-$id'),
                    style: TextStyle(color: Theme.of(context).colorScheme.error),
                  )
                : issuing
                ? Text(l10n.invoiceMonthIssuing)
                : _checkCaption(l10n, id),
            amount: amount,
          ),
        ),
        _step(context, ref, fix: fix),
      ],
    );
  }
}
