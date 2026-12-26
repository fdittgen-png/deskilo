// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4561 — why a delivery of goods was refused, read by the code the server raises (deliver_goods_v1, 1068).
import '../../../core/codes/dk_code.dart';
import 'delivery_picks.dart' show PickProblem, pickProblemsOfServer;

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

  /// A lot, piece or tag named for a line cannot leave on it.
  pickRefused(DkCode.dkj10),

  /// What is named is not as much as the line delivers; an item kept piece by piece names every piece.
  pickCount(DkCode.dkj11),

  /// The day is in the future, or before the document was binding.
  day(DkCode.dkj12),

  /// The place is none the business sells from.
  place(DkCode.dkj13),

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

/// The reason of a refused pick when the item is not kept piece by piece and a piece was named.
/// The reason of a pick that names a single piece of an item that is not kept piece by piece.
const pickReasonNoPieces = 'no_pieces';

/// The code of the place a refused piece lies in, said with the reason that it lies elsewhere; null without one.
String? refusedPickPlace(String? details) => _place.firstMatch(details ?? '')?.group(1);

final _place = RegExp(r'"place":\s*"([^"]+)"');

/// The reason the server gives with a refused pick, from the refusal's [details]; null when they say none.
String? pickRefusalReason(String? details) => _reason.firstMatch(details ?? '')?.group(1);

/// The key `reason` of a refusal's facts: one of the server's own words, never free text.
final _reason = RegExp(r'"reason":\s*"([a-z_]+)"');

/// Which line and which of its picks a refused pick ([details] of [GoodsDeliveryRefusal.pickRefused]) is, counted from one,
/// with why it was refused where the reason has words of its own; null when the details name no line.
({String lineId, int pick, PickProblem? problem})? refusedPick(String? details) {
  final line = _line.firstMatch(details ?? '')?.group(1);
  if (line == null) return null;
  return (lineId: line, pick: int.parse(_pick.firstMatch(details!)?.group(1) ?? '1'), problem: pickProblemsOfServer[pickRefusalReason(details)]);
}

final _line = RegExp(r'"line_id":\s*"([^"]+)"');
final _pick = RegExp(r'"pick":\s*([0-9]+)');
