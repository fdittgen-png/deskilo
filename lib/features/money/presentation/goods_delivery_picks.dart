// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The lots and pieces of the delivery sheet: one scan field for all tracked lines, and under each line what was scanned for
// it. What a code is taken for is the domain's rule (delivery_picks.dart); the words are here.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show ExactQuantity;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show FilteringTextInputFormatter;

import '../../../core/format/decimal_input.dart' show exactQuantityFromInput;
import '../../../core/i18n/app_format.dart';
import '../../../core/i18n/format_controller.dart';
import '../../../core/ui/form_kit.dart';
import '../../../l10n/app_localizations.dart';
import '../domain/delivery_facts.dart';
import '../domain/delivery_picks.dart';
import '../domain/goods_delivery_refusal.dart';
import '../providers/goods_delivery_providers.dart' show DeliveryScanner;

/// What [pick] is in words: its piece, else its lot, with the day it expires.
String _pickText(BuildContext context, AppLocalizations l10n, DeliveryPick pick) {
  final goods = pick.goods;
  final name = pick.byPiece ? goods.code : l10n.goodsDeliverLot(goods.lot ?? goods.code);
  final expires = goods.expiresOn;
  return expires == null ? name : l10n.goodsDeliverLotExpiry(name, appFormatOf(context).dates(DateShape.date).format(expires));
}

/// The scanned goods of one open sheet, the field they come from and what it says of the last code.
class DeliveryPickFields {
  final picks = DeliveryPicks();
  final _quantities = FormControllers();
  String? _error;
  ScanAsks? _asks;
  List<DeliveryPick> _away = const [];
  String _place = '';

  /// Lets go of the quantity fields.
  void dispose() => _quantities.dispose();

  /// The controller of the quantity of the lot [pick].
  TextEditingController _quantityOf(DeliveryPick pick) => _quantities['${pick.lineId}-${pick.id}'];

  /// What was scanned for [lineId], each lot with its typed quantity.
  List<DeliveryPick> toSend(String lineId) => [
    for (final p in picks.of(lineId))
      DeliveryPick(lineId: p.lineId, goods: p.goods, byPiece: p.byPiece, quantity: p.byPiece ? null : _typed(p)),
  ];

  /// The quantity typed for the lot [pick]; zero while it is none.
  ExactQuantity _typed(DeliveryPick pick) =>
      exactQuantityFromInput(_quantityOf(pick).text, grouping: false).value ?? ExactQuantity.zero;

  /// How many pieces [lineId] still lacks to deliver [quantity]; null for a line kept by lots or an unreadable quantity.
  int? _missing(String lineId, LineTracking line, ExactQuantity? quantity) {
    if (!line.byPiece || quantity == null) return null;
    final needed = line.piecesOf(quantity);
    return needed == null ? null : needed - picks.of(lineId).length;
  }

  /// Why the goods scanned for [lineId] cannot be sent with [quantity], null when they can.
  String? problem(AppLocalizations l10n, AppFormat format, String lineId, LineTracking line, ExactQuantity quantity) {
    if (line.named) return null;
    if (line.byPiece) {
      return switch (_missing(lineId, line, quantity)) {
        null => l10n.goodsDeliverPiecesWhole,
        0 => null,
        final n when n > 0 => l10n.goodsDeliverPiecesMissing('$n'),
        final n => l10n.goodsDeliverPiecesTooMany('${-n}'),
      };
    }
    final lots = picks.of(lineId);
    final named = lots.map(_typed).fold(ExactQuantity.zero, (a, b) => a + b);
    if (lots.isEmpty || (named == quantity && lots.every((p) => !_typed(p).isZero))) return null;
    return l10n.goodsDeliverLotsDiffer(format.quantity(named), format.quantity(quantity));
  }

  /// Takes back what does not lie in [place], and remembers to say so.
  void moveTo(DeliveryPlace place) {
    _away = picks.moveTo(place.id);
    _place = place.title;
  }

  /// The scan field over [lines], the tracked ones that are delivered now, and the question which of several lines a code is
  /// for. [about] answers what a line delivers and its name, [placeId] is where the goods leave from.
  List<Widget> scanFields(
    AppLocalizations l10n,
    DeliveryScanner scanner,
    Map<String, LineTracking> lines, {
    required ({ExactQuantity? Function(String lineId) quantityOf, String Function(String lineId) labelOf}) about,
    required String? placeId,
    required VoidCallback refresh,
  }) => [
    scanner(error: _error, (goods) {
      _away = const [];
      _asks = null;
      _error = null;
      final answer = picks.scan(
        goods,
        lines,
        missing: (l) => _missing(l, lines[l]!, about.quantityOf(l)),
        placeId: placeId,
      );
      switch (answer) {
        case ScanTaken(:final pick):
          _fill(pick, about.quantityOf(pick.lineId));
        case ScanRefused(:final problem):
          _error = _pickProblemText(l10n, problem, goods.code, place: goods.places?.values.join(', '));
        case ScanAsks():
          _asks = answer;
      }
      refresh();
    }),
    if (_asks case final asks?) ...[
      const FormGap.small(),
      Text(l10n.goodsDeliverWhichLine(asks.goods.code), key: const ValueKey('goods-deliver-which-line')),
      Wrap(
        spacing: 8,
        children: [
          for (final line in asks.lineIds)
            ActionChip(
              key: ValueKey('goods-deliver-for-$line'),
              label: Text(about.labelOf(line)),
              onPressed: () {
                _fill(picks.take(asks.goods, line, byPiece: lines[line]!.byPiece), about.quantityOf(line));
                _asks = null;
                refresh();
              },
            ),
        ],
      ),
    ],
    if (_away.isNotEmpty)
      Text(
        l10n.goodsDeliverTakenBack(_place, _away.map((p) => p.goods.lot ?? p.goods.code).join(', ')),
        key: const ValueKey('goods-deliver-taken-back'),
      ),
    const FormGap(),
  ];

