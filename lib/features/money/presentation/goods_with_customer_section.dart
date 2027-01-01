// SPDX-License-Identifier: AGPL-3.0-or-later
//
// "Delivered, not invoiced" on a customer's page: what they keep of cancelled invoices, with the two ways out of it. A list
// that could not be read says so; an empty one takes no room.
import 'dart:async' show unawaited;

import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show ExactQuantity;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/help/help_anchors_money.dart';
import '../../../core/help/help_dot.dart';
import '../../../core/i18n/app_format.dart';
import '../../../core/i18n/format_controller.dart';
import '../../../core/l10n/context_l10n.dart';
import '../../../core/navigation/page_spec.dart';
import '../../../core/realtime/saved_to.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/time/business_calendar.dart' show businessDayOf;
import '../../../core/trace/guarded.dart';
import '../../../core/trace/refusal_text.dart';
import '../../../core/ui/app_snack.dart';
import '../../../core/ui/async_read_body.dart' show ReadFailureBanner;
import '../application/goods_not_out.dart';
import '../providers/goods_with_customer_providers.dart';
import '../providers/money_workspace_seam.dart';
import 'goods_back_seam.dart';
import 'standalone/standalone_invoice_screen.dart';
import 'widgets/purchase_labels.dart';

/// The invoice editor over the draft that invoices kept goods again.
final _draftPage = PageSpec<Map<String, Object?>>(
  '/invoices/goods-again',
  (draft) => StandaloneInvoiceScreen(projectDraft: draft),
  fallback: '/',
);

/// How much of [goods] is out, in the reader's own way of writing numbers.
String goodsAmount(BuildContext context, GoodsWithCustomer goods) => amountOfGoods(context, goods.quantity, goods.unit);

/// [quantity], exact decimal text, with its [unit] where it has one, as the person writes numbers.
String amountOfGoods(BuildContext context, String quantity, String unit) {
  final exact = ExactQuantity.parse(quantity);
  return quantityWithUnit(context.l10n, exact, unit, shown: appFormatOf(context).shownQuantity(exact));
}

/// The goods [customerId] keeps of cancelled invoices, one entry for each line.
class GoodsWithCustomerSection extends ConsumerStatefulWidget {
  const GoodsWithCustomerSection({super.key, required this.workspaceId, required this.customerId});

  final String workspaceId;
  final String customerId;

  @override
  ConsumerState<GoodsWithCustomerSection> createState() => _GoodsWithCustomerSectionState();
}

class _GoodsWithCustomerSectionState extends ConsumerState<GoodsWithCustomerSection> {
  /// Whether a draft is being made: its button rests, so that a second press makes no second one.
  bool _drafting = false;

  ({String workspaceId, String memberId}) get _key =>
      (workspaceId: widget.workspaceId, memberId: widget.customerId);

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final read = ref.watch(goodsWithCustomerProvider(_key));
    if (read.hasError && !read.isLoading) {
      return Padding(
        padding: const EdgeInsets.only(top: AppSpacing.md),
        child: ReadFailureBanner(
          key: const ValueKey('goods-with-customer-failed'),
          error: read.error!,
          refusal: knownRefusalText(l10n, read.error!),
          retryKey: const ValueKey('goods-with-customer-retry'),
          onRetry: () => ref.invalidate(goodsWithCustomerProvider(_key)),
        ),
      );
    }
    // a failed read returned above, and while it is read, or on a server of before, there is nothing to show
    final goods = read.value ?? const <GoodsWithCustomer>[]; // empty-ok: see above
    if (goods.isEmpty) return const SizedBox.shrink();
    final mayInvoice = ref.watch(myPermissionsProvider).contains(WorkspacePermission.issueInvoices);
    final back = ref.watch(goodsBackSeamProvider);
    final mayReceive = back?.offered(ref) ?? false;
    return Column(
      key: const ValueKey('goods-with-customer'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: AppSpacing.md),
        Row(
          children: [
            Expanded(child: Text(l10n.goodsWithCustomerTitle, style: Theme.of(context).textTheme.titleMedium)),
            HelpDot(l10n.goodsWithCustomerTitle, anchor: MoneyHelpAnchor.moneyInvoiceGoodsCancelled),
          ],
        ),
        for (final (i, g) in goods.indexed) ...[
          ListTile(
            key: ValueKey('goods-with-customer-${g.lineId}'),
            contentPadding: EdgeInsets.zero,
            title: Text('${g.name} · ${goodsAmount(context, g)}'),
            subtitle: Text(_from(g)),
          ),
          Wrap(
            spacing: AppSpacing.sm,
            runSpacing: AppSpacing.sm,
            children: [
              // one draft holds every line of its invoice: the button stands once, under the last of them
              if (mayInvoice && (i == goods.length - 1 || goods[i + 1].invoiceId != g.invoiceId))
                FilledButton.tonal(
                  key: ValueKey('goods-invoice-again-${g.invoiceId}'),
                  onPressed: _drafting ? null : () => _invoiceAgain(g),
                  child: Text(l10n.goodsInvoiceAgain),
                ),
              if (mayReceive)
                OutlinedButton(
                  key: ValueKey('goods-received-back-${g.lineId}'),
                  onPressed: () => _receive(back!, g),
                  child: Text(l10n.goodsReceivedBack),
                ),
            ],
          ),
        ],
      ],
    );
  }

  /// Since when [g] is out, and of which invoice.
  String _from(GoodsWithCustomer g) => switch (g.since) {
    final since? => context.l10n.goodsWithCustomerSince(
      appFormatOf(context).dates(DateShape.date).format(businessDayOf(ref.watch(readyWorkspaceContextProvider)?.calendar, since)),
      g.number,
    ),
    null => context.l10n.goodsWithCustomerOf(g.number),
  };

  /// Reads again what a change of these goods shows: this list, the stock, the invoices and the deliveries.
  void _readAgain() {
    unawaited(savedTo(ref, const ['invoices', 'stock_movements', 'goods_deliveries']));
  }

  /// Why the goods could not be drafted again: only the server knows that they are gone, anything else has its usual words.
  String _refused(Object error) => saysGoodsNotOut(error)
      ? context.l10n.goodsNotOut
      : guardedFailureText(context.l10n, error, otherwise: context.l10n.goodsAgainFailed);

  /// Makes the draft that invoices the goods of [g]'s invoice again and opens it.
  Future<void> _invoiceAgain(GoodsWithCustomer g) async {
    setState(() => _drafting = true);
    Map<String, Object?>? draft;
    final refused = await guardSave(
      domain: 'money',
      message: 'the goods could not be drafted again',
      problem: (e) => mounted ? _refused(e) : '',
      action: () async =>
          draft = await ref.read(goodsWithCustomerPortProvider).draftAgain(widget.workspaceId, g.invoiceId),
    );
    if (!mounted) return;
    setState(() => _drafting = false);
    if (refused != null) AppSnack.error(context, refused);
    if (draft case final made?) await _draftPage.open<void>(context, made);
    if (mounted) _readAgain();
  }

  /// Takes the goods of [g] back with the form of the stock.
  Future<void> _receive(GoodsBackSeam seam, GoodsWithCustomer g) async {
    await seam.takeBack(context, ref, workspaceId: widget.workspaceId, movementIds: g.movements);
    if (mounted) _readAgain();
  }
}
