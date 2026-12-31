// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What two linked businesses change on an order both have a document of, by the server's rules: one change waits per side,
// an answer names the one that was read, only what was agreed goes into the buyer's sent order, the seller gets a draft that
// a person confirms, and what cannot be done waits without stopping the one who sends.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show ExactQuantity;
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import '../../codes/dk_code.dart';
import '../../trace/trace_logger.dart';
import '../seed/purchasing/demo_purchasing_domain.dart' show PurchaseOrderLimits;
import 'demo_orders_domain.dart';
import 'fake_counterpart_limits.dart';
import 'fake_counterpart_rows.dart';

/// What the document of one side states now, and its revision; -1 while there is none.
typedef SharedStatement = ({CounterpartDocumentState state, CounterpartTerms? terms, int revision});

/// The purchase order behind a shared order, as a wish is judged against it: whether it takes changes, and what holds each
/// line, by the line's id.
typedef SharedPurchase = ({bool open, int revision, Map<String, ({int lineNo, num arrived, String bill})> lines});

/// The two documents of a shared order in the businesses' own stores, read and written there.
abstract interface class SharedOrderDocuments {
  /// Whether [workspaceId] has the shared orders on.
  Future<bool> runs(String workspaceId);

  /// What the document of [side] states now.
  Future<SharedStatement> stated(SharedOrderRow row, CounterpartSide side);

  /// The buyer's order of [row]; null while there is none.
  Future<SharedPurchase?> purchase(SharedOrderRow row);

  /// Writes [terms] of the seller into the buyer's order; what holds it back, and nothing is written then.
  Future<SharedOrderHold?> intoPurchaseOrder(SharedOrderRow row, CounterpartTerms terms);

  /// Takes [terms] of the buyer into an amended draft of the seller's order.
  Future<void> intoSalesDraft(SharedOrderRow row, CounterpartTerms terms, String requestId);

  /// Whether the seller's order has an open draft.
  Future<bool> hasSalesDraft(SharedOrderRow row);

  /// Cancels the document of [side]; why it stays, and nothing is written then.
  Future<CounterpartSyncReason?> cancel(SharedOrderRow row, CounterpartSide side, String reason, String requestId);
}

/// What the seller of a shared order ships, told to its buyer: neither asks for an answer, and the seller's command goes
/// through whatever the buyer's order takes.
abstract interface class SharedOrderShipments {
  /// Tells the buyer of [row] what stands now: the seller's days and all its deliveries. Told twice it says the same; an
  /// order that takes nothing is left as it is.
  void tell(SharedOrderRow row);

  /// What the buyer of [row] reads of the shipment; null while the seller said nothing.
  CounterpartShipment? read(SharedOrderRow row);

  /// What the buyer of [row] was told of the seller's line [saleLineId] and what it accepted of it; null when nothing was told.
  ({ExactQuantity sent, ExactQuantity accepted})? accepted(SharedOrderRow row, String saleLineId);

  /// Whether the buyer has its order of [row] complete or closed.
  bool buyerDone(SharedOrderRow row);
}

/// A refusal as the server words it.
PostgrestException counterpartRefusal(String code, String? detail) =>
    PostgrestException(message: 'a shared order was refused', code: code, details: detail);

/// The changes of the shared orders that both sides have a document of.
class FakeCounterpartChanges {
  /// [takesOver] says whether [side] of a row takes over by itself what comes in.
  FakeCounterpartChanges({required this.documents, required this.clock, required this.takesOver});

  final SharedOrderDocuments documents;
  final DateTime Function() clock;
  final Future<LinkAutoAccept?> Function(SharedOrderRow row, CounterpartSide side) takesOver;

  /// Whether what happens to one document is told to the other side; a row whose link ended is not linked any more.
  Future<bool> tells(SharedOrderRow row) async =>
      row.state == CounterpartState.linked && await documents.runs(row.seller) && await documents.runs(row.buyer);

