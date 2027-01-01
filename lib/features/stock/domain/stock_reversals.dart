// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4172 (B) -- returns, corrections and counts behind one port. A return or a
// correction reverses ONE movement for a quantity and is bounded by what that
// movement still allows; a count records what was observed and waits for
// someone who may approve it. Each logical return, each line of it and each
// count has an identity of its own, kept by the form that made it, apart from
// the transport request id: a retry answers what was recorded. Quantities are
// exact decimal text.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';

/// What a return follows.
enum StockReturnKind {
  /// Goods come back from a customer after a sale, to a real place.
  customer('customer'),

  /// Goods go back to the supplier of a delivery, from where they are now.
  supplier('supplier'),

  /// A movement undone by a movement back.
  correction('correction');

  const StockReturnKind(this.wire);

  /// The word the server reads.
  final String wire;

  /// The kind named [wire]; null for one a newer server sent.
  static StockReturnKind? of(String? wire) => values.where((k) => k.wire == wire).firstOrNull;
}

/// One thing already reversed on a movement.
class StockReversalEntry {
  const StockReversalEntry({
    required this.returnId,
    required this.lineId,
    required this.kind,
    required this.quantity,
    required this.movementId,
    this.again,
  });

  final String returnId;
  final String lineId;
  final String kind;
  final ExactQuantity quantity;

  /// The movement the reversal wrote.
  final String movementId;

  /// What was said of the goods: true when they are sent again, false when the matter is closed, null when nobody was asked.
  final bool? again;
}

/// A movement, how much of it was reversed and how much still can be.
class StockReversible {
  const StockReversible({
    required this.movementId,
    required this.reason,
    required this.quantity,
    required this.reversed,
    required this.remaining,
    required this.reversals,
    this.mayGoAgain = false,
    this.againWhole = false,
    this.againMost,
  });

  final String movementId;
  final String reason;
  final ExactQuantity quantity;
  final ExactQuantity reversed;
  final ExactQuantity remaining;
  final List<StockReversalEntry> reversals;

  /// Whether the person who takes the goods back has to say if they are sent again: their order still takes a delivery.
  final bool mayGoAgain;

  /// Whether the order names the pieces of this line, so that it is sent again whole or not at all.
  final bool againWhole;

  /// How much of what is left may be sent again: a linked buyer told how much it accepted, and that is not sent again.
  /// Null where nobody said.
  final ExactQuantity? againMost;

  /// Whether the buyer accepted all that is left, so that nobody is asked: the matter is closed.
  bool get acceptedByBuyer => !mayGoAgain && !fullyReversed && againMost == ExactQuantity.zero;

  bool get fullyReversed => remaining <= ExactQuantity.zero;
}

/// One line of a return: the movement it reverses, how much, and the real
/// place the goods go back to (customer) or leave from (supplier); a
/// correction names none. [again] says of goods a customer returned whether they
/// are sent again; null where nobody was asked.
typedef StockReturnLineDraft = ({
  String lineId,
  String sourceMovementId,
  String quantity,
  String? locationId,
  String note,
  bool? again,
});

/// What a return recorded: its identity and the movements it wrote.
typedef StockReturnResult = ({String returnId, List<String> movementIds, ExactQuantity remaining});

/// Where a count stands.
enum StockCountState {
  /// Counted, waiting for someone who may approve it.
  recorded,
  applied,
  rejected,
  cancelled,
  /// A value a newer server sent and this app does not know: shown as not known, and nothing is done on a guess.
  unknown;

  static StockCountState fromWire(String wire) => values.firstWhere(
    (s) => s != unknown && s.name == wire,
    orElse: () => StockCountState.unknown,
  );
}

/// What a person decides about a count.
enum StockCountDecision { apply, reject, cancel }

/// A count: what was observed against what the ledger held.
class StockCountRow {
  const StockCountRow({
    required this.countId,
    required this.itemId,
    required this.locationId,
    required this.observed,
    required this.baseline,
    required this.state,
    required this.stale,
    required this.authorMemberId,
    this.variantId,
    this.lotId,
    this.reason = '',
    this.decidedByMemberId,
    this.decidedAt,
    this.movementId,
  });

  final String countId;
  final String itemId;
  final String? variantId;
  final String? lotId;
  final String locationId;
  final ExactQuantity observed;
  final ExactQuantity baseline;
  final StockCountState state;

  /// Recorded, and the stock moved since it was counted: it cannot be
  /// applied, it is counted again.
  final bool stale;
  final String reason;
  final String authorMemberId;
  final String? decidedByMemberId;
  final DateTime? decidedAt;

  /// The adjustment an applied count made (none for a count with no
  /// difference).
  final String? movementId;

  ExactQuantity get difference => observed - baseline;
}

/// The returns and corrections of stock, and its counts.
/// What a count says: its identity, the scope counted, what was seen.
typedef StockCountDraft = ({
  String countId,
  String itemId,
  String locationId,
  String observed,
  String requestId,
  String? variantId,
  String? lotId,
  String reason,
  // #4537 -- the business's coded reason of the difference, beside the words; null when none was picked
  String? reasonCode,
});

abstract interface class StockReversals {
  /// What each movement allows to be reversed.
  Future<Map<String, StockReversible>> reversible(String workspaceId, List<String> movementIds);

  /// What was written about the goods, as their condition, by the movement that each return wrote: of the returns of
  /// [movementId], and of the one that [movementId] itself is. A return without words is left out.
  Future<Map<String, String>> notes(String workspaceId, String movementId);

  /// Makes (or answers again) one logical return, dated [occurredAt]; without it, now.
  Future<StockReturnResult> makeReturn(
    String workspaceId,
    String returnId,
    StockReturnKind kind,
    List<StockReturnLineDraft> lines,
    String requestId, {
    DateTime? occurredAt,
  });

  /// The counts of the business, newest first.
  Future<List<StockCountRow>> counts(String workspaceId);

  /// Records a count of [itemId] at [locationId] (and its variant and lot);
  /// nothing moves.
  Future<void> recordCount(String workspaceId, StockCountDraft draft);

  /// Applies, rejects or cancels a count.
  Future<void> decideCount(
    String workspaceId,
    String countId,
    StockCountDecision decision,
    String requestId, {
    String note = '',
  });
}
