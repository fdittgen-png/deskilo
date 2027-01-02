// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4718 -- the Demo till's state: a receipt of its book and the store that holds everything the till remembers.
import '../../../codes/dk_code.dart';
import '../demo_till_parts.dart' show DemoTillCopies, demoTillRefused;
import 'demo_till_domain.dart';
import 'demo_till_goods.dart' show DemoCounterGoodsLine;
import 'demo_till_rules.dart' show demoTillNumber;

/// A receipt of the Demo's book, as the server holds it.
class DemoTillReceipt {
  DemoTillReceipt({
    required this.id,
    required this.kind,
    required this.lines,
    required this.totals,
    this.revision = 1,
    this.correctsId,
    this.reason = '',
  });

  final String id;
  final String kind;
  List<CounterBookLine> lines;
  TillTotals totals;
  int revision;
  String state = 'draft';
  String number = '';
  DateTime? finalizedAt;
  final String? correctsId;
  final String reason;
  String? tillId;

  /// #4583 -- the customer's note the receipt prints; empty for none.
  String note = '';
  String? subjectId; // #4583
  final List<CounterBookTender> tenders = [];
  int refunded = 0;

  /// What of [refunded] went back as meal vouchers.
  int refundedVoucher = 0;
  final Map<String, int> returned = {};

  CounterBookReceipt read() => CounterBookReceipt(
    id: id,
    kind: kind,
    state: state,
    currency: totals.currency,
    totalMinor: totals.grossMinor,
    taxMinor: totals.taxMinor,
    revision: revision,
    lines: lines,
    tenders: List.unmodifiable(tenders),
    number: number,
    finalizedAt: finalizedAt,
    correctsId: correctsId,
    reason: reason,
    tillId: tillId,
    refundedMinor: refunded,
    refundedVoucherMinor: refundedVoucher,
    returned: {
      for (final e in returned.entries) e.key: counterQuantityText(e.value),
    },
  );
}

/// #4436 -- one traced line a sale froze: its receipt, when, and the track IDs it took, as `counter_line_tracks` keeps them.
typedef DemoSoldLine = ({
  String lineId,
  String receiptId,
  String number,
  DateTime at,
  List<TillTrack> tracks,
});

/// #4576 -- a line of a seeded sale: its label, exact quantity and unit, its unit price (minor units) and whether it is goods.
typedef DemoSeededLine = ({
  String label,
  String quantity,
  String unit,
  int each,
  bool goods,
});

/// Goods a paid sale could not take: how much of which article on which receipt. [countedBefore] is the counts of the
/// article there were at the sale, so only a later one answers the row.
class DemoShortGoods {
  DemoShortGoods({
    required this.itemId,
    required this.itemName,
    required this.quantity,
    required this.unit,
    required this.number,
    required this.soldAt,
    required this.countedBefore,
  });

  final String itemId, itemName, quantity, unit, number;
  final DateTime soldAt;
  final Set<String> countedBefore;
}

/// #4718 -- everything the Demo's till remembers, in one place: the book, the drafts and the baskets they priced, the
/// frozen documents, the request ids already answered, the counters, the offline sales and the copies printed.
class DemoTillStore {
  int revision = 0;
  int sales = 0;
  int tenderSeq = 0;
  final Map<String, TillDraft> drafts = {};
  final Map<String, List<Map<String, Object?>>> frozenLines = {};

  /// #4819 -- the VAT rate of each booked line, by its id, so a correction credits it at the rate it was sold at.
  final Map<String, num> lineRates = {};
  final Map<String, TillSold> done = {};
  final Map<String, TillDraft> answered = {};
  final Map<String, Map<String, Object?>> frozen = {};

  /// The basket each open draft priced: what its sale takes.
  final Map<String, List<TillLine>> lines = {};
  final Map<String, Object?> replayed = {};

  /// #4372 -- the tags of the pieces taken back at the counter: a piece comes back once.
  final Set<String> piecesBack = {};
  final Map<String, DemoTillReceipt> book = {};
  final Map<String, String> tillOf = {};

  /// #4867 -- the till each finalized sale was made on: its correction and refund are that till's.
  final Map<String, String> soldOn = {};
  final List<DemoSoldLine> soldLines = [];

  /// The revision each card authorization was asked for.
  final Map<String, int> offered = {};

  /// When the terminal's yes was recorded, by receipt.
  final Map<String, DateTime> paidAt = {};

  /// The goods paid sales could not take, the oldest first.
  final List<DemoShortGoods> shortGoods = [];

  /// The ids of the counts recorded so far for an article; null where the Demo keeps no stock for this business.
  Future<Set<String>> Function(String workspaceId, String itemId)? countIds;

  /// Writes down the goods [short] of the sale [number] made at [at], named as the basket's [lines] name them.
  Future<void> keepShort(
    String workspaceId,
    List<DemoCounterGoodsLine> short, {
    required String number,
    required DateTime at,
    required List<TillLine> lines,
  }) async {
    for (final g in short) {
      final line = lines[g.n - 1];
      shortGoods.add(DemoShortGoods(
        itemId: g.itemId,
        itemName: line.name,
        quantity: g.quantity.text,
        unit: line.unit,
        number: number,
        soldAt: at,
        countedBefore: await countIds?.call(workspaceId, g.itemId) ?? const {},
      ));
    }
  }

  // #4373 -- the offline sales: the server's rules in memory (cash only, an item's price as it is now, each request
  // once, a gap reported).
  final Map<String, OfflineSaleResult> offlineByRequest = {};
  final Map<String, List<OfflineSaleRow>> offlineRows = {};
  final copies = DemoTillCopies();

  String number() => demoTillNumber(++sales);

  ({DemoTillReceipt rec, int at}) tender(String tenderId) {
    for (final r in book.values) {
      final at = r.tenders.indexWhere((t) => t.id == tenderId);
      if (at >= 0) return (rec: r, at: at);
    }
    throw demoTillRefused(DkCode.dkl04, 'not a card tender of this business');
  }

  /// What the finalized corrections of [lineId] already credit.
  int credited(String lineId) => [
    for (final r in book.values)
      if (r.kind == 'correction')
        for (final l in r.lines)
          if (l.correctsLineId == lineId) l.grossMinor,
  ].fold(0, (a, b) => a + b);

  DemoTillReceipt correction(String id) {
    final rec = book[id];
    if (rec == null || rec.kind != 'correction' || rec.state != 'finalized') {
      throw demoTillRefused(
        DkCode.dkl04,
        'this follows a finalized correction',
      );
    }
    return rec;
  }
}
