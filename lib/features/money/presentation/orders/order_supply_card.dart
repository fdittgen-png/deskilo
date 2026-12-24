// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The card "Still needed" of an order's page: what of its goods is there, on its way and missing, and for whoever buys
// who can bring the rest, when and for how much, with the button that makes the purchase drafts. The server counts and
// decides; nothing is reserved, and the order can be confirmed whatever stands here.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/i18n/format_controller.dart';
import '../../../../core/ids/request_id.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/navigation/list_detail_route.dart';
import '../../../../core/realtime/saved_to.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/trace/guarded.dart';
import '../../../../core/ui/app_snack.dart';
import '../../../../core/ui/async_read_body.dart';
import '../../../../core/ui/kit/kit_card.dart';
import '../../domain/customer_order.dart';
import '../../providers/customer_order_providers.dart';
import '../../providers/purchase_draft_maker_provider.dart';
import '../quotes/quote_text.dart';
import '../screens/money_view_data.dart';
import 'order_supply_line.dart';

/// What [order] still needs, under its lines as [shown]; nothing at all while everything is there or on its way.
class OrderSupplyCard extends ConsumerStatefulWidget {
  const OrderSupplyCard({super.key, required this.order, required this.shown, required this.workspaceId});

  final CustomerOrder order;

  /// The revision whose lines the page shows, which name the lines of the answer.
  final OrderRevision shown;
  final String workspaceId;

  @override
  ConsumerState<OrderSupplyCard> createState() => _OrderSupplyCardState();
}

/// What is bought of one line: the line and the offer that was chosen for it.
typedef _Picked = ({OrderSupplyLine line, SupplyOffer offer});

class _OrderSupplyCardState extends ConsumerState<OrderSupplyCard> {
  /// The article chosen at a line, by the line's id; a line that is not here takes its first offer.
  final _chosen = <String, String>{};

  /// The request of each supplier with the goods it asks for. It is kept while a try may have been lost, so that the
  /// same goods asked again answer once; other goods are another request.
  final _requests = <String, ({String goods, String id})>{};

  /// The suppliers whose draft was not made at the last press, and why.
  List<({String supplier, String why})> _refused = const [];
  bool _busy = false;

  ({String workspaceId, String orderId}) get _key => (workspaceId: widget.workspaceId, orderId: widget.order.id);

  /// What a press buys, by supplier: the chosen offer of every line with something left to order.
  Map<String, List<_Picked>> _picked(OrderSupply supply) {
    final bySupplier = <String, List<_Picked>>{};
    for (final line in supply.lines) {
      final offers = line.offers ?? const [];
      if (offers.isEmpty || line.itemId == null) continue;
      final offer = _offerOf(line, offers);
      (bySupplier[offer.supplierId] ??= []).add((line: line, offer: offer));
    }
    return bySupplier;
  }

  /// The offer chosen at [line]; the first of [offers] until one is chosen, or when the chosen one is offered no more.
  SupplyOffer _offerOf(OrderSupplyLine line, List<SupplyOffer> offers) =>
      offers.where((o) => o.mappingId == _chosen[line.lineId]).firstOrNull ?? offers.first;

  /// The request id for [goods] from [supplier].
  String _requestFor(String supplier, String goods) {
    final last = _requests[supplier];
    if (last != null && last.goods == goods) return last.id;
    return (_requests[supplier] = (goods: goods, id: newRequestId())).id;
  }

  /// The text of the order's line [lineId], as the lines above write it.
  String _lineText(String lineId) {
    final line = widget.shown.lines.where((l) => l.lineId == lineId).firstOrNull;
    return line == null ? '' : numberedLineText(line);
  }

