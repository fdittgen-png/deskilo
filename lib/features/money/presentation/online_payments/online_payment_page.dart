// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The page of one online payment: what was paid, everything its provider reported afterwards, and what is left of it.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/help/help_anchors.dart';
import '../../../../core/help/help_dot.dart';
import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/state/settled_value.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/ui/async_read_body.dart';
import '../../../../core/ui/kit/page_bar.dart';
import '../../../workspace/presentation/widgets/real_moment_line.dart';
import '../../domain/reported_payment.dart';
import '../../providers/money_workspace_seam.dart';
import '../../providers/payment_reversals_provider.dart';
import 'payment_record_tile.dart';
import 'payment_record_words.dart';

/// The payment [intentId] of the business that is open. The server decides who reads it: whoever sees the finances, and
/// the customer who paid.
class OnlinePaymentPage extends ConsumerWidget {
  const OnlinePaymentPage({super.key, required this.intentId});

  /// The payment the address [uri] ends with.
  OnlinePaymentPage.at(Uri uri, {super.key}) : intentId = uri.pathSegments.last;

  final String intentId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final workspace = ref.watch(currentWorkspaceProvider).settled;
    if (workspace == null) return Scaffold(appBar: pageBar(context, title: l10n.payRecordPageTitle));
    final provider = paymentReportProvider((workspaceId: workspace.id, intentId: intentId));
    return Scaffold(
      appBar: pageBar(
        context,
        title: l10n.payRecordPageTitle,
        actions: [HelpDot(l10n.helpTopicReportedPayments, anchor: MoneyHelpAnchor.moneyPaymentsReported)],
      ),
      body: AsyncReadBody<ReportedPayment?>(
        value: ref.watch(provider),
        onRetry: () => ref.invalidate(provider),
        data: (payment) => ListView(
          padding: AppSpacing.mdAll,
          children: payment == null
              ? [Text(l10n.payRecordNotShown, key: const ValueKey('pay-record-not-shown'))]
              : [
                  _Paid(payment: payment),
                  RealMomentLine.onlinePayment(workspaceId: workspace.id, id: payment.id),
                  const SizedBox(height: AppSpacing.md),
                  if (payment.records.isEmpty)
                    Text(l10n.payRecordNothing, key: const ValueKey('pay-record-nothing'))
                  else
                    _Remainder(payment: payment),
                  for (final record in payment.records) ...[
                    const SizedBox(height: AppSpacing.sm),
                    PaymentRecordTile(workspaceId: workspace.id, payment: payment, record: record),
                  ],
                ],
        ),
      ),
    );
  }
}

/// What was paid, when, by whom and with what.
class _Paid extends ConsumerWidget {
  const _Paid({required this.payment});

  final ReportedPayment payment;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final format = ref.watch(appFormatProvider);
    final names = ref.watch(memberNamesProvider).settled ?? const <String, String>{}; // empty-ok: a name not read is left out
    // the customer knows who paid
    final name = payment.finances ? names[payment.memberId] : null;
    return Column(
      key: const ValueKey('pay-record-paid'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(format.money(payment.paidCents, currency: payment.currency), style: Theme.of(context).textTheme.headlineSmall),
        Text(
          [
            if (payment.reference.isNotEmpty) payment.reference,
            format.date(payment.createdAt),
            ?name,
            paidWithWord(l10n, payment.provider),
          ].join(' · '),
        ),
      ],
    );
  }
}

/// The lines over all records: what is gone, what is left, and why a sum is missing.
class _Remainder extends ConsumerWidget {
  const _Remainder({required this.payment});

  final ReportedPayment payment;

  @override
  Widget build(BuildContext context, WidgetRef ref) => Column(
    key: const ValueKey('pay-record-left'),
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      for (final line in remainderLines(context.l10n, ref.watch(appFormatProvider), payment))
        Padding(
          padding: const EdgeInsets.only(bottom: AppSpacing.sm),
          child: Text(line, style: Theme.of(context).textTheme.titleSmall),
        ),
    ],
  );
}
