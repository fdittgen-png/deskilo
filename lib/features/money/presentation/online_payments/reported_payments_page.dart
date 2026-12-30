// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Every online payment of the business its provider reported something about afterwards.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/help/help_anchors.dart';
import '../../../../core/help/help_dot.dart';
import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/navigation/routes.dart';
import '../../../../core/state/settled_value.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/ui/async_read_body.dart';
import '../../../../core/ui/kit/page_bar.dart';
import '../../domain/reported_payment.dart';
import '../../providers/money_workspace_seam.dart';
import '../../providers/payment_reversals_provider.dart';
import 'payment_record_words.dart';

/// The list, the newest report first; each row opens the page of its payment.
class ReportedPaymentsPage extends ConsumerWidget {
  const ReportedPaymentsPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final workspace = ref.watch(currentWorkspaceProvider).settled;
    if (workspace == null) return Scaffold(appBar: pageBar(context, title: l10n.payRecordListTitle));
    final provider = paymentReportsProvider(workspace.id);
    return Scaffold(
      appBar: pageBar(
        context,
        title: l10n.payRecordListTitle,
        actions: [HelpDot(l10n.helpTopicReportedPayments, anchor: MoneyHelpAnchor.moneyPaymentsReported)],
      ),
      body: AsyncReadBody<List<ReportedPayment>>(
        value: ref.watch(provider),
        onRetry: () => ref.invalidate(provider),
        data: (payments) => ListView(
          padding: AppSpacing.mdAll,
          children: [
            if (payments.isEmpty) Text(l10n.payRecordListEmpty, key: const ValueKey('pay-record-list-empty')),
            for (final p in payments) _PaymentRow(payment: p),
          ],
        ),
      ),
    );
  }
}

/// One payment: its amount and payer, what is gone of it, and how many of its records still wait.
class _PaymentRow extends ConsumerWidget {
  const _PaymentRow({required this.payment});

  final ReportedPayment payment;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final format = ref.watch(appFormatProvider);
    final name = ref.watch(memberNamesProvider).settled?[payment.memberId];
    final waiting = payment.waiting.length;
    return ListTile(
      key: ValueKey('reported-payment-${payment.id}'),
      contentPadding: EdgeInsets.zero,
      title: Text([payment.reference, format.money(payment.paidCents, currency: payment.currency), ?name].join(' · ')),
      subtitle: Text(
        [...remainderLines(l10n, format, payment), if (waiting > 0) l10n.payRecordWaitCount(waiting)].join('\n'),
      ),
      onTap: () => context.push(Routes.moneyOnlinePayment(payment.id)),
    );
  }
}
