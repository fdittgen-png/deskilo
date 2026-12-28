// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The invoices for goods without VAT that lack transport papers, the earliest day first: what the line of What needs you counts.
// Each opens its invoice, where the papers are recorded.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/help/help_anchors.dart';
import '../../../../core/help/help_dot.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/navigation/list_detail_route.dart' show openRecordOver;
import '../../../../core/navigation/routes.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/ui/async_read_body.dart';
import '../../../../core/ui/empty_state.dart';
import '../../../../core/ui/kit/page_bar.dart';
import '../../../../core/ui/loading_view.dart';
import '../../domain/goods_proof.dart';
import '../../providers/credit_providers.dart' show invoicingBusinessProvider;
import '../../providers/goods_proof_providers.dart';
import '../widgets/goods_proof_words.dart';

/// The page behind the count of What needs you.
class GoodsProofsWaitingScreen extends ConsumerWidget {
  const GoodsProofsWaitingScreen({super.key});

  /// One invoice with its customer and the day shown for it.
  Widget _row(BuildContext context, InvoiceProofsWaiting waiting) => ListTile(
    key: ValueKey('goods-proofs-waiting-${waiting.invoiceId}'),
    title: Text(waiting.number),
    subtitle: Text([waiting.customer, ?goodsProofDayText(context, waiting.day, due: waiting.due)].join('\n')),
    trailing: const Icon(Icons.chevron_right),
    onTap: () => openRecordOver(context, Routes.invoice(waiting.invoiceId)),
  );

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final workspaceId = ref.watch(invoicingBusinessProvider).id;
    return Scaffold(
      key: const ValueKey('goods-proofs-waiting'),
      appBar: pageBar(
        context,
        title: l10n.goodsProofsWaitingTitle,
        actions: [HelpDot(l10n.goodsProofsWaitingTitle, anchor: MoneyHelpAnchor.moneyGoodsProofs)],
      ),
      // a reload of the address is here before the business is read
      body: workspaceId.isEmpty
          ? const LoadingView()
          : AsyncReadBody<List<InvoiceProofsWaiting>>(
              value: ref.watch(goodsProofsMissingProvider(workspaceId)),
              retryKey: const ValueKey('goods-proofs-waiting-retry'),
              onRetry: () => ref.invalidate(goodsProofsMissingProvider(workspaceId)),
              data: (waiting) => waiting.isEmpty
                  ? EmptyState(icon: Icons.fact_check_outlined, title: l10n.goodsProofsWaitingNone)
                  : ListView(
                      padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
                      children: [for (final w in waiting) _row(context, w)],
                    ),
            ),
    );
  }
}