  /// How the two stand, as the business on [side] reads it.
  Future<CounterpartSync> seen(SharedOrderRow row, CounterpartSide side) async {
    final mine = await documents.stated(row, side);
    final other = otherSide(side);
    final runs = await tells(row);
    var state = row.syncState, reason = row.syncReason, hold = row.hold;
    CounterpartStatement? theirs;
    if (runs) {
      final now = await _standing(row);
      // the reason an agreed change was not written is kept while the two still differ
      if (now.state != CounterpartSyncState.diverged || state != CounterpartSyncState.diverged || reason == null) {
        reason = now.reason;
        hold = null;
      }
      state = now.state;
      final t = await documents.stated(row, other);
      final terms = t.state == CounterpartDocumentState.draft ? null : t.terms;
      theirs = CounterpartStatement(
        state: t.state,
        digest: _mark(t.state, terms),
        terms: matchedTerms(row.matches, terms, mine.terms, of: other),
      );
    }
    final buys = side == CounterpartSide.buyer;
    return CounterpartSync(
      state: state,
      reason: reason,
      lineNo: buys ? hold?.line : null,
      bill: buys ? hold?.bill ?? '' : '',
      mine: CounterpartStatement(state: mine.state, terms: mine.terms),
      theirs: theirs,
      asks: [
        for (final c in row.changes)
          if (c.waits)
            CounterpartAsk(
              id: c.id,
              number: c.number,
              side: c.side,
              kind: c.kind,
              madeAt: c.madeAt,
              reason: c.reason,
              terms: c.side == side ? c.terms : matchedTerms(row.matches, c.terms, mine.terms, of: other),
              agreedAt: c.agreedAt,
              automatic: c.automatic && c.side != side,
              weighed: c.side == side ? null : c.weighed,
              canAnswer: runs && c.side != side,
            ),
      ],
      answered: [
        for (final s in const [CounterpartSide.buyer, CounterpartSide.seller])
          if (row.changes.where((c) => c.side == s && _ended(c)).lastOrNull case final c?)
            CounterpartAnswered(
              side: s,
              kind: c.kind,
              applied: c.state == SharedOrderChangeState.applied,
              answeredAt: c.answeredAt,
              reason: c.answerReason,
              refusal: c.refusal,
              automatic: c.automatic && c.state == SharedOrderChangeState.applied && c.side != side,
              weighed: c.automatic && c.state == SharedOrderChangeState.applied && c.side != side ? c.weighed : null,
            ),
      ],
    );
  }

  /// Whether [c] was answered, rather than replaced.
  bool _ended(SharedOrderChange c) =>
      c.state == SharedOrderChangeState.applied || c.state == SharedOrderChangeState.refused;

  /// How the two stand now: whoever is asked first while a change waits, else what comparing them gives. A document that is
  /// not there or not confirmed yet disagrees with nothing.
  Future<({CounterpartSyncState state, CounterpartSyncReason? reason})> _standing(SharedOrderRow row) async {
    if (row.state != CounterpartState.linked) return (state: CounterpartSyncState.inSync, reason: null);
    if (row.changes.where((c) => c.waits).firstOrNull case final first?) return (state: asks(first), reason: null);
    final s = await documents.stated(row, CounterpartSide.seller);
    final b = await documents.stated(row, CounterpartSide.buyer);
    final states = {s.state, b.state};
    final reason = switch (s.state) {
      _ when states.contains(CounterpartDocumentState.none) => null,
      _ when states.contains(CounterpartDocumentState.cancelled) =>
        states.length > 1 ? CounterpartSyncReason.cancelled : null,
      CounterpartDocumentState.unstated => CounterpartSyncReason.price,
      CounterpartDocumentState.draft => null,
      _ when s.terms?.currency != b.terms?.currency => CounterpartSyncReason.currency,
      _ when !termsAgree(row.matches, s.terms, b.terms) => CounterpartSyncReason.terms,
      _ => null,
    };
    return (state: reason == null ? CounterpartSyncState.inSync : CounterpartSyncState.diverged, reason: reason);
  }

  /// The state of an order whose [change] waits: the other side is asked.
  CounterpartSyncState asks(SharedOrderChange change) => change.side == CounterpartSide.seller
      ? CounterpartSyncState.pendingBuyer
      : CounterpartSyncState.pendingSeller;

  /// Writes down how the two stand; [hold] says why an agreed change could not be written.
  Future<void> settle(SharedOrderRow row, [SharedOrderHold? hold]) async {
    final now = await _standing(row);
    final differs = now.state == CounterpartSyncState.diverged;
    row
      ..syncState = now.state
      ..syncReason = differs ? hold?.reason ?? now.reason : null
      ..hold = differs ? hold : null;
  }

  /// The mark of what a document states, which an answer to it names.
  String _mark(CounterpartDocumentState state, CounterpartTerms? terms) => [
    state.name,
    if (terms != null) ...[
      terms.currency,
      terms.wantedOn,
      for (final l in terms.lines)
        (l.id, l.description, l.quantity, l.unit, l.priced ? (l.unitPriceCents, l.priceWithVat) : null),
    ],
  ].join('|');

