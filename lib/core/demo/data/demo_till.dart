// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4366 -- the Demo's till: the server's rules of the counter receipt, in memory. A draft prices each line from the
// reference business's shop catalogue (a price on the GROSS basis, half away from zero once per line, the totals the
// sums of the lines); a sale numbers the receipt from a counter of its own and answers the same sale again under the
// same request id. A country that is not ready is a Demo choice: [ready] false answers the server's `unavailable`.
//
// #4184 -- the readiness is the server's registry for the case the Demo's owners declared (no fiscal register
// obligation): France, Germany and Spain are supported with the specification each row rests on, Italy is
// unavailable, and a country the registry does not name has no operation at all. A sale freezes its version-1
// document, read back through the same versioned reader as the server's.
//
// #4718 -- one library in small parts: till/demo_till_rules.dart (the pure rules: the registry, prices, amounts),
// till/demo_till_store.dart (the state), and one part per concern, each an extension of this facade: the sale
// (demo_till_sale.dart), the correction (demo_till_correction.dart), the tenders and the drawer
// (demo_till_tenders.dart), the catalogue's passes (demo_till_passes.dart) and the seeded book (demo_till_seed.dart).
// DemoTill keeps the ports' API and delegates.
import 'package:deskilo/features/money/domain/counter_book.dart';
import 'package:deskilo/features/money/domain/counter_receipt_document.dart';
import 'package:deskilo/features/money/domain/counter_till.dart';
import 'package:deskilo/features/money/domain/till_offline.dart';
import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import '../../codes/dk_code.dart';
import '../../jurisdiction/installed_invoice_mentions.dart';
import 'demo_money.dart' show demoCarnetTenItem, demoDayPackItem, demoStudioPassTenId, demoStudioPassTrialId;
import 'demo_promotions.dart';
import 'demo_stock_registry.dart';
import 'demo_till_drawer.dart';
import 'demo_till_lots.dart';
import 'demo_till_parts.dart';
import 'demo_tse_signer.dart';
import 'money/demo_use_catalogue.dart' show DemoUseCatalogue;

part 'till/demo_till_correction.dart';
part 'till/demo_till_passes.dart';
part 'till/demo_till_rules.dart';
part 'till/demo_till_sale.dart';
part 'till/demo_till_seed.dart';
part 'till/demo_till_store.dart';
part 'till/demo_till_tenders.dart';

/// The server's refusal: its SQLSTATE as the code, its words as the message.
PostgrestException _refused(String code, String message, {String? reason, int? max}) =>
    demoTillRefused(code, message, reason: reason, max: max);

class DemoTill with DemoApprovals implements TillPort, TillOfflinePort, CounterBookPort, TillCopyPort, TillLotsSource {
  DemoTill({required this.country, required this.currency, required this.vatPercent, this.ready = true,
    this.minorDigits = 2, this.drawer, this.clock, this.pricing = const DemoTillPricing(), this.tse, this.passes});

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

  final _s = _DemoTillStore();

  /// The traced lines sold so far, oldest first: what the trace finds from a track ID (#4436).
  List<DemoSoldLine> get soldLines => List.unmodifiable(_s.soldLines);

  /// #4373 -- the Demo's connection: while it is down every call to the server gets no answer at all, as when the line
  /// is lost.
  bool connected = true;

  void _line() {
    if (!connected) throw StateError('no connection');
  }

  bool get _supported => ready && (_rowFor(country)?.supported ?? false);
  int _tax(int gross) => _taxOf(gross, vatPercent);

  @override
  Future<TillReadiness> readiness(String workspaceId) async {
    _line();
    return _readinessOf(country, ready: ready);
  }

  // ── the sale (till/demo_till_sale.dart) ──

  @override
  Future<TillDraft> draft(String workspaceId, {required String requestId, required List<TillLine> lines,
      String? receiptId, int? expectedRevision, TillDraftHeader header = const TillDraftHeader()}) =>
      _draft(workspaceId, requestId: requestId, lines: lines, receiptId: receiptId, expectedRevision: expectedRevision,
          header: header);

  @override
  Future<TillSold> finalize(String workspaceId, {required String requestId, required String receiptId,
      required int expectedRevision, required List<TillTender> tenders}) =>
      _finalize(workspaceId, requestId: requestId, receiptId: receiptId, expectedRevision: expectedRevision,
          tenders: tenders);

