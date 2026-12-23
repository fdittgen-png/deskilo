// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What a person chooses on a credit note besides its quantities: the reason and
// where the goods go, with the rules both follow. No widget, no wording.
import '../domain/credit_note_check.dart';

/// What is missing before a credit note can be checked.
enum CreditNoteChoiceProblem { reason, note, place }

/// The choices as they stand while the sheet is open.
class CreditNoteChoices {
  /// One of the reasons on the list; null with [otherReason] or while none is chosen.
  CreditNoteReason? reason;

  /// Whether the person gives a reason of their own, written in [note].
  bool otherReason = false;

  /// The person's own words, read only with [otherReason].
  String note = '';

  /// Where the goods go by the person's own choice; null while none was made.
  CreditGoodsTo? chosenGoods;

  /// The place chosen for [CreditGoodsTo.place].
  String? placeId;

  /// The name of that place as it was chosen, for the check.
  String placeName = '';

  /// Where the goods go: as chosen, else with the customer when they are
  /// damaged and back to their place otherwise.
  CreditGoodsTo get goodsTo =>
      chosenGoods ??
      (reason == CreditNoteReason.damaged
          ? CreditGoodsTo.customer
          : CreditGoodsTo.origin);

  /// The reason as the credit note keeps it: a code, or the person's words.
  String get reasonText => otherReason ? note.trim() : reason?.wire ?? '';

  /// The choice for the goods as the server reads it.
  CreditNoteGoods get goods => CreditNoteGoods(
    goodsTo,
    placeId: goodsTo == CreditGoodsTo.place ? placeId : null,
  );

  /// What is missing; [withGoods] is whether the invoice sold goods.
  Set<CreditNoteChoiceProblem> problems({required bool withGoods}) => {
    if (!otherReason && reason == null) CreditNoteChoiceProblem.reason,
    if (otherReason && note.trim().isEmpty) CreditNoteChoiceProblem.note,
    if (withGoods && goodsTo == CreditGoodsTo.place && placeId == null)
      CreditNoteChoiceProblem.place,
  };
}
