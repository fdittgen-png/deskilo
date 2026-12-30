// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The refunds, disputes and fees nobody has explained yet, on the payments screen.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/navigation/routes.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../domain/payment_adjustment.dart';
import '../../domain/reported_payment.dart';
import 'payment_record_words.dart';
import 'say_what_it_was_sheet.dart';

/// Each record of [payments] that waits, once, with the way to say what it was, and the entry to every payment with a
/// record. It scrolls in itself and takes at most half of the page, so the list under it stays in reach.
class WaitingRecords extends ConsumerWidget {
  const WaitingRecords({super.key, required this.workspaceId, required this.payments});

  final String workspaceId;
  final List<ReportedPayment> payments;

  /// Opens the form; after "owes it again" the page of the payment shows the way to a new invoice.
  Future<void> _say(BuildContext context, ReportedPayment payment, PaymentAdjustment record) async {
    final said = await showSayWhatItWas(context, workspaceId: workspaceId, payment: payment, record: record);
    if (said?.owes == OwesAgain.yes && context.mounted) await context.push<void>(Routes.moneyOnlinePayment(payment.id));
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final format = ref.watch(appFormatProvider);
    final waiting = [for (final p in payments) for (final r in p.waiting) (p, r)];
    return ConstrainedBox(
      constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height / 2),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(AppSpacing.md, AppSpacing.md, AppSpacing.md, 0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (waiting.isNotEmpty)
              Card(
                key: const ValueKey('payment-reversals'),
                margin: EdgeInsets.zero,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    ListTile(title: Text(l10n.payRecordCardTitle), subtitle: Text(l10n.payRecordCardHint)),
                    for (final (payment, record) in waiting) ...[
                      ListTile(
                        key: ValueKey('waiting-record-${record.id}'),
                        title: Text('${recordKindWord(l10n, record.kind)} · ${recordAmountWord(l10n, format, record)}'),
                        subtitle: Text(
                          [payment.reference, format.date(record.day ?? record.reportedAt), recordStateWord(l10n, record)].join(' · '),
                        ),
                        onTap: () => context.push(Routes.moneyOnlinePayment(payment.id)),
                      ),
                      Align(
                        alignment: AlignmentDirectional.centerEnd,
                        child: TextButton(
                          key: ValueKey('waiting-record-say-${record.id}'),
                          onPressed: () => _say(context, payment, record),
                          child: Text(l10n.payRecordSay),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: TextButton(
                key: const ValueKey('reported-payments-all'),
                onPressed: () => context.push(Routes.moneyOnlinePayments),
                child: Text(l10n.payRecordAll),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