  /// #4369 -- one piece of [itemId] sold for cash, drafted and finalized as a cashier does; the receipt's id.
  Future<String> sellForCash(String workspaceId, String id, {required String itemId, required String name}) =>
      _sellForCash(workspaceId, id, itemId: itemId, name: name);

  @override
  Future<int> copy(String workspaceId, {required String requestId, required String receiptId}) =>
      _copy(workspaceId, requestId: requestId, receiptId: receiptId);

  @override
  Future<CounterReceiptDocument> receipt(String workspaceId, String receiptId) => _receipt(workspaceId, receiptId);

  @override
  Future<CounterBookReceipt?> openDraft(String workspaceId) => _openDraft(workspaceId);

  @override
  Future<CounterBook> book(String workspaceId) => _readBook(workspaceId);

  // ── the correction (till/demo_till_correction.dart) ──

  @override
  Future<String> correct(String workspaceId, {required String requestId, required String originalId,
      required List<CounterBookQuantity> lines, required String reason}) =>
      _correct(workspaceId, requestId: requestId, originalId: originalId, lines: lines, reason: reason);

  /// #4611 -- the whole of the sale [receiptId] taken back, as the cashier corrects it.
  Future<String> takeBackWhole(String workspaceId, String id, String receiptId, {required String reason}) =>
      _takeBackWhole(workspaceId, id, receiptId, reason: reason);

  @override
  Future<void> refund(String workspaceId, {required String requestId, required String correctionId,
      required List<CounterRefundPart> parts}) =>
      _refund(workspaceId, requestId: requestId, correctionId: correctionId, parts: parts);

  @override
  Future<void> returnGoods(String workspaceId, {required String requestId, required String correctionId,
      required List<CounterBookQuantity> lines}) =>
      _returnGoods(workspaceId, requestId: requestId, correctionId: correctionId, lines: lines);

  // ── the tenders and the drawer (till/demo_till_tenders.dart) ──

  @override
  Future<TillCardAsked> requestCard(String workspaceId, {required String requestId, required String receiptId,
      required int amountMinor}) =>
      _requestCard(workspaceId, requestId: requestId, receiptId: receiptId, amountMinor: amountMinor);

  @override
  Future<({String state, String? reconciliation})> resolveCard(String workspaceId, {required String requestId,
      required String tenderId, required String outcome, String providerRef = ''}) =>
      _resolveCard(workspaceId, requestId: requestId, tenderId: tenderId, outcome: outcome, providerRef: providerRef);

  @override
  Future<void> resolveTender(String workspaceId, {required String requestId, required String tenderId,
      required String outcome, required String providerRef}) =>
      _resolveCard(workspaceId, requestId: requestId, tenderId: tenderId, outcome: outcome, providerRef: providerRef);

  @override
  Future<void> reconcileTender(String workspaceId, {required String requestId, required String tenderId}) =>
      _reconcileTender(workspaceId, requestId: requestId, tenderId: tenderId);

  @override
  Future<String> complete(String workspaceId, {required String requestId, required String receiptId,
      required int expectedRevision, required List<String> tenderIds}) =>
      _complete(workspaceId, requestId: requestId, receiptId: receiptId, expectedRevision: expectedRevision,
          tenderIds: tenderIds);

  @override
  Future<OfflineSyncAnswer> sync(String workspaceId, {required String sessionId, required DateTime offlineSince,
      required List<OfflineSale> sales, required int minorDigits}) =>
      _sync(workspaceId, sessionId: sessionId, offlineSince: offlineSince, sales: sales, minorDigits: minorDigits);

  @override
  Future<OfflineList> list(String workspaceId, {required String sessionId}) => _list(workspaceId, sessionId: sessionId);

  // ── the seeded book (till/demo_till_seed.dart) ──

  /// #4367 -- a sale finalized on [tillId] at [at], in the book and the drawer's session (demo_till_saturday): paid in
  /// cash, or (#4576, [card]) by a card whose answer was lost and then read back from the terminal's journal.
  void seedSale(String id, String tillId, DateTime at, List<DemoSeededLine> sold, {bool card = false}) =>
      _seedSale(id, tillId, at, sold, card: card);

  /// Opens the book with one cash sale and one sale whose card answer was lost.
  void seed() => _seed();

  /// #4372 -- the shop's tagged pieces at the counter: two gift baskets sold by their tags, one taken back.
  void seedGiftBaskets() => _seedGiftBaskets();
}
