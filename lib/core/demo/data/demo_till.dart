// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4366 -- the Demo's till: the server's rules of the counter receipt, in memory. A draft prices each line from the
// reference business's shop catalogue (a price on the GROSS basis, half away from zero once per line, the totals the
// sums of the lines); a sale numbers the receipt from a counter of its own and answers the same sale again under the
// same request id. A country that is not ready is a Demo choice: [ready] false answers the server's `unavailable`.
//
// #4184 -- the readiness is the server's registry for the case the Demo's owners declared (no fiscal register
// obligation; #5230: the declaration their settings hold, `counter.fiscal_obligation`): France, Germany, Spain and
// the United Kingdom are supported with the specification each row rests on, Italy is
// unavailable, and a country the registry does not name has no operation at all. A sale freezes its version-1
// document, read back through the same versioned reader as the server's.
//
// #4718 -- the facade over small units under till/: the pure rules (demo_till_rules.dart: the registry, prices,
// amounts), what a till is set up with (demo_till_setup.dart), its state (demo_till_store.dart), and one class per
// concern: the sale (demo_till_sale.dart), the correction (demo_till_correction.dart), the tenders and the drawer
// (demo_till_tenders.dart), the catalogue's passes (demo_till_passes.dart) and the seeded book (demo_till_seed.dart).
// The money domain comes in through one door (till/demo_till_domain.dart). DemoTill keeps the ports' API and delegates.
import 'demo_till_drawer.dart';
import 'demo_till_lots.dart';
import 'demo_till_parts.dart';
import 'demo_tse_signer.dart';
import 'money/demo_use_catalogue.dart' show DemoUseCatalogue;
import 'till/demo_till_correction.dart';
import 'till/demo_till_domain.dart';
import 'till/demo_till_figures.dart';
import 'till/demo_till_goods.dart';
import 'till/demo_till_hanging.dart';
import 'till/demo_till_passes.dart';
import 'till/demo_till_rules.dart' show demoTillReadiness;
import 'till/demo_till_sale.dart';
import 'till/demo_till_seed.dart';
import 'till/demo_till_setup.dart';
import 'till/demo_till_store.dart';
import 'till/demo_till_tenders.dart';

export 'till/demo_till_rules.dart' show demoDayDeskItem;
export 'till/demo_till_store.dart' show DemoSeededLine, DemoShortGoods, DemoSoldLine;

class DemoTill with DemoApprovals implements TillPort, TillOfflinePort, CounterBookPort, TillCopyPort, TillLotsSource {
  DemoTill({required this.country, required this.currency, required this.vatPercent, this.ready = true,
    this.minorDigits = 2, this.drawer, this.clock, this.pricing = const DemoTillPricing(), this.tse, this.passes,
    this.reducedRates});

  /// #4819 -- the business's own reduced VAT rates, which price a food item.
  final Iterable<num> Function()? reducedRates;

  /// #4811 -- the business's stock ledger the goods of a finalized sale leave; set with the till's port, null where
  /// the Demo keeps no stock for this business.
  DemoCounterGoods? Function()? goods;

  /// #5230 -- the business's declaration (`counter.fiscal_obligation`) as its settings hold it, read on each readiness:
  /// the readiness and the settings editor read one value. Unset (a till built alone), the Demo's declared case `none`.
  Future<String> Function(String workspaceId)? declaration;

  /// Whether the business takes meal vouchers (`counter.meal_vouchers`), as its settings have it; unset, it takes none.
  bool Function()? mealVouchers;

  /// The price of a service with a key at the till, as the business's services have it now.
  int? Function(String itemId)? madePrice;

  /// #4718 P4 -- the catalogue whose passes a finalized sale writes and a correction takes back.
  final DemoUseCatalogue Function()? passes;

  /// #4476 -- the Demo business's discount limit and its cashier's right to change a price.
  @override final DemoTillPricing pricing;

  final String country;

