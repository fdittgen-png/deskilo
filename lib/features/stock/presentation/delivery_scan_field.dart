// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Where the lots and pieces of a delivery are scanned: the stock's own scan bar (scanner, camera, NFC) and a field for the
// code of a label, all on one feed, so that the codes are answered in the order they came. It says what a code names and
// where that lies; which line it is for is the delivery's to decide (the seam deliveryScannerProvider of the money feature).
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show ExactQuantity;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/l10n/context_l10n.dart';
import '../../../core/trace/guarded.dart';
import '../../../core/ui/form_kit.dart';
import '../../money/providers/goods_delivery_providers.dart';
import '../../workspace/domain/workspace_feature.dart';
import '../../workspace/domain/workspace_permission.dart';
import '../../workspace/providers/workspace_providers.dart' show currentWorkspaceProvider, enabledFeaturesSyncProvider, myPermissionsProvider;
import '../domain/stock_bulk_read.dart' show pieceInStock;
import '../domain/stock_code_resolver.dart';
import '../domain/stock_scan_session.dart';
import '../domain/stock_where_is.dart';
import '../providers/stock_providers.dart';
import 'stock_scan_bar.dart';
import 'stock_scan_feed.dart';

/// Puts the stock's scan field into the delivery sheet where the business keeps stock.
final deliveryScannerFromStock = deliveryScannerProvider.overrideWith((ref) {
  if (!ref.watch(enabledFeaturesSyncProvider).contains(WorkspaceFeature.stockManagement)) return null;
  return (onGoods, {error}) => DeliveryScanField(onGoods: onGoods, error: error);
});

/// Lets codes be read by who may see the stock: the server answers nobody else what a code names.
final deliveryCodesFromStock = deliveryCodesReadableProvider.overrideWith((ref) {
  final held = ref.watch(myPermissionsProvider);
  return held.contains(WorkspacePermission.viewStock) || held.contains(WorkspacePermission.manageStock);
});

/// The scan bar and the field of one delivery; [error] is what the delivery says of the last code. Drawn through the seam;
/// a test mounts it alone.
@visibleForTesting
class DeliveryScanField extends ConsumerStatefulWidget {
  const DeliveryScanField({required this.onGoods, this.error, super.key});

  final ValueChanged<ScannedGoods> onGoods;
  final String? error;

  @override
  ConsumerState<DeliveryScanField> createState() => _DeliveryScanFieldState();
}

class _DeliveryScanFieldState extends ConsumerState<DeliveryScanField> {
  final _code = TextEditingController();
  late final _answers = _WithPlaces(ref);
  late final _feed = _RepeatableFeed(
    resolver: _answers,
    workspaceId: ref.read(currentWorkspaceProvider).value?.id ?? '',
    session: _NamingSession((answer) => widget.onGoods(_goodsOf(answer, _answers.where))),
    onResult: (_) {},
  );

  @override
  void dispose() {
    _feed.dispose();
    _code.dispose();
    super.dispose();
  }

  /// Reads what was typed and makes room for the next code.
  void _submit(String text) {
    _code.clear();
    if (text.trim().isNotEmpty) _feed.scan(text.trim());
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      if (ref.watch(stockScanningProvider)) StockScanBar(feed: _feed, onOpenItems: () {}, saysOutcome: false),
      AppTextField(
        key: const ValueKey('goods-deliver-scan'),
        controller: _code,
        label: context.l10n.goodsDeliverScanField,
        error: widget.error,
        textInputAction: TextInputAction.done,
        onSubmitted: _submit,
      ),
    ],
  );
}

/// A feed that reads a tag again: a piece taken back may be read a second time.
class _RepeatableFeed extends StockScanFeed {
  _RepeatableFeed({required super.resolver, required super.workspaceId, required super.session, required super.onResult});

  @override
  void readTag(String uid) => scan(uid.toUpperCase());
}

/// A session that counts nothing: it hands on what each code names.
class _NamingSession extends StockScanSession {
  _NamingSession(this._onAnswer);

  final ValueChanged<StockCodeResolution> _onAnswer;

  @override
  ScanResult apply(
    StockCodeResolution resolution, {
    bool Function(ScannedPlace place)? placeAllowed,
    bool Function(ScannedItem item)? itemAllowed,
    bool fromTag = false,
    ({String? lot, String? expiresOn})? gs1,
  }) {
    _onAnswer(resolution);
    return ScanResult(ScanOutcome.refused, code: resolution.code, fromTag: fromTag);
  }
}

/// Resolves a code and, for a lot or a piece, reads where it lies. The feed serves one code at a time, so [where] belongs to
/// the answer given last.
class _WithPlaces implements StockCodeResolver {
  _WithPlaces(this._ref);

  final WidgetRef _ref;

  /// Null when the last code names no lot or piece, or its places could not be read: then the server decides alone.
  WhereIsAnswer? where;

  @override
  Future<StockCodeResolution> resolve(String workspaceId, String code) async {
    where = null;
    final places = _ref.read(stockWhereIsProvider);
    final answer = await _ref.read(stockCodeResolverProvider).resolve(workspaceId, code);
    final item = answer.item?.id ?? '';
    if (item.isNotEmpty && (answer.lotId != null || answer.isPieceTag)) {
      where = await guardRead<WhereIsAnswer?>(
        domain: 'stock',
        message: 'the places of scanned goods were not read',
        read: () => places.whereIs(workspaceId, item, lotId: answer.lotId),
        fallback: (_) => null,
      );
    }
    return answer;
  }
}

/// What a delivery reads of [answer], with the places [where] names.
ScannedGoods _goodsOf(StockCodeResolution answer, WhereIsAnswer? where) {
  final item = answer.item;
  final lots = [...?where?.places.where((p) => p.lotId != null && p.lotId == answer.lotId)];
  return ScannedGoods(
    kind: item == null || item.id.isEmpty
        ? ScannedGoodsKind.unknown
        : answer.isPieceTag
        ? ScannedGoodsKind.piece
        : answer.lotId != null
        ? ScannedGoodsKind.lot
        : ScannedGoodsKind.item,
    code: answer.code,
    itemId: item?.id,
    itemName: item?.name ?? '',
    variantId: answer.variantId,
    lotId: answer.lotId,
    lot: answer.lotCode,
    expiresOn: DateTime.tryParse(lots.firstOrNull?.expiresOn ?? ''),
    places: where == null
        ? null
        : answer.isPieceTag
        ? _placesOfPiece(answer.code, where)
        : {
            for (final p in lots)
              if (!p.isVirtual && p.quantity > ExactQuantity.zero) p.locationId: p.locationCode,
          },
  );
}

/// The one place the piece with the tag [code] lies in, none once it left; null when the answer does not list it.
Map<String, String>? _placesOfPiece(String code, WhereIsAnswer where) =>
    switch (where.pieces?.where((p) => p.tags.contains(code)).firstOrNull) {
      null => null,
      final piece => pieceInStock(piece.state) ? {piece.locationId: piece.locationCode} : const {},
    };
