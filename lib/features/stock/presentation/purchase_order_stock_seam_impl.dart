// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What the stock adds to an order's page (the seam of money/presentation/purchase_order_stock_seam.dart): what is in
// stock of each line, for a buyer who also manages the stock the put-away of what remains, and a delivery form that may
// also put the goods away in the same command.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show ExactQuantity, isoDay;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/i18n/format_controller.dart';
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
import 'order_goods.dart';
import 'purchase_order_putaway.dart';
import 'put_away_form.dart';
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

/// Whether the reader may see the goods of a document: the goods ledger is on, and the right to view or manage the stock.
bool _reads(WidgetRef ref) {
  final held = ref.watch(myPermissionsProvider);
  return (held.contains(WorkspacePermission.viewStock) || held.contains(WorkspacePermission.manageStock)) &&
      ref.watch(enabledFeaturesSyncProvider).contains(WorkspaceFeature.stockManagement);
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
  OrderGoods? orderGoods(
    BuildContext context,
    WidgetRef ref, {
    required String workspaceId,
    required PurchaseOrder order,
    required bool canWrite,
  }) {
    if (order.state == PurchaseOrderState.draft || !_reads(ref)) return null;
    return readOrderGoods(
      context,
      ref,
      workspaceId: workspaceId,
      order: order,
      onPutAway: canWrite && _allowed(ref)
          ? (delivery, lines) =>
                _putAwayRemaining(context, ref, workspaceId: workspaceId, order: order, delivery: delivery, lines: lines)
          : null,
    );
  }

  /// Opens the put-away of what remains of [delivery], and reads again what the order's page shows once it is recorded.
  Future<void> _putAwayRemaining(
    BuildContext context,
    WidgetRef ref, {
    required String workspaceId,
    required PurchaseOrder order,
    required PurchaseOrderReceipt delivery,
    required List<DeliveredLineProgress> lines,
  }) async {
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
  }

  @override
  Widget? goodsOfDocument(
    BuildContext context,
    WidgetRef ref, {
    required String workspaceId,
    required String kind,
    required String id,
  }) => _reads(ref) ? StockDocumentGoodsBlock(workspaceId: workspaceId, kind: kind, id: id) : null;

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
  bool get mayBeSaved => _draft.mayBeSaved;

  @override
  bool takes(Map<int, ExactQuantity> delivered) => _draft.takes(delivered);

  @override
  bool get opensLines => _draft.also && _draft.opened.isNotEmpty;

  @override
  String? usual(AppLocalizations l10n) => _draft.usual(l10n);

  @override
  List<Widget> buildSwitch(BuildContext context, VoidCallback refresh, {required bool linesOpen, required bool locked}) =>
      _draft.buildSwitch(context, refresh, linesOpen: linesOpen, locked: locked);

  @override
  List<Widget> buildLine(BuildContext context, int lineNo, VoidCallback refresh) => _draft.buildLine(context, lineNo, refresh);

  @override
  FieldErrors validate(AppLocalizations l10n, Map<int, ExactQuantity> delivered) {
    if (!_draft.takes(delivered)) return const {};
    final errors = _draft.validate(l10n, delivered: delivered);
    // a problem in a line that stands closed is shown where it is
    for (final p in _draft.parts) {
      if (errors.keys.any((k) => k.startsWith('putaway-${p.line.lineNo}-'))) _draft.opened.add(p.line.lineNo);
    }
    return errors;
  }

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
      requestId: _draft.requestId,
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
              for (final MapEntry(key: lineNo, value: ReceiptRejection(quantity: refused, :reason, :again)) in delivery.rejected.entries)
                if (refused > ExactQuantity.zero) (lineNo: lineNo, quantity: refused.text, reason: reason, again: again),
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