  /// #4369 -- the German till's TSE: it signs each sale, or fails while it is out; null where no TSE signs.
  final DemoTseSigner? tse;
  final String currency;
  final int vatPercent;

  /// False makes every operation unavailable, whatever the registry says.
  final bool ready;
  final int minorDigits;

  /// The cash drawer of this business: with its sessions on, a sale needs an open session on its till, and a cash sale
  /// goes into it.
  final DemoTillDrawer? drawer;

  /// The Demo's clock, stamping a sale; without it a sale is not kept for the trace.
  final DateTime Function()? clock;
  @override
  TillLotsPort get lotsPort => DemoTillLots(clock: clock); // #4366 -- the lots it sells from (demo_till_lots.dart)

  final _s = DemoTillStore();
  late final _setup = DemoTillSetup(country: country, currency: currency, vatPercent: vatPercent, ready: ready,
      minorDigits: minorDigits, drawer: drawer, clock: clock, pricing: pricing, tse: tse, reducedRates: reducedRates,
      mealVouchers: () => mealVouchers?.call() ?? false, madePrice: (id) => madePrice?.call(id));
  late final _passes = DemoTillPasses(passes);
  late final _sale = DemoTillSale(_setup, _s, this, _passes, _line, () => goods?.call());
  late final _correction = DemoTillCorrection(_setup, _s, _passes, () => goods?.call());
  late final _tenders = DemoTillTenders(_setup, _s, _sale, _line);
  late final _seeded = DemoTillSeed(_setup, _s);

  /// The sales the card paid that have no receipt, and their way back.
  late final hanging = DemoTillHanging(_setup, _s, _sale);

  /// The goods paid sales could not take from the stock.
  List<DemoShortGoods> get shortGoods => _s.shortGoods;

  /// The counts of an article recorded so far, by their ids: set with the till's port, as [goods].
  void countsFrom(Future<Set<String>> Function(String workspaceId, String itemId) read) => _s.countIds = read;

  /// What this till is to the return, the books, the French sales report and the figures.
  late final figures = DemoTillFigures(_setup, _s, drawer);

  /// The traced lines sold so far, oldest first: what the trace finds from a track ID (#4436).
  List<DemoSoldLine> get soldLines => List.unmodifiable(_s.soldLines);

  /// #4373 -- the Demo's connection: while it is down every call to the server gets no answer at all, as when the line
  /// is lost.
  bool connected = true;

  void _line() {
    if (!connected) throw StateError('no connection');
  }


  @override
  Future<TillReadiness> readiness(String workspaceId) async {
    _line();
    final declared = await declaration?.call(workspaceId) ?? 'none';
    return demoTillReadiness(country, ready: ready, declaration: declared);
  }

  // ── the sale (till/demo_till_sale.dart) ──

  @override
  Future<TillDraft> draft(String workspaceId, {required String requestId, required List<TillLine> lines,
      String? receiptId, int? expectedRevision, TillDraftHeader header = const TillDraftHeader()}) =>
      _sale.draft(workspaceId, requestId: requestId, lines: lines, receiptId: receiptId,
          expectedRevision: expectedRevision, header: header);

  @override
  Future<TillSold> finalize(String workspaceId, {required String requestId, required String receiptId,
      required int expectedRevision, required List<TillTender> tenders}) =>
      _sale.finalize(workspaceId, requestId: requestId, receiptId: receiptId, expectedRevision: expectedRevision,
          tenders: tenders);

  /// #4369 -- one piece of [itemId] sold for cash, drafted and finalized as a cashier does; the receipt's id.
  Future<String> sellForCash(String workspaceId, String id, {required String itemId, required String name}) =>
      _sale.sellForCash(workspaceId, id, itemId: itemId, name: name);

  @override
  Future<int> copy(String workspaceId, {required String requestId, required String receiptId}) =>
      _sale.copy(workspaceId, requestId: requestId, receiptId: receiptId);

  @override
  Future<CounterReceiptDocument> receipt(String workspaceId, String receiptId) => _sale.receipt(workspaceId, receiptId);