  /// Makes one purchase draft per supplier of [picked]. A refused one leaves the others made: the card then says whose
  /// was not made and why, and what was made is needed no more, so the next press asks only for the rest.
  Future<void> _make(PurchaseDraftMaker maker, Map<String, List<_Picked>> picked) async {
    if (_busy) return;
    final l10n = context.l10n;
    final saves = SavedTables(ref, const ['purchase_orders']);
    setState(() {
      _busy = true;
      _refused = const [];
    });
    final made = <PurchaseDraftMade>[];
    final refused = <({String supplier, String why})>[];
    for (final MapEntry(key: supplierId, value: lines) in picked.entries) {
      final requestId = _requestFor(
        supplierId,
        [for (final p in lines) '${p.line.lineId} ${p.offer.mappingId} ${p.offer.quantity.micro}'].join('|'),
      );
      final problem = await guardSave(
        domain: 'money',
        message: 'a purchase draft for an order was not made',
        requestId: requestId,
        action: () async {
          made.add(await maker.make(
            widget.workspaceId,
            supplierId: supplierId,
            lines: [
              for (final p in lines)
                (
                  itemId: p.line.itemId!,
                  variantId: p.line.variantId,
                  itemName: _lineText(p.line.lineId),
                  mappingId: p.offer.mappingId,
                  quantity: p.offer.quantity,
                  unit: p.offer.purchaseUnit,
                ),
            ],
            requestId: requestId,
          ));
          _requests.remove(supplierId);
        },
        problem: (e) => maker.problem(l10n, e),
      );
      if (problem != null) refused.add((supplier: lines.first.offer.supplierName, why: problem));
    }
    // after a failure too: a lost answer may stand for a draft that was made
    await saves.readAgain();
    if (!mounted) return;
    setState(() {
      _busy = false;
      _refused = refused;
    });
    if (made.isNotEmpty) AppSnack.success(context, orderDraftsNotice(l10n, made));
    if (made.isEmpty || refused.isNotEmpty) return;
    if (made.length == 1 && made.single.orderId != null) {
      openRecordFrom(context, '$purchaseOrderAddress/${made.single.orderId}');
    } else {
      context.go(purchaseOrdersAddress);
    }
  }

  @override
  Widget build(BuildContext context) {
    final read = ref.watch(orderSupplyProvider(_key));
    final l10n = context.l10n;
    if (read.hasError && !read.isLoading) {
      final why = ReadFailureBanner(
        error: read.error!,
        retryKey: const ValueKey('order-supply-retry'),
        onRetry: () => ref.invalidate(orderSupplyProvider(_key)),
      );
      return _under(
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [Text(l10n.orderSupplyNotRead), why],
        ),
      );
    }
    // what was read before stays while it is read again
    if (!read.hasValue) {
      return ref.watch(mayReadOrderSupplyProvider)
          ? const LinearProgressIndicator(key: ValueKey('order-supply-waiting'))
          : const SizedBox.shrink();
    }
    final supply = read.value;
    if (supply == null || !supply.lines.any((l) => l.lacks || l.unread)) return const SizedBox.shrink();
    final maker = ref.watch(purchaseDraftMakerProvider);
    final mayBuy = MoneyViewData.mayManagePurchases(ref);
    final mayChangeItem = MoneyViewData.purchasePermissionNames(ref).contains('manageStock');
    final picked = _picked(supply);
    return _under(
      KitCard(
        key: const ValueKey('order-supply'),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: AppSpacing.sm,
          children: [
            KitLabel(l10n.orderSupplyTitle),
            for (final line in supply.lines)
              if (line.lacks || line.unread)
                OrderSupplyLineBlock(
                  key: ValueKey('order-supply-line-${line.lineId}'),
                  text: _lineText(line.lineId),
                  line: line,
                  format: appFormatOf(context),
                  draftId: supply.draftId,
                  mayBuy: mayBuy,
                  mayChangeItem: mayChangeItem,
                  chosen: _offerOf,
                  // without the function that makes the draft there is nothing to choose for
                  onChoose: maker == null || _busy
                      ? null
                      : (offer) => setState(() => _chosen[line.lineId] = offer.mappingId),
                ),
            for (final r in _refused)
              Text(
                l10n.orderSupplyNotMade(r.supplier, r.why),
                key: ValueKey('order-supply-refused-${r.supplier}'),
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            if (mayBuy && maker != null && picked.isNotEmpty)
              Align(
                alignment: AlignmentDirectional.centerEnd,
                child: OutlinedButton(
                  key: const ValueKey('order-supply-make'),
                  onPressed: _busy ? null : () => _make(maker, picked),
                  child: Text(l10n.orderSupplyMake(picked.length)),
                ),
              ),
          ],
        ),
      ),
    );
  }

  /// [child] with the gap to the card above it, which only stands where something is shown.
  Widget _under(Widget child) => Padding(padding: const EdgeInsets.only(top: AppSpacing.md), child: child);
}