  /// Writes a change of [side] that waits for the other; the one of that side that waited gives way. [from] names the
  /// request that made it and the revision of the document it was said from.
  SharedOrderChange say(
    SharedOrderRow row,
    CounterpartSide side,
    CounterpartAskKind kind, {
    CounterpartTerms? terms,
    String reason = '',
    ({String? requestId, int? revision}) from = (requestId: null, revision: null),
  }) {
    row.waiting(side)?.close(SharedOrderChangeState.superseded, clock());
    final change = SharedOrderChange(
      id: '${row.id}-change-${row.changes.length + 1}',
      number: row.changes.where((c) => c.side == side).length + 1,
      side: side,
      kind: kind,
      terms: terms,
      reason: reason.trim(),
      madeAt: clock(),
      requestId: from.requestId,
      revision: from.revision,
    );
    row.changes.add(change);
    return change;
  }

  /// The document of [side] was sent again as its [revision]: what it says otherwise than the other one waits for the other
  /// side. False when that revision said nothing new and nothing was sent of it before.
  Future<bool> sentAgain(SharedOrderRow row, CounterpartSide side, int revision) async {
    if (row.changes.any((c) => c.side == side && c.revision == revision)) return true;
    final own = await documents.stated(row, side);
    final other = await documents.stated(row, otherSide(side));
    if (own.state != CounterpartDocumentState.stands || own.revision != revision) return false;
    final sells = side == CounterpartSide.seller;
    if (termsAgree(row.matches, (sells ? own : other).terms, (sells ? other : own).terms)) return false;
    final from = (requestId: null, revision: revision);
    final said = say(row, side, CounterpartAskKind.revise, terms: own.terms, from: from);
    await settle(row);
    await takeOver(row, said);
    return true;
  }

  /// The seller confirmed its order, closed its rest or cancelled it, with a [reason]. Terms that equal the buyer's wish are
  /// agreed by both and go into the purchase order; other terms wait for the buyer.
  Future<void> saleChanged(SharedOrderRow row, String reason) async {
    if (!await tells(row)) return;
    final s = await documents.stated(row, CounterpartSide.seller);
    final b = await documents.stated(row, CounterpartSide.buyer);
    final wish = row.waiting(CounterpartSide.buyer);
    row.waiting(CounterpartSide.seller)?.close(SharedOrderChangeState.superseded, clock());
    final buyerStands = b.state != CounterpartDocumentState.none && b.state != CounterpartDocumentState.cancelled;
    SharedOrderChange? said;
    if (s.state == CounterpartDocumentState.cancelled) {
      _endedBy(wish);
      if (buyerStands) said = say(row, CounterpartSide.seller, CounterpartAskKind.cancel, reason: reason);
    } else {
      final stands = s.state == CounterpartDocumentState.stands;
      if (wish != null && wish.kind == CounterpartAskKind.revise) {
        if (stands && termsAgree(row.matches, s.terms, wish.terms)) return _come(row, wish, s, b);
        // the seller took the wish and confirmed something else: its own terms are what the buyer is asked about now
        if (wish.agreedAt != null) wish.close(SharedOrderChangeState.superseded, clock());
      }
      if (stands && buyerStands && !termsAgree(row.matches, s.terms, b.terms)) {
        said = say(
          row,
          CounterpartSide.seller,
          CounterpartAskKind.revise,
          terms: s.terms,
          reason: reason,
          from: (requestId: null, revision: s.revision),
        );
      }
    }
    await settle(row);
    await takeOver(row, said);
  }

  /// The buyer's [wish] was confirmed by the seller, whose order states [s]: it goes into the purchase order, which stated [b].
  Future<void> _come(SharedOrderRow row, SharedOrderChange wish, SharedStatement s, SharedStatement b) async {
    final same = b.state != CounterpartDocumentState.cancelled && termsAgree(row.matches, s.terms, b.terms);
    final hold = same ? null : await documents.intoPurchaseOrder(row, s.terms!);
    wish
      ..agreedAt ??= clock()
      ..close(_endOf(hold), clock(), because: hold?.reason);
    await settle(row, hold);
  }

  /// How an agreed change ends that [hold] kept out of the document, or nothing did.
  SharedOrderChangeState _endOf(SharedOrderHold? hold) =>
      hold == null ? SharedOrderChangeState.applied : SharedOrderChangeState.refused;