  @override
  Future<CounterBookReceipt?> openDraft(String workspaceId) => _sale.openDraft(workspaceId);

  /// The receipt this till made last, as the book reads it.
  CounterBookReceipt get lastReceipt => _s.book.values.last.read();

  @override
  Future<CounterBook> book(String workspaceId) => _sale.book(workspaceId);

  // ── the correction (till/demo_till_correction.dart) ──

  @override
  Future<String> correct(String workspaceId, {required String requestId, required String originalId,
      required List<CounterBookQuantity> lines, required String reason}) =>
      _correction.correct(workspaceId, requestId: requestId, originalId: originalId, lines: lines, reason: reason);

  /// #4611 -- the whole of the sale [receiptId] taken back, as the cashier corrects it.
  Future<String> takeBackWhole(String workspaceId, String id, String receiptId, {required String reason}) =>
      _correction.takeBackWhole(workspaceId, id, receiptId, reason: reason);

  @override
  Future<void> refund(String workspaceId, {required String requestId, required String correctionId,
      required List<CounterRefundPart> parts, String? approvalId}) =>
      _correction.refund(
        workspaceId,
        requestId: requestId,
        correctionId: correctionId,
        parts: parts,
        approvalId: approvalId,
      );

  @override
  Future<void> returnGoods(String workspaceId, {required String requestId, required String correctionId,
      required List<CounterBookQuantity> lines}) =>
      _correction.returnGoods(workspaceId, requestId: requestId, correctionId: correctionId, lines: lines);

  // ── the tenders and the drawer (till/demo_till_tenders.dart) ──

  @override
  Future<TillCardAsked> requestCard(String workspaceId, {required String requestId, required String receiptId,
      required int amountMinor}) =>
      _tenders.requestCard(workspaceId, requestId: requestId, receiptId: receiptId, amountMinor: amountMinor);

  @override
  Future<({String state, String? reconciliation})> resolveCard(String workspaceId, {required String requestId,
      required String tenderId, required String outcome, String providerRef = ''}) =>
      _tenders.resolveCard(workspaceId, requestId: requestId, tenderId: tenderId, outcome: outcome,
          providerRef: providerRef);

  @override
  Future<void> resolveTender(String workspaceId, {required String requestId, required String tenderId,
      required String outcome, required String providerRef}) =>
      _tenders.resolveCard(workspaceId, requestId: requestId, tenderId: tenderId, outcome: outcome,
          providerRef: providerRef);

  @override
  Future<void> reconcileTender(String workspaceId, {required String requestId, required String tenderId}) =>
      _tenders.reconcileTender(workspaceId, requestId: requestId, tenderId: tenderId);

  @override
  Future<OfflineSyncAnswer> sync(String workspaceId, {required String sessionId, required DateTime offlineSince,
      required List<OfflineSale> sales, required int minorDigits}) =>
      _tenders.sync(workspaceId, sessionId: sessionId, offlineSince: offlineSince, sales: sales,
          minorDigits: minorDigits);

  @override
  Future<OfflineList> list(String workspaceId, {required String sessionId}) =>
      _tenders.list(workspaceId, sessionId: sessionId);

  // ── the seeded book (till/demo_till_seed.dart) ──

  /// #4367 -- a sale finalized on [tillId] at [at], in the book and the drawer's session (demo_till_saturday): paid in
  /// cash, or (#4576, [card]) by a card whose answer was lost and then read back from the terminal's journal.
  void seedSale(String id, String tillId, DateTime at, List<DemoSeededLine> sold, {bool card = false}) =>
      _seeded.seedSale(id, tillId, at, sold, card: card);

  /// Opens the book with one cash sale and one sale whose card answer was lost.
  void seed() => _seeded.seed();

  /// #4372 -- the shop's tagged pieces at the counter: two gift baskets sold by their tags, one taken back.
  void seedGiftBaskets() => _seeded.seedGiftBaskets();
}