  /// Gives a new lot [pick] what its line [delivers] and no other lot of it names yet.
  void _fill(DeliveryPick pick, ExactQuantity? delivers) {
    if (pick.byPiece || delivers == null) return;
    final others = picks.of(pick.lineId).where((p) => p.id != pick.id).map(_typed).fold(ExactQuantity.zero, (a, b) => a + b);
    _quantityOf(pick).text = others >= delivers ? '' : (delivers - others).text;
  }

  /// What stands under the line [lineId]: how many pieces are scanned, or that the first lot to expire leaves, and each lot
  /// and piece with the way to take it back.
  List<Widget> underLine(
    BuildContext context,
    AppLocalizations l10n,
    String lineId,
    LineTracking line,
    ExactQuantity? quantity,
    VoidCallback refresh,
  ) {
    final mine = picks.of(lineId);
    final needed = quantity == null ? null : line.piecesOf(quantity);
    return [
      if (line.named)
        Text(l10n.goodsDeliverLineNamed, key: ValueKey('goods-deliver-named-$lineId'))
      else if (line.byPiece && needed != null)
        Text(l10n.goodsDeliverPieces('${mine.length}', '$needed'), key: ValueKey('goods-deliver-pieces-$lineId'))
      else if (!line.byPiece && mine.isEmpty)
        Text(l10n.goodsDeliverLotsByExpiry, key: ValueKey('goods-deliver-expiry-$lineId')),
      for (final pick in mine)
        Row(
          children: [
            Expanded(
              child: pick.byPiece
                  ? Text(_pickText(context, l10n, pick))
                  : AppTextField(
                      key: ValueKey('goods-deliver-lot-$lineId-${pick.id}'),
                      controller: _quantityOf(pick),
                      label: l10n.goodsDeliverLotQuantity(_pickText(context, l10n, pick)),
                      keyboardType: const TextInputType.numberWithOptions(decimal: true),
                      inputFormatters: [FilteringTextInputFormatter.allow(RegExp('[0-9.,]'))],
                    ),
            ),
            IconButton(
              key: ValueKey('goods-deliver-drop-$lineId-${pick.id}'),
              tooltip: l10n.goodsDeliverTakeBack(_pickText(context, l10n, pick)),
              icon: const Icon(Icons.close),
              onPressed: () {
                picks.drop(pick);
                _error = null;
                refresh();
              },
            ),
          ],
        ),
      const FormGap(),
    ];
  }

  /// A refusal of the server that names one of the scanned goods, with the name of its line; null for any other.
  String? refusal(AppLocalizations l10n, String? code, String? details, String Function(String lineId) labelOf) {
    if (GoodsDeliveryRefusal.fromCode(code) != GoodsDeliveryRefusal.pickRefused) return null;
    final at = refusedPick(details);
    if (at == null) return null;
    final goods = picks.of(at.lineId).elementAtOrNull(at.pick - 1)?.goods;
    final name = goods?.lot ?? goods?.code;
    final why = at.problem;
    return name == null || why == null ? null : l10n.goodsDeliverPickAt(labelOf(at.lineId), _pickProblemText(l10n, why, name, place: refusedPickPlace(details)));
  }
}

/// Why the scanned [code] was not taken; [place] is where it lies, when that is known.
String _pickProblemText(AppLocalizations l10n, PickProblem problem, String code, {String? place}) => switch (problem) {
  PickProblem.unknown => l10n.goodsDeliverPickUnknown(code),
  PickProblem.itemOnly => l10n.goodsDeliverPickItemOnly(code),
  PickProblem.otherItem => l10n.goodsDeliverPickOther(code),
  PickProblem.twice => l10n.goodsDeliverPickTwice(code),
  PickProblem.complete => l10n.goodsDeliverPickComplete(code),
  PickProblem.needsPiece => l10n.goodsDeliverPickNeedsPiece(code),
  PickProblem.gone => l10n.goodsDeliverPickGone(code),
  PickProblem.elsewhere when place != null => l10n.goodsDeliverPickLiesIn(code, place),
  PickProblem.elsewhere => l10n.goodsDeliverPickElsewhere(code),
  PickProblem.expired => l10n.goodsDeliverPickExpired(code),
};
