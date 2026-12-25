// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4561 -- the goods delivery's refusal codes (deliver_goods_v1, 1068) with their words, registered with the core table
// (lib/core/trace/feature_refusals.dart) at start.
import '../../../core/trace/feature_refusals.dart';
import '../../../l10n/app_localizations.dart';
import '../domain/goods_delivery_refusal.dart';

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
  GoodsDeliveryRefusal.pickRefused =>
    pickRefusalReason(details) == pickReasonNoPieces
        ? l10n.goodsDeliveryRefusalPickNoPieces
        : l10n.goodsDeliveryRefusalPickRefused,
  GoodsDeliveryRefusal.pickCount => l10n.goodsDeliveryRefusalPickCount,
  GoodsDeliveryRefusal.day => l10n.goodsDeliveryRefusalDay,
  GoodsDeliveryRefusal.place => l10n.goodsDeliveryRefusalPlace,
  GoodsDeliveryRefusal.unknown => null,
};
