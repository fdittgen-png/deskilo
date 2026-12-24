// SPDX-License-Identifier: AGPL-3.0-or-later
//
// How the pages of a bill and of its credit notes lead to each other.
import 'package:flutter/material.dart';

import '../../../../core/i18n/app_format.dart';
import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../domain/purchase.dart';
import 'purchases_sheet.dart' show showPurchaseDetail;

/// On a credit note the bill it names, on a bill its credit notes with what became of each; nothing on any other document.
class SupplierCreditNoteLinks extends StatelessWidget {
  const SupplierCreditNoteLinks({required this.workspaceId, required this.detail, required this.canDecide, super.key});

  final String workspaceId;
  final PurchaseDetail detail;

  /// Whether the person decides purchases, so that a note not applied yet can be applied from its page.
  final bool canDecide;

  /// Shows the page of the document [id].
  void _open(BuildContext context, String id) => showPurchaseDetail(context, workspaceId, id, canDecide: canDecide);

  /// What became of [note], in words.
  String _state(BuildContext context, BillCreditNote note) => note.applied
      ? context.l10n.supplierCreditNoteStateApplied
      : note.withdrawn
      ? context.l10n.supplierCreditNoteStateWithdrawn
      : context.l10n.supplierCreditNoteStateWaiting;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final format = appFormatOf(context);
    final money = format.moneyIn(detail.summary.currency);
    final days = format.dates(DateShape.date);
    final bill = detail.correctedBill;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (bill != null)
          ListTile(
            key: const ValueKey('credit-note-corrected-bill'),
            contentPadding: EdgeInsets.zero,
            title: Text(l10n.supplierCreditNoteCorrects(bill.reference)),
            subtitle: bill.date == null ? null : Text(days.format(bill.date!)),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => _open(context, bill.id),
          ),
        if (detail.creditNotes.isNotEmpty) ...[
          const SizedBox(height: AppSpacing.sm),
          Text(l10n.supplierCreditNoteListed, style: Theme.of(context).textTheme.titleSmall),
          for (final n in detail.creditNotes)
            ListTile(
              key: ValueKey('bill-credit-note-${n.id}'),
              contentPadding: EdgeInsets.zero,
              title: Text(n.reference),
              subtitle: Text([if (n.date case final day?) days.format(day), money.formatMinor(n.grossCents), _state(context, n)].join(' · ')),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => _open(context, n.id),
            ),
        ],
      ],
    );
  }
}

/// Why the step before this page was refused, in words; nothing without such a step.
class PurchaseNotice extends StatelessWidget {
  const PurchaseNotice(this.text, {super.key});

  final String? text;

  @override
  Widget build(BuildContext context) => switch (text) {
    final said? => Text(
      said,
      key: const ValueKey('purchase-notice'),
      style: TextStyle(color: Theme.of(context).colorScheme.error),
    ),
    null => const SizedBox.shrink(),
  };
}