  /// The buyer cancelled its order or closed its rest, with a [reason]: the seller is asked to follow, unless its order says
  /// so already.
  Future<void> purchaseChanged(SharedOrderRow row, String reason) async {
    if (!await tells(row)) return;
    final s = await documents.stated(row, CounterpartSide.seller);
    final b = await documents.stated(row, CounterpartSide.buyer);
    final theirs = row.waiting(CounterpartSide.seller);
    row.waiting(CounterpartSide.buyer)?.close(SharedOrderChangeState.superseded, clock());
    final sellerStands = s.state != CounterpartDocumentState.cancelled;
    SharedOrderChange? said;
    if (b.state == CounterpartDocumentState.cancelled) {
      _endedBy(theirs);
      if (sellerStands) said = say(row, CounterpartSide.buyer, CounterpartAskKind.cancel, reason: reason);
    } else {
      if (theirs?.kind == CounterpartAskKind.revise && termsAgree(row.matches, theirs!.terms, b.terms)) {
        theirs
          ..agreedAt = clock()
          ..close(SharedOrderChangeState.applied, clock());
      }
      if (sellerStands && !termsAgree(row.matches, s.terms, b.terms)) {
        said = say(
          row,
          CounterpartSide.buyer,
          CounterpartAskKind.revise,
          terms: b.terms,
          reason: reason,
          from: (requestId: null, revision: b.revision),
        );
      }
    }
    await settle(row);
    await takeOver(row, said);
  }

  /// A cancellation answers the [change] of the other side that waited: one that asked for it has come true.
  void _endedBy(SharedOrderChange? change) => change?.kind == CounterpartAskKind.cancel
      ? change?.close(SharedOrderChangeState.applied, clock())
      : change?.close(SharedOrderChangeState.refused, clock(), because: CounterpartSyncReason.cancelled);

  /// The change [ask] names, as it was read by its receiver; an older one is refused.
  SharedOrderChange asked(SharedOrderRow row, CounterpartAsk ask) {
    final change = row.changes.firstWhere((c) => c.id == ask.id);
    if (change.number != ask.number || change.state == SharedOrderChangeState.superseded) throw _stale;
    return change;
  }

  /// Agrees to [change]; the same answer again does nothing.
  Future<void> accept(SharedOrderRow row, SharedOrderChange change, String requestId) async {
    if (change.state == SharedOrderChangeState.applied || change.answeredRequest == requestId) return;
    if (change.waits && change.agreedAt != null && await documents.hasSalesDraft(row)) return;
    if (!change.waits) throw counterpartRefusal(DkCode.dkq20, 'answered');
    await _open(row);
    await _carryOut(row, change, requestId, automatic: false);
  }

  /// Refuses [change] with a [reason]; neither document is written.
  Future<void> refuse(SharedOrderRow row, SharedOrderChange change, String reason, String requestId) async {
    final why = reason.trim();
    if (why.isEmpty || why.length > 500) throw counterpartRefusal(DkCode.dkq06, 'reason');
    if (change.state == SharedOrderChangeState.refused && change.answeredRequest == requestId) return;
    if (!change.waits) throw counterpartRefusal(DkCode.dkq20, 'answered');
    await _open(row);
    change
      ..answerReason = why
      ..answeredRequest = requestId
      ..close(SharedOrderChangeState.refused, clock());
    await settle(row);
  }

  /// The buyer wishes its sent order changed; a wish that equals the order takes back the one that waits.
  Future<void> wish(
    SharedOrderRow row, {
    required int revision,
    required List<CounterpartWish> lines,
    required DateTime? wantedOn,
    required String requestId,
  }) async {
    if (row.changes.any((c) => c.side == CounterpartSide.buyer && c.requestId == requestId)) return;
    await _open(row);
    final order = await documents.purchase(row);
    if (order == null || !order.open) throw counterpartRefusal(DkCode.dkq20, 'not_open');
    if (order.revision != revision) throw _stale;
    if (lines.isEmpty || lines.length > 100) throw counterpartRefusal(DkCode.dkq06, 'lines');
    final now = (await documents.stated(row, CounterpartSide.buyer)).terms!;
    final wished = _wished(row, now, lines);
    for (final l in now.lines) {
      final quantity = wished.where((w) => w.id == l.id).firstOrNull?.quantity ?? 0;
      final held = order.lines[l.id]!;
      if (quantity < held.arrived) throw counterpartRefusal(DkCode.dkq19, 'line_${held.lineNo}_received');
      if (held.bill.isNotEmpty && quantity < l.quantity) {
        throw counterpartRefusal(DkCode.dkq19, 'line_${held.lineNo}_billed:${held.bill}');
      }
    }
    final terms = termsWith(now, wished, wantedOn: _day(wantedOn));
    SharedOrderChange? said;
    if (_asksNothing(now, terms)) {
      row.waiting(CounterpartSide.buyer)?.close(SharedOrderChangeState.superseded, clock());
    } else {
      final from = (requestId: requestId, revision: null);
      said = say(row, CounterpartSide.buyer, CounterpartAskKind.revise, terms: terms, from: from);
    }
    await settle(row);
    await takeOver(row, said);
  }

