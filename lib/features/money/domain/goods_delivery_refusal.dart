// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4561 — why a delivery of goods was refused, read by the code the server raises (deliver_goods_v1, 1068).
import '../../../core/codes/dk_code.dart';

/// The refusals of a delivery; [unknown] for a code this build does not know.
enum GoodsDeliveryRefusal {
  /// Goods deliveries are not switched on in the business.
  featureOff(DkCode.dkj01),

  /// The source (an issued invoice or an accepted quote) or one of its lines cannot be delivered.
  notDeliverable(DkCode.dkj02),

  /// More than is left to deliver on a line.
  moreThanLeft(DkCode.dkj03),

  /// A line whose pieces are named is delivered whole.
  piecesWhole(DkCode.dkj04),

  /// A part of an order line that may not leave in parts.
  lineWhole(DkCode.dkj05),

  /// The order leaves in one delivery, and a line of it is missing.
  orderWhole(DkCode.dkj06),

  /// Lines to different addresses in one delivery.
  severalAddresses(DkCode.dkj07),

  /// The carrier's name or the tracking code is too long, or more than one line.
  trackingWords(DkCode.dkj08),

  /// The delivery is none of this business.
  unknownDelivery(DkCode.dkj09),

  unknown('');

  const GoodsDeliveryRefusal(this.code);

  /// The code the server raises.
  final String code;

  /// The refusal [code] names; [unknown] when it names none of these.
  static GoodsDeliveryRefusal fromCode(String? code) => values.firstWhere(
    (r) => r != unknown && r.code == code,
    orElse: () => unknown,
  );
}
