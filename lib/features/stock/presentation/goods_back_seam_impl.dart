// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/l10n/context_l10n.dart';
import '../../../core/trace/guarded.dart';
import '../../../core/ui/app_snack.dart';
import '../../../core/ui/open_modal.dart';
import '../../money/presentation/goods_back_seam.dart';
import '../../workspace/domain/workspace_feature.dart';
import '../../workspace/domain/workspace_permission.dart';
import '../../workspace/providers/workspace_providers.dart';
import '../domain/stock_page.dart';
import '../domain/stock_reversals.dart';
import '../providers/stock_providers.dart';
import 'stock_day.dart';
import 'stock_reversal_sheet.dart';
import 'stock_sheet_opener.dart';

/// A movement of a delivery and what of it can still come back.
typedef _Out = ({StockMovementRow row, StockReversible allows});

/// Takes goods of a delivery back with the form of the stock.
class StockGoodsBackSeam implements GoodsBackSeam {
  const StockGoodsBackSeam();

  @override
  bool offered(WidgetRef ref) =>
      ref.watch(enabledFeaturesSyncProvider).containsAll(const {WorkspaceFeature.stockManagement, WorkspaceFeature.stockReturns}) &&
      ref.watch(myPermissionsProvider).contains(WorkspacePermission.manageStock);

  @override
  Future<bool> takeBack(BuildContext context, WidgetRef ref, {required String workspaceId, required List<String> movementIds}) async {
    final l10n = context.l10n;
    final out = await guardRead<List<_Out>?>(
      domain: 'stock',
      message: 'the goods of a delivery could not be read',
      read: () => _out(ref, workspaceId, movementIds),
      fallback: (_) => null,
    );
    if (!context.mounted) return false;
    if (out == null) {
      AppSnack.error(context, l10n.stockReadFailed);
      return false;
    }
    if (out.isEmpty) {
      AppSnack.info(context, l10n.goodsBackNothing);
      return false;
    }
    final chosen = out.length == 1 ? out.single : await _choose(context, out);
    if (chosen == null || !context.mounted) return false;
    var made = false;
    await StockSheetOpener(ref).open(
      context,
      workspaceId,
      what: 'return',
      sheet: (choices) async => made = await showStockReversalSheet(
        context,
        ref.read(stockReversalsProvider),
        source: chosen.row,
        allows: chosen.allows,
        kind: StockReturnKind.customer,
        options: (places: choices.places, days: StockReturnDays.since(ref, chosen.row.occurredAt)),
      ),
      reads: [
        stockReversibleProvider((workspaceId: workspaceId, movementId: chosen.row.id)),
        ...stockLedgerReads,
      ],
    );
    return made;
  }

  /// The movements of which something is still with the customer.
  Future<List<_Out>> _out(WidgetRef ref, String workspaceId, List<String> ids) async {
    final (allowed, rows) = await (
      ref.read(stockReversalsProvider).reversible(workspaceId, ids),
      Future.wait([for (final id in ids) ref.read(stockQueriesProvider).movement(workspaceId, id)]),
    ).wait;
    return [
      for (final row in rows)
        // goods a corrected return put back with the customer come back as sold ones do
        if (row != null && (stockReturnKindOf(row) == StockReturnKind.customer || row.reason == StockReturnKind.correction.wire))
          if (allowed[row.id] case final allows? when !allows.fullyReversed) (row: row, allows: allows),
    ];
  }

  /// Asks which of several items comes back.
  Future<_Out?> _choose(BuildContext context, List<_Out> out) async {
    final id = await showAppDialog<String>(context: context, builder: (_) => GoodsBackChoice(rows: [for (final o in out) o.row]));
    return out.where((o) => o.row.id == id).firstOrNull;
  }
}

/// Which item of a delivery comes back, when it held several; answers the id of the movement it left with.
class GoodsBackChoice extends StatelessWidget {
  const GoodsBackChoice({super.key, required this.rows});

  final List<StockMovementRow> rows;

  @override
  Widget build(BuildContext context) => SimpleDialog(
    title: Text(context.l10n.goodsBackWhich),
    children: [
      for (final row in rows)
        SimpleDialogOption(
          key: ValueKey('goods-back-item-${row.id}'),
          onPressed: () => Navigator.of(context).pop(row.id),
          child: Text(row.itemLabel),
        ),
    ],
  );
}
