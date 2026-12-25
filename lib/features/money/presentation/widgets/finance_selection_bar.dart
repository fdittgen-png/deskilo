// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3556 (1b) — what is selected on My finances: how many invoices, what they still owe in the business's one currency
// (named), then "Pay" and "I have paid". It stands in the panel beside the list, and at the end of a phone's page over the
// list. One line says why an invoice of another business or currency cannot join.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/help/help_anchors.dart';
import '../../../../core/help/help_dot.dart';
import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/ui/kit/bottom_action_bar.dart';
import '../../../../core/ui/kit/row_menu.dart';
import '../../../../core/ui/me_kit/me_tokens.dart';
import '../../../../core/ui/private_value.dart';
import '../../domain/finance_selection.dart';
import '../../providers/finance_selection_provider.dart';
import '../../providers/invoice_group_providers.dart';
import 'invoice_group_sheet.dart';

class FinanceSelectionBar extends ConsumerWidget {
  const FinanceSelectionBar({
    super.key,
    required this.busy,
    required this.onPay,
    required this.onDeclare,
    this.floats = false,
  });

  /// Whether a payment is on its way.
  final bool busy;
  final ValueChanged<FinanceSelection> onPay;
  final ValueChanged<FinanceSelection> onDeclare;

  /// Whether it stands over a list on a ground of its own.
  final bool floats;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final selection = ref.watch(financeSelectionProvider);
    if (selection.isEmpty) return const SizedBox.shrink();
    final l10n = context.l10n, t = MeTokens.of(context), text = Theme.of(context).textTheme;
    final quiet = text.bodySmall?.copyWith(color: t.secondaryText);
    final currency = selection.currency!, total = personalFormatOf(context).moneyNamed(currency).formatMinor(selection.cents);
    final summary = Text(
      l10n.financesSelectionSummary(selection.count, total),
      key: const ValueKey('finances-selection-summary'),
      style: text.titleMedium?.copyWith(color: t.text).meSelected,
    );
    final part = Padding(
      key: const ValueKey('finances-selection-bar'),
      padding: const EdgeInsetsDirectional.fromSTEB(MeSpace.s4, MeSpace.s2, MeSpace.s2, MeSpace.s3),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                // a phone is read where others can see it: there the amount waits until it is asked for, as in the list
                child: floats
                    ? PrivateValue(
                        revealKey: const ValueKey('finances-selection-reveal'),
                        maskedText: l10n.financesSelectionSummary(selection.count, l10n.financesAmountMasked(currency)),
                        hiddenLabel: l10n.financesSelectionSummary(selection.count, l10n.financesAmountHidden),
                        showLabel: l10n.financesShowAmount,
                        hideLabel: l10n.financesHideAmount,
                        inLine: true,
                        child: summary,
                      )
                    : summary,
              ),
              _More(selection: selection),
              IconButton(
                key: const ValueKey('finances-selection-clear'),
                tooltip: l10n.financesSelectionClear,
                icon: const Icon(Icons.close_rounded),
                onPressed: () => ref.read(financeSelectionControllerProvider.notifier).clear(),
              ),
            ],
          ),
          Text(l10n.financesSelectionOneBusiness(selection.workspaceName ?? ''), style: quiet),
          // #4165 — a selection is of one kind: said once, so a box that will not tick has its reason in view
          Row(
            children: [
              Expanded(
                child: Text(
                  selection.isStandalone ? l10n.financesSelectionOnlyStandalone : l10n.financesSelectionOnlyMonthly,
                  key: const ValueKey('finances-selection-kind'),
                  style: quiet,
                ),
              ),
              if (selection.isStandalone)
                HelpDot(l10n.standaloneInvoiceMore, anchor: MoneyHelpAnchor.moneyStandalonePayment),
            ],
          ),
          const SizedBox(height: MeSpace.s3),
          Wrap(
            spacing: MeSpace.s2,
            runSpacing: MeSpace.s2,
            children: [
              FilledButton(
                key: const ValueKey('finances-selection-pay'),
                onPressed: busy ? null : () => onPay(selection),
                child: Text(floats ? l10n.meNeedsVerbPay : l10n.financesPayAmount(total)),
              ),
              OutlinedButton(
                key: const ValueKey('finances-selection-declare'),
                onPressed: busy ? null : () => onDeclare(selection),
                child: Text(l10n.financesIHavePaid),
              ),
            ],
          ),
        ],
      ),
    );
    return floats ? _Floating(child: part) : part;
  }
}

/// The white ground of what stands over the end of a phone's list.
class _Floating extends StatelessWidget {
  const _Floating({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final t = MeTokens.of(context);
    return SafeArea(
      top: false,
      child: NoticesRiseAbove(
        child: Container(
          margin: const EdgeInsets.fromLTRB(MeSpace.s2, MeSpace.s1, MeSpace.s2, MeSpace.s2),
          decoration: BoxDecoration(
            color: t.surface,
            borderRadius: MeRadius.cardAll,
            boxShadow: MeElevation.e2(t),
            border: t.isDark ? Border.all(color: t.decorativeBorder) : null,
          ),
          child: Material(type: MaterialType.transparency, child: child),
        ),
      ),
    );
  }
}

/// What else can be done with a selection: it is filed in one of my groups (#3556 part 2), each invoice by the installation
/// that holds it; one whose installation cannot be told is left out.
class _More extends ConsumerWidget {
  const _More({required this.selection});

  final FinanceSelection selection;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final refOf = ref.watch(invoiceRefResolverProvider);
    final items = [
      for (final invoice in selection.invoices)
        if (refOf(invoice) case final r?) (invoice, r),
    ];
    // #4795 -- the selection's other actions are the kit's RowMenu: its ⋯, a right click and a long press open it
    return RowMenu(
      keyPrefix: 'finances-selection',
      buttonKey: const ValueKey('finances-selection-more'),
      expand: false,
      fullTarget: true,
      actions: [
        RowAction(
          id: 'group',
          label: context.l10n.financesGroupAdd,
          // an invoice whose installation cannot be told cannot be filed: said, never hidden
          disabledReason: items.isEmpty ? context.l10n.financesGroupUnreadable(selection.invoices.length) : null,
          // recorder-key-exempt: the RowMenu keys this entry <keyPrefix>-<id>
          onSelected: () => showInvoiceGroupSheetFor(context, items),
        ),
      ],
      child: const SizedBox.shrink(),
    );
  }
}
