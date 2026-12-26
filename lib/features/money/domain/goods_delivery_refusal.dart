// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4561 — why a delivery of goods was refused, read by the code the server raises (deliver_goods_v1, 1068).
import 'dart:convert' show jsonDecode;

import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show JsonReader;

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

/// Why the server refused a code of a unit.
enum UnitCodeRefusal {
  /// The line asks for no codes.
  notAsked('unit_codes_not_asked'),

  /// What was sent is no list of texts.
  malformed('unit_codes_malformed'),

  /// The quantity ends within a unit.
  notWhole('unit_codes_not_whole'),

  /// Not as many codes as units.
  count('unit_codes_count'),
  empty('unit_code_empty'),
  tooLong('unit_code_too_long'),
  twice('unit_code_twice');

  const UnitCodeRefusal(this.wire);

  /// The server's word.
  final String wire;
}

/// A refused code of a unit: its line, its [place] in the list counted from one, and what the server says of it.
typedef RefusedUnitCode = ({UnitCodeRefusal reason, String lineId, int place, String code, int named, int needed});

/// The code of a unit that [details] of a refused pick are about; null when they are about something else.
RefusedUnitCode? refusedUnitCode(String? details) {
  final reason = UnitCodeRefusal.values.where((r) => r.wire == pickRefusalReason(details)).firstOrNull;
  if (reason == null) return null;
  // a code is any text, quotes and backslashes too, so the facts are read as what they are
  final facts = JsonReader.of(jsonDecode(details!), context: 'refused code of a unit');
  int number(String text) => num.tryParse(text)?.toInt() ?? 0;
  return (
    reason: reason,
    lineId: facts.stringOr('line_id'),
    place: facts.intOrNull('pick') ?? 1,
    code: facts.stringOr('code'),
    named: number(facts.stringOr('named')),
    needed: number(facts.stringOr('needed')),
  );
}

final _line = RegExp(r'"line_id":\s*"([^"]+)"');
final _pick = RegExp(r'"pick":\s*([0-9]+)');
