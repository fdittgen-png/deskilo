// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The money that left the drawers for a bill and is not recorded as its payment
// yet: one press records it, another says that it is a payment somebody
// recorded by hand, and where neither can be done the reason stands there.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/help/help_anchors.dart';
import '../../../../core/help/help_dot.dart';
import '../../../../core/i18n/app_format.dart';
import '../../../../core/i18n/format_controller.dart';
import '../../../../core/ids/request_id.dart' show SameIntent;
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/navigation/list_detail_route.dart' show openRecordFrom;
import '../../../../core/navigation/routes.dart';
import '../../../../core/realtime/saved_to.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/trace/trace_logger.dart';
import '../../../../core/ui/app_snack.dart';
import '../../../../core/ui/async_read_body.dart';
import '../../../../core/ui/form_kit.dart';
import '../../../../core/ui/kit/page_bar.dart';
import '../../../../core/ui/loading_view.dart';
import '../../domain/till_bill.dart';
import '../../providers/till_bills_providers.dart';
import '../../providers/till_drawer_providers.dart' show tillBillsOfferedProvider;
import 'drawer_text.dart' show tillBillProblemText;
import 'till_bill_words.dart';

/// The bills paid from the drawers of [workspaceId] that wait for their payment.
class TillBillsScreen extends ConsumerWidget {
  const TillBillsScreen({super.key, required this.workspaceId});

  final String? workspaceId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final id = workspaceId;
    return Scaffold(
      appBar: pageBar(
        context,
        title: l10n.tillBillsTitle,
        actions: [HelpDot(l10n.tillBillsTitle, anchor: MoneyHelpAnchor.moneyTillDrawer)],
      ),
      body: id == null
          ? const LoadingView()
          : AsyncReadBody<List<TillBillWaiting>>(
              value: ref.watch(tillBillsWaitingProvider(id)),
              retryKey: const ValueKey('till-bills-retry'),
              onRetry: () => ref.invalidate(tillBillsWaitingProvider(id)),
              data: (bills) => ListView(
                key: const ValueKey('till-bills'),
                padding: AppSpacing.mdAll,
                children: [
                  Text(bills.isEmpty ? l10n.tillBillsNone : l10n.tillBillsIntro),
                  const FormGap(),
                  for (final b in bills) TillBillCard(key: ValueKey('till-bill-${b.entryId}'), bill: b),
                ],
              ),
            ),
    );
  }
}

/// One bill that waits, with what can be done about it.
class TillBillCard extends ConsumerStatefulWidget {
  const TillBillCard({required this.bill, super.key});

  final TillBillWaiting bill;

  @override
  ConsumerState<TillBillCard> createState() => _TillBillCardState();
}

class _TillBillCardState extends ConsumerState<TillBillCard> {
  /// The same press sent again is recorded once.
  final _intent = SameIntent();
  bool _sending = false;

  /// What the server said against the last press.
  String? _problem;

  TillBillWaiting get _bill => widget.bill;

  /// Records the money as a new payment of the bill, or as [payment], recorded by hand before.
  Future<void> _record({TillBillPayment? payment}) async {
    final (l10n, format, bill) = (context.l10n, appFormatOf(context), _bill);
    final commands = ref.read(tillBillCommandsProvider);
    final saves = SavedTables(ref, const ['till_bill_payments']);
    final requestId = _intent.idFor('${bill.entryId}|${bill.leftCents}|${payment?.paymentId}');
    setState(() {
      _sending = true;
      _problem = null;
    });
    String? problem;
    try {
      final answer = await commands.record(bill, requestId: requestId, payment: payment);
      // said before the list is read again, which takes this card away
      if (mounted) AppSnack.success(context, tillBillSettledText(l10n, format, answer, bill.currency));
    } on Object catch (e, st) {
      TraceLogger.instance.warn('money', 'the payment of a bill from the drawer was not recorded', error: e, stackTrace: st);
      problem = tillBillProblemText(l10n, e);
    }
    // Recorded or not, the list is read again: a lost answer may have landed, and a refusal may have changed the bill.
    await saves.readAgain();
    if (!mounted) return;
    setState(() {
      _sending = false;
      _problem = problem;
    });
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final format = appFormatOf(context);
    final amount = format.moneyIn(_bill.currency).formatMinor;
    final day = format.dates(DateShape.date).format;
    final name = [_bill.supplier, _bill.reference].where((s) => s.isNotEmpty).join(' · ');
    return Card(
      child: Padding(
        padding: AppSpacing.mdAll,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(name, style: Theme.of(context).textTheme.titleMedium),
            Text(l10n.tillBillLine(day(_bill.day), amount(_bill.leftCents))),
            if (_bill.block case final block?)
              Padding(
                padding: const EdgeInsets.only(top: AppSpacing.sm),
                child: Text(tillBillBlockText(l10n, block), key: ValueKey('till-bill-block-${_bill.entryId}')),
              ),
            if (_problem case final problem?)
              Semantics(
                liveRegion: true,
                child: Text(
                  problem,
                  key: ValueKey('till-bill-problem-${_bill.entryId}'),
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              ),
            const FormGap.small(),
            Wrap(
              spacing: AppSpacing.sm,
              runSpacing: AppSpacing.sm,
              children: [
                if (_bill.block == null)
                  FilledButton(
                    key: ValueKey('till-bill-record-${_bill.entryId}'),
                    onPressed: _sending ? null : _record,
                    child: Text(l10n.tillBillRecord),
                  ),
                // A bill that is paid already may be so by this very money: that choice stands beside the reason.
                for (final p in _bill.payments)
                  OutlinedButton(
                    key: ValueKey('till-bill-link-${p.paymentId}'),
                    // the day and the amount take two lines on a phone
                    style: OutlinedButton.styleFrom(padding: AppSpacing.mdAll),
                    onPressed: _sending ? null : () => _record(payment: p),
                    child: Text(l10n.tillBillLink(day(p.paidOn), amount(p.amountCents))),
                  ),
                TextButton(
                  key: ValueKey('till-bill-open-${_bill.entryId}'),
                  onPressed: () => openRecordFrom(context, Routes.purchase(_bill.purchaseId)),
                  child: Text(l10n.bankOutOpenBill),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// The way to [TillBillsScreen] where bills and their payments are listed; nothing while no bill waits.
class TillBillsNotice extends ConsumerWidget {
  const TillBillsNotice({required this.workspaceId, super.key});

  final String workspaceId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (!ref.watch(tillBillsOfferedProvider)) return const SizedBox.shrink();
    final waiting = ref.watch(tillBillsWaitingProvider(workspaceId));
    // The lists around it say their own failures; the page behind this line says the one of its read.
    if (waiting.hasError && !waiting.hasValue) {
      return ReadFailureBanner(
        key: const ValueKey('till-bills-notice-failed'),
        error: waiting.error!,
        onRetry: () => ref.invalidate(tillBillsWaitingProvider(workspaceId)),
      );
    }
    final count = waiting.value?.length ?? 0;
    if (count == 0) return const SizedBox.shrink();
    return ListTile(
      key: const ValueKey('till-bills-notice'),
      leading: const Icon(Icons.point_of_sale_outlined),
      title: Text(context.l10n.tillBillsWait(count)),
      trailing: const Icon(Icons.chevron_right),
      onTap: () => context.push(Routes.tillBills),
    );
  }
}
