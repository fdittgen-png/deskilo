// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The refunds, disputes and fees nobody has explained yet, on the payments screen.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/i18n/app_format.dart';
import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/navigation/routes.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../domain/reported_payment.dart';
import 'payment_record_words.dart';
import 'say_what_it_was_sheet.dart';

/// Each record of [payments] that waits, once, with the way to say what it was, and the entry to every payment with a
/// record. It scrolls in itself and takes at most half of the page, so the list under it stays in reach.
class WaitingRecords extends ConsumerWidget {
  const WaitingRecords({super.key, required this.workspaceId, required this.payments});

  // content-fit: a record and its button need about this much to stand in one line
  static const _besideWidth = 600.0;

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
      child: Padding(
        padding: const EdgeInsets.only(left: AppSpacing.md, top: AppSpacing.md, right: AppSpacing.md),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (waiting.isNotEmpty)
              Flexible(
                child: Card(
                  key: const ValueKey('payment-reversals'),
                  margin: EdgeInsets.zero,
                  clipBehavior: Clip.antiAlias,
                  child: LayoutBuilder(
                    builder: (context, box) => SingleChildScrollView(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          ListTile(title: Text(l10n.payRecordCardTitle), subtitle: Text(l10n.payRecordCardHint)),
                          for (final (payment, record) in waiting) ..._line(context, format, payment, record, wide: box.maxWidth >= _besideWidth),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            // outside of what scrolls, so that the way to all of them is always in sight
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

  /// One waiting [record] with its button: beside it where there is room ([wide]), under it on a phone.
  List<Widget> _line(BuildContext context, AppFormat format, ReportedPayment payment, PaymentAdjustment record, {required bool wide}) {
    final l10n = context.l10n;
    final say = TextButton(
      key: ValueKey('waiting-record-say-${record.id}'),
      onPressed: () => _say(context, payment, record),
      child: Text(l10n.payRecordSay),
    );
    return [
      ListTile(
        key: ValueKey('waiting-record-${record.id}'),
        title: Text('${recordKindWord(l10n, record.kind)} · ${recordAmountWord(l10n, format, record)}'),
        subtitle: Text([payment.reference, format.date(record.day ?? record.reportedAt), recordStateWord(l10n, record)].join(' · ')),
        trailing: wide ? say : null,
        onTap: () => context.push(Routes.moneyOnlinePayment(payment.id)),
      ),
      if (!wide) Align(alignment: AlignmentDirectional.centerEnd, child: say),
    ];
  }
}
