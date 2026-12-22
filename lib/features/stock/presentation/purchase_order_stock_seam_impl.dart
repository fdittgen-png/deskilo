// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4171 (B) -- what the stock adds to the order pane (the seam of
// money/presentation/purchase_order_stock_seam.dart): for a buyer who also
// manages the stock, with the goods ledger and the receiving asked for, each
// delivery's lines say what is put away and what is still to put away, with a
// button for what remains, and the delivery form may also put the goods away
// in the same command.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show ExactQuantity, isoDay;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/i18n/format_controller.dart';
import '../../../core/l10n/context_l10n.dart';
import '../../../core/trace/guarded.dart';
import '../../../core/ui/form_kit.dart';
import '../../../l10n/app_localizations.dart';
import '../../money/domain/purchase_order.dart';
import '../../money/domain/purchase_order_receipt.dart';
import '../../money/presentation/purchase_order_stock_seam.dart';
import '../../workspace/domain/workspace_feature.dart';
import '../../workspace/domain/workspace_permission.dart';
import '../../workspace/providers/workspace_providers.dart';
import '../domain/put_away_progress.dart';
import '../domain/stock_receiving.dart';
import '../providers/stock_providers.dart';
import 'purchase_order_putaway.dart';
import 'put_away_outcome.dart';
import 'put_away_sheet.dart';
import 'stock_document_goods_block.dart';

/// Whether a buyer who also manages the stock may put a delivery away here:
/// the goods ledger and the receiving asked for, and the right to manage it.
bool _allowed(WidgetRef ref) {
  final features = ref.watch(enabledFeaturesSyncProvider);
  return features.contains(WorkspaceFeature.stockManagement) &&
      features.contains(WorkspaceFeature.stockReceiving) &&
      ref.watch(myPermissionsProvider).contains(WorkspacePermission.manageStock);
}

/// What the put-away reads from the providers.
PutAwayServices _services(WidgetRef ref) => PutAwayServices(
  commands: ref.read(stockReceivingCommandsProvider),
  config: ref.read(stockConfigCommandsProvider),
  queries: ref.read(stockQueriesProvider),
  currency: ref.read(currentWorkspaceProvider).value?.currencyCode ?? '',
  groups: ref.read(stockTagsProvider) ? ref.read(itemGroupsProvider) : null,
);

class StockPurchaseOrderSeam implements PurchaseOrderStockSeam {
  const StockPurchaseOrderSeam();

  @override
  Widget? deliveryActions(
    BuildContext context,
    WidgetRef ref, {
    required String workspaceId,
    required PurchaseOrder order,
  }) => _allowed(ref) ? _DeliveryActions(workspaceId: workspaceId, order: order) : null;

  @override
  Widget? goodsOfDocument(
    BuildContext context,
    WidgetRef ref, {
    required String workspaceId,
    required String kind,
    required String id,
  }) {
    final held = ref.watch(myPermissionsProvider);
    final reads = held.contains(WorkspacePermission.viewStock) || held.contains(WorkspacePermission.manageStock);
    return reads && ref.watch(enabledFeaturesSyncProvider).contains(WorkspaceFeature.stockManagement)
        ? StockDocumentGoodsBlock(workspaceId: workspaceId, kind: kind, id: id)
        : null;
  }

  @override
  Future<ReceiptPutAway?> receiptPutAway(
    BuildContext context,
    WidgetRef ref, {
    required String workspaceId,
    required PurchaseOrder order,
  }) async {
    if (!_allowed(ref)) return null;
    final lines = [
      for (final l in order.lines)
        if (l.remaining > ExactQuantity.zero)
          DeliveredLineProgress(
            lineNo: l.lineNo,
            description: l.description,
            unit: l.unit,
            serviceId: l.serviceId,
            received: l.remaining,
            putAway: ExactQuantity.zero,
          ),
    ];
    final format = appFormatOf(context);
    final providers = ProviderScope.containerOf(context, listen: false);
    final loaded = await loadPutAwayContext(context, _services(ref), workspaceId: workspaceId, lines: lines);
    if (loaded == null) return null;
    return _ReceiptPutAway(
      PutAwayDraft(loaded, order, lines, format: format, followsDelivery: true),
      ref.read(stockReceivingCommandsProvider),
      () => readPutAwayAgain(providers, workspaceId: workspaceId, orderId: order.id),
    );
  }
}

/// The put-away that travels with a delivery being recorded.
class _ReceiptPutAway implements ReceiptPutAway {
  _ReceiptPutAway(this._draft, this._commands, this._readAgain);

  final PutAwayDraft _draft;
  final StockReceivingCommands _commands;
  final VoidCallback _readAgain;

  @override
  void readAgain() => _readAgain();

  @override
  bool get also => _draft.also;

  @override
  List<Widget> buildAlso(BuildContext context, VoidCallback refresh) => _draft.buildAlso(context, refresh);

  @override
  FieldErrors validate(AppLocalizations l10n, Map<int, ExactQuantity> delivered) => !_draft.also
      ? const {}
      : {..._draft.validate(l10n), ..._draft.validateAgainst(l10n, delivered)};

  @override
  Future<String?> record(
    AppLocalizations l10n,
    String workspaceId,
    PurchaseOrder order,
    ReceiptDelivery delivery,
  ) async {
    return guardSave(
      domain: 'stock',
      message: 'a delivery and its put-away were not recorded',
      action: () async {
        await _commands.recordAndPutAway(
          workspaceId,
          DeliveryDraft(
            orderId: order.id,
            orderRevision: order.revision,
            receivedOn: isoDay(delivery.receivedOn),
            lines: [
              for (final e in delivery.delivered.entries)
                if (e.value > ExactQuantity.zero) (lineNo: e.key, quantity: e.value.text),
            ],
            rejected: [
              for (final MapEntry(key: lineNo, value: ReceiptRejection(quantity: refused, :reason)) in delivery.rejected.entries)
                if (refused > ExactQuantity.zero) (lineNo: lineNo, quantity: refused.text, reason: reason),
            ],
            note: delivery.note.trim(),
          ),
          _draft.toAllocations(delivered: delivery.delivered),
          _draft.requestId,
        );
      },
      problem: (e) => _draft.problemOf(l10n, e),
    );
  }

  @override
  void dispose() => _draft.dispose();
}

/// The deliveries of an order with what is put away, and the way to put away what remains.
class _DeliveryActions extends ConsumerWidget {
  const _DeliveryActions({required this.workspaceId, required this.order});

  final String workspaceId;
  final PurchaseOrder order;

  @override
  Widget build(BuildContext context, WidgetRef ref) => DeliveryPutAwayProgress(
    workspaceId: workspaceId,
    order: order,
    keyName: 'purchase-order-putaway',
    onPutAway: (delivery, lines) async {
      // the app's providers: the page under the sheet may be built again while it is open
      final providers = ProviderScope.containerOf(context, listen: false);
      final recorded = await showPutAwaySheet(
        context,
        _services(ref),
        workspaceId: workspaceId,
        order: order,
        receipt: delivery,
        lines: lines,
      );
      if (recorded) readPutAwayAgain(providers, workspaceId: workspaceId, orderId: order.id);
    },
  );
}
