// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4746 -- the basket's rules, apart from the session that runs them in order: what a ring-up, a named piece, a batch,
// a new quantity or a removal makes of the lines, and whether a draft prices them. Pure: the session prices what these
// answer, and keeps the state.
import 'counter_till.dart';
import 'till_quantity.dart';

/// One ring-up: [quantity] (exact) of an item; the age the operator confirmed; the amount asked for a weighed item
/// sold by price (#4574); the item whose deposit follows the line.
typedef TillRingUp = ({
  String itemId,
  String name,
  String unit,
  String quantity,
  int? ageConfirmed,
  int? askedMinor,
  ({String itemId, String name, String unit})? deposit,
});

/// [lines] with [ringUp]: a new line, or more on the line the item already has (a weighed item added to its line is
/// more weight; the amount asked stays on a new line only). Null when the sum is not exact.
List<TillLine>? tillLinesWithItem(List<TillLine> lines, TillRingUp ringUp) {
  final (
    :itemId,
    :name,
    :unit,
    :quantity,
    :ageConfirmed,
    :askedMinor,
    :deposit,
  ) = ringUp;
  final out = [...lines];
  final at = out.indexWhere(
    (l) => l.itemId == itemId && l.depositFor == null && !l.returned,
  );
  if (at < 0) {
    out.add(
      TillLine(
        itemId: itemId,
        name: name,
        quantity: quantity,
        unit: unit,
        ageConfirmed: ageConfirmed,
        askedMinor: askedMinor,
      ),
    );
  } else {
    final more = tillQuantitySum(out[at].quantity, quantity);
    if (more == null) return null;
    final had = out[at];
    out[at] =
        TillLine(
          itemId: itemId,
          name: name,
          quantity: more,
          unit: unit,
          ageConfirmed: ageConfirmed ?? had.ageConfirmed,
        ).withPricing(
          price: had.price,
          reason: had.priceReason,
          reasonCode: had.priceReasonCode,
          discount: had.discount,
          discountApproval: had.discountApproval,
          discountApprovedBy: had.discountApprovedBy,
        );
  }
  if (deposit != null) _followDeposit(out, itemId, deposit);
  return out;
}

/// #4436 -- [lines] with the piece tagged [tag] of [itemId]: a new line naming it, or one more named piece on the
/// item's line. Null when the piece is in the basket already: it is one piece, sold once.
List<TillLine>? tillLinesWithPiece(
  List<TillLine> lines, {
  required String itemId,
  required String name,
  required String unit,
  required String tag,
}) {
  if (lines.any((l) => l.pieces.contains(tag))) return null;
  final out = [...lines];
  final at = out.indexWhere((l) => l.itemId == itemId);
  if (at < 0) {
    out.add(
      TillLine(
        itemId: itemId,
        name: name,
        quantity: '0',
        unit: unit,
      ).withPiece(tag),
    );
  } else {
    out[at] = out[at].withPiece(tag);
  }
  return out;
}

/// #4372 -- [lines] with one more of [itemId] from [lot]: on the item's line of that batch, or a new line sold from it.
/// Null when the sum is not exact.
List<TillLine>? tillLinesWithLot(
  List<TillLine> lines, {
  required String itemId,
  required String name,
  required String unit,
  required TillLot lot,
}) {
  final out = [...lines];
  final at = out.indexWhere(
    (l) =>
        l.itemId == itemId &&
        l.lot?.id == lot.id &&
        l.pieces.isEmpty &&
        l.depositFor == null &&
        !l.returned,
  );
  if (at < 0) {
    return out..add(
      TillLine(
        itemId: itemId,
        name: name,
        quantity: '1',
        unit: unit,
      ).withLot(lot),
    );
  }
  final more = tillQuantitySum(out[at].quantity, '1');
  if (more == null) return null;
  return out..[at] = out[at].withQuantity(more);
}

/// [lines] with line [index] at [quantity]; the deposit line that belongs to it follows.
List<TillLine> tillLinesWithQuantity(
  List<TillLine> lines,
  int index,
  String quantity,
) {
  final out = [...lines];
  final line = out[index];
  out[index] = line.withQuantity(quantity);
  if (line.depositFor == null) {
    for (var i = 0; i < out.length; i++) {
      if (out[i].depositFor == line.itemId) {
        out[i] = out[i].withQuantity(quantity);
      }
    }
  }
  return out;
}

/// [lines] without line [index]; a line's deposit goes with it.
List<TillLine> tillLinesWithout(List<TillLine> lines, int index) {
  final gone = lines[index];
  return [
    for (var i = 0; i < lines.length; i++)
      if (i != index &&
          (gone.depositFor != null || lines[i].depositFor != gone.itemId))
        lines[i],
  ];
}

/// #4939 -- the first line of [lines] a sale made offline cannot carry as it is, or null when every line can: an offline sale
/// keeps an item and a quantity at the price the device holds, so a line brought back, at a price or discount of its own, from a
/// lot or as named pieces, sold by amount or after an age check would change meaning on the way. Such a sale waits for the
/// connection; it is never made offline as something else.
int? tillOfflineBlockedLine(List<TillLine> lines) {
  for (var i = 0; i < lines.length; i++) {
    final l = lines[i];
    final plain = !l.returned &&
        l.price == null &&
        l.priceReason == null &&
        l.priceReasonCode == null &&
        l.discount == null &&
        l.discountApproval == null &&
        l.lot == null &&
        l.pieces.isEmpty &&
        l.askedMinor == null &&
        l.ageConfirmed == null;
    if (!plain) return i;
  }
  return null;
}

/// Whether [draft] prices the basket on the screen: the same lines, the same quantities.
bool tillDraftDescribes(TillDraft draft, List<TillLine> lines) {
  if (draft.lines.length != lines.length) return false;
  for (var i = 0; i < lines.length; i++) {
    final said = draft.lines[i].quantity;
    if (said.isNotEmpty &&
        (tillQuantityOf(said) ?? said) !=
            (tillQuantityOf(lines[i].quantity) ?? lines[i].quantity)) {
      return false;
    }
  }
  return true;
}

/// What makes two pricings of [lines] the same call: every field the server prices from.
String tillLinesKey(List<TillLine> lines) => [
  for (final l in lines)
    '${l.itemId}:${l.quantity}:${l.pieces.join('+')}:${l.price ?? ''}:${l.priceReason ?? ''}:${l.priceReasonCode ?? ''}:${l.discount ?? ''}:${l.discountApproval ?? ''}:${l.lot?.id ?? ''}:${l.returned ? 'r' : ''}:${l.askedMinor ?? ''}',
].join(',');

/// Keeps the deposit line of [itemId] at the quantity of the line it belongs to.
void _followDeposit(
  List<TillLine> lines,
  String itemId,
  ({String itemId, String name, String unit}) deposit,
) {
  final parent = lines.indexWhere(
    (l) => l.itemId == itemId && l.depositFor == null && !l.returned,
  );
  final at = lines.indexWhere((l) => l.depositFor == itemId);
  final line = TillLine(
    itemId: deposit.itemId,
    name: deposit.name,
    quantity: lines[parent].quantity,
    unit: deposit.unit,
    depositFor: itemId,
  );
  if (at < 0) {
    lines.insert(parent + 1, line);
  } else {
    lines[at] = line;
  }
}
