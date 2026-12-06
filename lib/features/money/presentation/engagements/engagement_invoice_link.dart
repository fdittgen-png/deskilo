// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4636 -- a direct engagement is billed by a line of an invoice issued to its customer. The person picks that line from
// the invoices already read; the server records the link or refuses it (another engagement holds the line, the invoice is
// another customer's), and the engagement page words the answer.
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/ui/async_read_body.dart' show ReadFailureBanner;
import '../../domain/service_fulfilment.dart';
import '../../providers/money_providers.dart' show invoicesProvider;

/// A line an engagement may be linked to.
typedef LinkableLine = ({String invoiceId, String number, String lineId, String label});

/// The lines of [invoices] that may bill [engagement]: of an invoice issued to its customer for a positive total, neither
/// voided nor a credit note nor one it is already billed on; a commercial line that credits no other.
List<LinkableLine> linkableLines(List<Invoice> invoices, ServiceFulfilment engagement) {
  final billed = {for (final i in engagement.invoices) i.invoiceId};
  return [
    for (final i in invoices)
      if (i.memberId == engagement.subjectId &&
          i.totalCents > 0 &&
          i.voidedAt == null &&
          i.creditOfInvoiceId == null &&
          !billed.contains(i.id))
        for (final l in i.lines)
          if (l.commercial case final CommercialLineV1 c when c.creditsLineId.isEmpty)
            (invoiceId: i.id, number: i.number, lineId: c.lineId, label: l.label),
  ];
}

/// Asks which invoice line billed [engagement]; null when the question is left.
class EngagementLinkDialog extends ConsumerWidget {
  const EngagementLinkDialog({super.key, required this.engagement});

  final ServiceFulfilment engagement;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final read = ref.watch(invoicesProvider);
    return AlertDialog(
      title: Text(l10n.engagementLinkInvoice),
      content: SizedBox(
        width: 400,
        child: switch (read) {
          AsyncData(:final value) => switch (linkableLines(value, engagement)) {
            final lines when lines.isEmpty => Text(l10n.engagementLinkNone, key: const ValueKey('engagement-link-none')),
            final lines => ListView(
              shrinkWrap: true,
              children: [
                Text(l10n.engagementLinkChoose),
                for (final line in lines)
                  ListTile(
                    key: ValueKey('engagement-link-${line.invoiceId}-${line.lineId}'),
                    contentPadding: EdgeInsets.zero,
                    title: Text(line.number),
                    subtitle: Text(line.label),
                    onTap: () => Navigator.of(context).pop(line),
                  ),
              ],
            ),
          },
          AsyncError(:final error) => ReadFailureBanner(
            error: error,
            retryKey: const ValueKey('engagement-link-retry'),
            onRetry: () => ref.invalidate(invoicesProvider),
          ),
          _ => const Center(heightFactor: 2, child: CircularProgressIndicator()),
        },
      ),
      actions: [
        TextButton(
          key: const ValueKey('engagement-link-dismiss'),
          onPressed: () => Navigator.of(context).pop(),
          child: Text(l10n.commonCancel),
        ),
      ],
    );
  }
}
