// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4561 -- the goods delivery's refusal codes (deliver_goods_v1, 1068) with their words, registered with the core table
// (lib/core/trace/feature_refusals.dart) at start.
import '../../../core/trace/feature_refusals.dart';
import '../../../l10n/app_localizations.dart';
import '../domain/delivery_picks.dart' show PickProblem, pickProblemsOfServer;
import '../domain/goods_delivery_refusal.dart';
import 'goods_delivery_unit_codes.dart' show unitCodeRefusalText;

/// Registers the goods delivery's words.
void registerGoodsDeliveryRefusals() =>
    FeatureRefusals.register(_goodsDeliveryWords);

String? _goodsDeliveryWords(
  AppLocalizations l10n,
  String code,
  String? details,
) => switch (GoodsDeliveryRefusal.fromCode(code)) {
  GoodsDeliveryRefusal.featureOff => l10n.goodsDeliveryRefusalOff,
  GoodsDeliveryRefusal.notDeliverable =>
    l10n.goodsDeliveryRefusalNotDeliverable,
  GoodsDeliveryRefusal.moreThanLeft => l10n.goodsDeliveryRefusalMoreThanLeft,
  GoodsDeliveryRefusal.piecesWhole => l10n.goodsDeliveryRefusalPiecesWhole,
  GoodsDeliveryRefusal.lineWhole => l10n.goodsDeliveryRefusalLineWhole,
  GoodsDeliveryRefusal.orderWhole => l10n.goodsDeliveryRefusalOrderWhole,
  GoodsDeliveryRefusal.severalAddresses => l10n.goodsDeliveryRefusalSeveralAddresses,
  GoodsDeliveryRefusal.trackingWords => l10n.goodsDeliveryRefusalTracking,
  GoodsDeliveryRefusal.unknownDelivery => l10n.goodsDeliveryRefusalUnknownDelivery,
  GoodsDeliveryRefusal.pickRefused => _pickWords(l10n, details),
  GoodsDeliveryRefusal.pickCount => l10n.goodsDeliveryRefusalPickCount,
  GoodsDeliveryRefusal.day => l10n.goodsDeliveryRefusalDay,
  GoodsDeliveryRefusal.place => l10n.goodsDeliveryRefusalPlace,
  GoodsDeliveryRefusal.unknown => null,
};

/// Why a lot or a piece cannot leave, where the reason tells the person what to do; the common sentence otherwise.
String _pickWords(AppLocalizations l10n, String? details) {
  if (refusedUnitCode(details) case final refused?) return unitCodeRefusalText(l10n, refused);
  final reason = pickRefusalReason(details);
  if (reason == pickReasonNoPieces) return l10n.goodsDeliveryRefusalPickNoPieces;
  return switch ((pickProblemsOfServer[reason], refusedPickPlace(details))) {
    (PickProblem.expired, _) => l10n.goodsDeliveryRefusalPickExpired,
    (PickProblem.elsewhere, final place?) => l10n.goodsDeliveryRefusalPickElsewhere(place),
    _ => l10n.goodsDeliveryRefusalPickRefused,
  };
}
