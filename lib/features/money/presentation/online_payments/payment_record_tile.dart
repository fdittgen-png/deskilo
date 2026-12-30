// SPDX-License-Identifier: AGPL-3.0-or-later
//
// One refund, dispute or fee on the page of its payment, with what was said about it.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/i18n/app_format.dart';
import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/navigation/routes.dart';
import '../../../../core/state/settled_value.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../l10n/app_localizations.dart';
import '../../domain/payment_adjustment.dart';
import '../../domain/reported_payment.dart';
import '../../providers/money_workspace_seam.dart';
import 'payment_record_words.dart';
import 'say_what_it_was_sheet.dart';

/// The record with the provider's day, its amount and where it stands. Whoever sees the finances also reads what was
/// said, the earlier answers folded, and can say it; the customer reads the record alone.
class PaymentRecordTile extends ConsumerWidget {
  const PaymentRecordTile({super.key, required this.workspaceId, required this.payment, required this.record});

  final String workspaceId;
  final ReportedPayment payment;
  final PaymentAdjustment record;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final format = ref.watch(appFormatProvider);
    final names = ref.watch(memberNamesProvider).settled ?? const <String, String>{}; // empty-ok: a name not read is left out
    final last = record.answers.firstOrNull;
    final earlier = record.answers.skip(1).toList();
    final day = record.day == null ? l10n.payRecordReportedOn(format.date(record.reportedAt)) : format.date(record.day!);
    return Card(
      key: ValueKey('pay-record-${record.id}'),
      child: Padding(
        padding: AppSpacing.mdAll,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('${recordKindWord(l10n, record.kind)} · ${recordAmountWord(l10n, format, record)}', style: Theme.of(context).textTheme.titleMedium),
            Text('$day · ${recordStateWord(l10n, record)}'),
            if (payment.finances) ...[
              if (last != null) _AnswerText(answer: last, currency: payment.currency, names: names, format: format),
              if (record.waits) Text(l10n.payRecordWaits, key: ValueKey('pay-record-waits-${record.id}')),
              if (last?.owes == OwesAgain.yes && !record.waits) _OwesAgain(payment: payment, record: record),
              if (record.waits || last != null)
                TextButton(
                  key: ValueKey('pay-record-say-${record.id}'),
                  onPressed: () => showSayWhatItWas(context, workspaceId: workspaceId, payment: payment, record: record),
                  child: Text(record.waits ? l10n.payRecordSay : l10n.payRecordChange),
                ),
              if (earlier.isNotEmpty)
                ExpansionTile(
                  key: ValueKey('pay-record-earlier-${record.id}'),
                  tilePadding: EdgeInsets.zero,
                  expandedCrossAxisAlignment: CrossAxisAlignment.start,
                  title: Text(l10n.payRecordEarlier(earlier.length)),
                  children: [for (final a in earlier) _AnswerText(answer: a, currency: payment.currency, names: names, format: format)],
                ),
            ],
          ],
        ),
      ),
    );
  }
}

/// One answer: what it was, whether the customer owes it again, who said it and when.
class _AnswerText extends StatelessWidget {
  const _AnswerText({required this.answer, required this.currency, required this.names, required this.format});

  final AdjustmentAnswer answer;
  final String currency;
  final Map<String, String> names;
  final AppFormat format;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Padding(
      padding: const EdgeInsets.only(top: AppSpacing.sm),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(answerWord(l10n, format, answer, currency)),
          if (owesWord(l10n, answer.owes) case final owes?) Text(owes),
          Text(
            [
              ?names[answer.saidByMemberId],
              format.date(answer.saidAt),
              if (answer.beforeTurn) l10n.payRecordBeforeChange,
            ].join(' · '),
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ],
      ),
    );
  }
}

/// The customer owes the money again: the amount and the words to put on a new invoice, and the way to it for whoever
/// may write one. Nothing is booked here.
class _OwesAgain extends ConsumerWidget {
  const _OwesAgain({required this.payment, required this.record});

  final ReportedPayment payment;
  final PaymentAdjustment record;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final format = ref.watch(appFormatProvider);
    return Padding(
      padding: const EdgeInsets.only(top: AppSpacing.sm),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(l10n.payRecordInvoiceHint(recordAmountWord(l10n, format, record)), key: ValueKey('pay-record-owes-${record.id}')),
          SelectableText(_line(l10n, format), key: ValueKey('pay-record-line-${record.id}')),
          if (ref.watch(myPermissionsProvider).contains(WorkspacePermission.issueInvoices))
            FilledButton(
              key: ValueKey('pay-record-invoice-${record.id}'),
              onPressed: () => context.push(Routes.invoicingStandaloneNewFor(payment.memberId)),
              child: Text(l10n.payRecordInvoice),
            ),
        ],
      ),
    );
  }

  /// The line that names the payment and the day.
  String _line(AppLocalizations l10n, AppFormat format) =>
      l10n.payRecordInvoiceLine(payment.reference, format.date(payment.createdAt), format.date(record.day ?? record.reportedAt));
}
