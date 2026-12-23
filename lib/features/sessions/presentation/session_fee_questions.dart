// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The questions a fee statement asks before something is owed: confirming it, which invoice is for it, and whether an invoice
// of another amount is accepted.
import 'package:flutter/material.dart';

import '../../../core/i18n/format_controller.dart';
import '../../../core/l10n/context_l10n.dart';
import '../../../core/ui/form_kit.dart';
import '../../../core/ui/open_modal.dart';
import '../../money/domain/purchase.dart' show PurchaseSummary;
import '../domain/session_fee_statements.dart';

/// What a person answers before a statement is confirmed.
enum FeeConfirmAnswer {
  confirm,

  /// Link one of the supplier's bills first.
  linkFirst,
}

/// Says what confirming [statement] does and asks for it: whether a bill is made ([makesBill]), what stays open, and that
/// [unlinked] bills of the supplier belong to no statement (null when they could not be read). Null when left.
Future<FeeConfirmAnswer?> showFeeConfirmQuestion(
  BuildContext context, {
  required SessionFeeStatement statement,
  required bool makesBill,
  required int? unlinked,
}) => showAppDialog<FeeConfirmAnswer>(
  context: context,
  builder: (context) {
    final l10n = context.l10n;
    final format = appFormatOf(context);
    final total = format.money(
      statement.totalMinor,
      currency: statement.currency,
    );
    final linked = statement.document;
    // an invoice already linked is the bill, so another one cannot be owed beside it
    final warns = linked == null && statement.totalMinor > 0;
    return AlertDialog(
      key: const ValueKey('fee-confirm-question'),
      title: Text(l10n.sessionFeeConfirmTitle),
      scrollable: true,
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            linked != null
                ? l10n.sessionFeeConfirmLinked(
                    format.money(linked.grossMinor, currency: linked.currency),
                  )
                : statement.totalMinor == 0
                ? l10n.sessionFeeConfirmNothing
                : makesBill
                ? l10n.sessionFeeConfirmMakesBill(total)
                : l10n.sessionFeeConfirmAwaits(total),
            key: const ValueKey('fee-confirm-owed'),
          ),
          if (statement.toSettle.isNotEmpty) ...[
            const FormGap.small(),
            Text(
              l10n.sessionFeeConfirmOpen(statement.toSettle.length),
              key: const ValueKey('fee-confirm-open'),
            ),
          ],
          if (warns && unlinked != 0) ...[
            const FormGap.small(),
            Text(
              unlinked == null
                  ? l10n.sessionFeeUnlinkedUnread
                  : l10n.sessionFeeUnlinked(unlinked),
              key: const ValueKey('fee-confirm-unlinked'),
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          ],
          const FormGap.small(),
          Text(l10n.sessionFeeConfirmFinal),
        ],
      ),
      actions: [
        TextButton(
          key: const ValueKey('fee-confirm-cancel'),
          onPressed: () => Navigator.of(context).pop(),
          child: Text(MaterialLocalizations.of(context).cancelButtonLabel),
        ),
        if (warns && (unlinked ?? 0) > 0)
          TextButton(
            key: const ValueKey('fee-confirm-link'),
            onPressed: () =>
                Navigator.of(context).pop(FeeConfirmAnswer.linkFirst),
            child: Text(l10n.sessionFeeLink),
          ),
        FilledButton(
          key: const ValueKey('fee-confirm-yes'),
          onPressed: () => Navigator.of(context).pop(FeeConfirmAnswer.confirm),
          child: Text(l10n.sessionFeeConfirm),
        ),
      ],
    );
  },
);

/// Asks which of [bills] is the supplier's invoice for the statement, and answers its id; null when none was chosen.
Future<String?> showFeeInvoiceChoice(
  BuildContext context,
  List<PurchaseSummary> bills,
) => showAppDialog<String>(
  context: context,
  builder: (context) {
    final l10n = context.l10n;
    final format = appFormatOf(context);
    return AlertDialog(
      key: const ValueKey('fee-invoice-choice'),
      title: Text(l10n.sessionFeeLinkTitle),
      scrollable: true,
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (bills.isEmpty)
            Text(
              l10n.sessionFeeLinkNone,
              key: const ValueKey('fee-invoice-none'),
            ),
          for (final b in bills)
            ListTile(
              key: ValueKey('fee-invoice-${b.id}'),
              contentPadding: EdgeInsets.zero,
              title: Text(
                b.reference.isEmpty ? l10n.sessionFeeBillNoNumber : b.reference,
              ),
              subtitle: Text(
                [
                  if (b.dated case final day?) format.calendarDay(day),
                  format.money(b.grossCents, currency: b.currency),
                ].join(' · '),
              ),
              onTap: () => Navigator.of(context).pop(b.id),
            ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(MaterialLocalizations.of(context).cancelButtonLabel),
        ),
      ],
    );
  },
);

/// Shows that an invoice is not of the amount of its statement, and asks whether exactly that difference is accepted.
Future<bool> showFeeDifferenceQuestion(
  BuildContext context,
  FeeDifference difference,
) async =>
    await showAppDialog<bool>(
      context: context,
      builder: (context) {
        final l10n = context.l10n;
        final format = appFormatOf(context);
        String money(int minor) =>
            format.money(minor, currency: difference.invoice.currency);
        return AlertDialog(
          key: const ValueKey('fee-difference'),
          title: Text(l10n.sessionFeeDifferenceTitle),
          scrollable: true,
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final (id, name, minor) in [
                (
                  'statement',
                  l10n.sessionFeeDifferenceStatement,
                  difference.statementMinor,
                ),
                (
                  'invoice',
                  l10n.sessionFeeDifferenceInvoice,
                  difference.invoice.grossMinor,
                ),
                (
                  'amount',
                  l10n.sessionFeeDifferenceAmount,
                  difference.differenceMinor,
                ),
              ])
                Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  children: [
                    Text(name),
                    Text(money(minor), key: ValueKey('fee-difference-$id')),
                  ],
                ),
              const FormGap.small(),
              Text(l10n.sessionFeeDifferenceHint),
            ],
          ),
          actions: [
            TextButton(
              key: const ValueKey('fee-difference-back'),
              onPressed: () => Navigator.of(context).pop(false),
              child: Text(l10n.sessionFeeDifferenceBack),
            ),
            FilledButton(
              key: const ValueKey('fee-difference-accept'),
              onPressed: () => Navigator.of(context).pop(true),
              child: Text(
                l10n.sessionFeeDifferenceAccept(
                  money(difference.differenceMinor),
                ),
              ),
            ),
          ],
        );
      },
    ) ??
    false;