  /// The [lines] as terms of the order that states [now]: one it has keeps its price, a new one has none.
  List<CounterpartLine> _wished(SharedOrderRow row, CounterpartTerms now, List<CounterpartWish> lines) {
    final wished = <CounterpartLine>[];
    for (final (i, w) in lines.indexed) {
      final n = i + 1;
      if (w.quantity <= 0 || w.quantity > PurchaseOrderLimits.maxQuantity) {
        throw counterpartRefusal(DkCode.dkq06, 'line_${n}_quantity');
      }
      if (w.id case final id?) {
        final was = now.lines.where((l) => l.id == id).firstOrNull;
        if (was == null || wished.any((l) => l.id == id)) throw counterpartRefusal(DkCode.dkq06, 'line_${n}_id');
        wished.add(lineWith(was, quantity: w.quantity));
        continue;
      }
      final words = w.description.trim();
      if (words.isEmpty || words.length > 300) throw counterpartRefusal(DkCode.dkq06, 'line_${n}_description');
      wished.add(
        CounterpartLine(
          id: '${row.id}-wish-${row.changes.length + 1}-$n',
          description: words,
          quantity: w.quantity,
          unitPriceCents: 0,
          priced: false,
          unit: w.unit.trim(),
          articleCode: w.articleCode.trim(),
        ),
      );
    }
    return wished;
  }

  /// Whether [wish] asks for nothing else than the order says [now].
  bool _asksNothing(CounterpartTerms now, CounterpartTerms wish) {
    final change = counterpartDifference(now, wish);
    return !change.dates && change.added.isEmpty && change.removed.isEmpty && change.changed.isEmpty;
  }

  /// Takes what the other document states, as it was read under [digest], into the one of [side]: as though the other side had
  /// just sent it.
  Future<void> takeTheirs(SharedOrderRow row, CounterpartSide side, String digest, String requestId) async {
    final other = otherSide(side);
    if (row.changes.any((c) => c.side == other && c.answeredRequest == requestId)) return;
    final theirs = await _differing(row, other);
    final terms = theirs.state == CounterpartDocumentState.draft ? null : theirs.terms;
    if (_mark(theirs.state, terms) != digest) throw _stale;
    final said = _handedOver(row, other, theirs);
    try {
      await _carryOut(row, said, requestId, automatic: false);
    } on Object {
      // as the server undoes the whole command: nothing was said when nothing could be taken
      if (said.waits) row.changes.remove(said);
      rethrow;
    }
  }

  /// Sends what the document of [side] states to the other side, where it waits.
  Future<void> sendMine(SharedOrderRow row, CounterpartSide side, String requestId) async {
    if (row.changes.any((c) => c.side == side && c.requestId == requestId)) return;
    final said = _handedOver(row, side, await _differing(row, side), requestId: requestId);
    await settle(row);
    await takeOver(row, said);
  }

  /// What the document of [side] states, of an order whose two documents differ and where nothing waits.
  Future<SharedStatement> _differing(SharedOrderRow row, CounterpartSide side) async {
    await _open(row);
    if ((await _standing(row)).state != CounterpartSyncState.diverged) throw _stale;
    return documents.stated(row, side);
  }

  /// Says what [stated] of [side] is, a cancelled document as a cancellation.
  SharedOrderChange _handedOver(
    SharedOrderRow row,
    CounterpartSide side,
    SharedStatement stated, {
    String? requestId,
  }) => switch (stated.state) {
    CounterpartDocumentState.cancelled => say(
      row,
      side,
      CounterpartAskKind.cancel,
      from: (requestId: requestId, revision: null),
    ),
    CounterpartDocumentState.stands => say(
      row,
      side,
      CounterpartAskKind.revise,
      terms: stated.terms,
      from: (requestId: requestId, revision: stated.revision),
    ),
    CounterpartDocumentState.unstated => throw counterpartRefusal(DkCode.dkq19, 'document'),
    _ => throw counterpartRefusal(DkCode.dkq20, 'not_open'),
  };

  /// Takes over [change] by itself where its receiver has that switched on. A cancellation waits for a person once anything
  /// arrived or is billed, and so does everything that is refused; the one who sent it hears nothing of it.
  Future<void> takeOver(SharedOrderRow row, SharedOrderChange? change) async {
    if (change == null || !change.waits || change.agreedAt != null) return;
    final set = await takesOver(row, otherSide(change.side));
    if (set == null) return;
    if (change.terms case final asked? when change.kind == CounterpartAskKind.revise) {
      final own = await documents.stated(row, otherSide(change.side));
      change.weighed = weighDemoChange(
        first: row.versions.last.terms,
        own: own.terms,
        asked: asked,
        matches: row.matches,
        limit: set.limit,
      );
      if (change.weighed?.asks != null) return;
    }
    if (change.side == CounterpartSide.seller && change.kind == CounterpartAskKind.cancel) {
      final lines = (await documents.purchase(row))?.lines.values;
      if (lines?.any((l) => l.arrived > 0 || l.bill.isNotEmpty) ?? false) return;
    }
    try {
      await _open(row);
      await _carryOut(row, change, '${change.id}:auto', automatic: true);
    } on Exception catch (e, st) {
      TraceLogger.instance.log(TraceLevel.debug, 'demo', 'linked order waits for a person', error: e, stackTrace: st);
    }
  }

  /// Carries out what [change] asks of the side that received it. What the document cannot take is written down as refused,
  /// unless it was to be taken over by itself: it waits then.
  Future<void> _carryOut(
    SharedOrderRow row,
    SharedOrderChange change,
    String requestId, {
    required bool automatic,
  }) async {
    final receiver = otherSide(change.side);
    SharedOrderHold? hold;
    if (change.kind == CounterpartAskKind.cancel) {
      final why = await documents.cancel(row, receiver, change.reason, '$requestId:cancel');
      if (why != null) hold = (reason: why, line: null, bill: '');
    } else if (receiver == CounterpartSide.buyer) {
      hold = await documents.intoPurchaseOrder(row, change.terms!);
      if (hold == null) await _wishFollows(row);
    } else {
      await documents.intoSalesDraft(row, change.terms!, requestId);
      change
        ..agreedAt = clock()
        ..answeredRequest = requestId
        ..automatic = automatic;
      return settle(row);
    }
    if (hold != null && automatic) throw counterpartRefusal(DkCode.dkq19, hold.reason.name);
    change
      ..agreedAt ??= clock()
      ..answeredRequest = requestId
      ..automatic = automatic
      ..close(_endOf(hold), clock(), because: hold?.reason);
    await settle(row, hold);
  }

  /// The wish that waits has the new prices of its order; one that asks for nothing else than the order now says has come true.
  Future<void> _wishFollows(SharedOrderRow row) async {
    final wish = row.waiting(CounterpartSide.buyer);
    final now = (await documents.stated(row, CounterpartSide.buyer)).terms;
    if (wish == null || wish.kind != CounterpartAskKind.revise || now == null) return;
    final prices = {for (final l in now.lines) l.id: l};
    final terms = termsWith(wish.terms!, [
      for (final l in wish.terms!.lines) lineWith(l, pricedAs: prices[l.id]),
    ], wantedOn: wish.terms!.wantedOn);
    wish.terms = terms;
    if (!_asksNothing(now, terms)) return;
    wish
      ..agreedAt ??= clock()
      ..close(SharedOrderChangeState.applied, clock());
  }

  /// Refuses to write on an order that is not joined, whose link ended, or that one of the two does not share any more.
  Future<void> _open(SharedOrderRow row) async {
    if (row.state == CounterpartState.ended) throw counterpartRefusal(DkCode.dkq22, 'no_link');
    if (row.state != CounterpartState.linked) throw counterpartRefusal(DkCode.dkq20, 'not_open');
    if (!await tells(row)) throw counterpartRefusal(DkCode.dkg01, null);
  }

  /// The refusal of what changed since it was read.
  PostgrestException get _stale => counterpartRefusal(DkCode.dkq20, 'stale');
}

/// The calendar day of [at].
DateTime? _day(DateTime? at) => at == null ? null : DateTime(at.year, at.month, at.day);
