// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4171 (B) -- putting a delivery away into stock, on the order's own pane: for each delivered line that is a stock item,
// how much goes into which place (as which variant, in which lot, with which expiry), and what the goods cost: not known,
// a total entered (#5227: an amount of the valuation currency, never minor units), or the order price asserted on purpose.
// A line that is not a stock item is named, not dropped. The same form serves "put away what remains" and "also put away"
// while recording a delivery; the server decides, and its refusal is said in the sheet.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show ExactQuantity, isoDay;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/backend/write_may_be_saved.dart';
import '../../../core/format/decimal_input.dart';
import '../../../core/i18n/app_format.dart';
import '../../../core/ids/request_id.dart';
import '../../../core/trace/guarded.dart';
import '../../../core/ui/form_kit.dart';
import '../../../l10n/app_localizations.dart';
import '../../money/domain/purchase_order.dart';
import '../domain/item_group_params.dart';
import '../domain/put_away_progress.dart';
import '../domain/stock_code_resolver.dart';
import '../domain/stock_page.dart';
import '../domain/stock_receiving.dart';
import '../domain/stock_refusal.dart';
import '../domain/stock_scan_session.dart';
import '../providers/stock_providers.dart';
import 'put_away_context.dart';
import 'put_away_line.dart';
import 'put_away_tags.dart';
import 'stock_config_text.dart';
import 'stock_quantity_field.dart';
import 'stock_scan_feed.dart';

export 'put_away_context.dart' show PutAwayContext, PutAwayServices, loadPutAwayContext;

/// The put-away of the lines of one delivery: its fields and what it sends.
class PutAwayDraft {
  /// [followsDelivery]: the quantities start empty, meaning everything the
  /// delivery being recorded brings of the line.
  PutAwayDraft(this.context, this.order, this.lines, {required this.format, this.followsDelivery = false})
    : parts = [
        for (final l in lines)
          if (context.items.containsKey(l.lineNo) && l.remaining > ExactQuantity.zero)
            // a line tagged piece by piece counts what was read: it starts at none
            PutAwayLine(l, followsDelivery ? '' : (context.perUnit.contains(l.lineNo) ? '0' : format.quantity(l.remaining, grouped: false)),
              // the order's price is a cost only in the business's own currency; in another one nobody has said the rate
              cost: order.currency == context.currency ? PutAwayCostChoice.order : PutAwayCostChoice.unknown),
      ] {
    for (final p in parts) {
      p.variant = _receivedAs(p.line.lineNo);
    }
    also = followsDelivery && parts.isNotEmpty && context.places.isNotEmpty;
    asksPlace = parts.any((p) => placeOf(p) == null);
    opened = {for (final p in parts) if (_asksMore(p)) p.line.lineNo};
  }

  /// Line [lineNo] of the order; null where the order has none with that number.
  PurchaseOrderLine? _ordered(int lineNo) => order.lines.where((l) => l.lineNo == lineNo).firstOrNull;

  /// What the ordered variant of line [lineNo] is called; empty where the order leaves it open.
  String orderedVariant(int lineNo) => _ordered(lineNo)?.variant ?? '';

  /// The variant line [lineNo] starts with: the ordered one; null where the order leaves it open or it is out of use, because goods
  /// are received as a variant in use. Then the person is asked.
  String? _receivedAs(int lineNo) =>
      context.variants[lineNo]?.where((v) => v.id == _ordered(lineNo)?.variantId).firstOrNull?.id;

  /// The place chosen for the whole delivery; null: each line goes where it belongs.
  String? _chosenPlace;

  /// Whether a line had no place of its own when the form opened, so the person is asked for one at once.
  late final bool asksPlace;

  /// The lines, by number, whose place, lot and cost stand open.
  late final Set<int> opened;

  /// Whether [p] cannot be put away without an entry of the person: a lot, an expiry, a variant or its tags.
  bool _asksMore(PutAwayLine p) {
    final n = p.line.lineNo;
    final tracking = ItemTracking.of(context.items[n]?.tracking);
    return tracking.asksLot || tracking.asksExpiry || context.perUnit.contains(n) || (context.variants[n]?.isNotEmpty ?? false);
  }

  /// Where [p] goes: the place chosen for it, the one chosen for the delivery, else where the goods belong; null: nobody
  /// has said it.
  String? placeOf(PutAwayLine p) => p.place ?? _chosenPlace ?? context.homes.of(p.line.lineNo, p.variant);

  /// The place every line goes to; null when they differ or one has none.
  String? get sharedPlace {
    final places = {for (final p in parts) placeOf(p)};
    return places.length == 1 ? places.single : null;
  }

  /// Sends every line to the place [id], also the ones that had another.
  void choosePlace(String? id) {
    _chosenPlace = id;
    for (final p in parts) {
      p.place = null;
    }
  }

  /// Whether the delivery of [delivered] brings something that is put away with it.
  bool takes(Map<int, ExactQuantity> delivered) =>
      also && parts.any((p) => (_quantityOf(p, delivered) ?? ExactQuantity.zero) > ExactQuantity.zero);

  final PutAwayContext context;

  /// The member's format: what a line's quantity is prefilled in.
  final AppFormat format;
  final PurchaseOrder order;
  final bool followsDelivery;
  final List<DeliveredLineProgress> lines;
  final List<PutAwayLine> parts;

  /// One per form: a retry of the same put-away answers once.
  final String requestId = newRequestId();

  /// The last answer was lost or could not be read: the put-away may be saved, and the form offers to check.
  bool mayBeSaved = false;

  /// What the failure [e] of this put-away says; the form offers the check while it may be saved all the same.
  String problemOf(AppLocalizations l10n, Object e) {
    mayBeSaved = writeMayBeSaved(e);
    return putAwayProblem(l10n, e);
  }

  bool get isEmpty => parts.isEmpty;

  /// Whether the goods of the delivery being recorded are put into stock with it.
  late bool also;

  /// The put-away may not exceed what the delivery being recorded brings.
  FieldErrors _overDelivered(AppLocalizations l10n, Map<int, ExactQuantity> delivered) => {
    for (final p in parts)
      if (p.unit == null && (_quantityOf(p, delivered) ?? ExactQuantity.zero) > (delivered[p.line.lineNo] ?? ExactQuantity.zero))
        'putaway-${p.line.lineNo}-qty': stockRefusalText(l10n, StockRefusal.overAllocated),
  };

  /// A line tagged piece by piece needs exactly one tag per piece it puts away.
  FieldErrors _tagErrors(AppLocalizations l10n, Map<int, ExactQuantity>? delivered) => {
    for (final p in parts)
      if (neededTags(p, delivered) case final needed? when needed != p.tags.codes.length)
        'putaway-${p.line.lineNo}-tags': l10n.stockPutAwayTagsMissing(needed, p.tags.codes.length),
  };

  /// How many tags the part's quantity needs; null for a line not tagged piece by piece, or a quantity that is no
  /// whole number of pieces (the quantity's own check says so).
  int? neededTags(PutAwayLine p, Map<int, ExactQuantity>? delivered) {
    if (!context.perUnit.contains(p.line.lineNo)) return null;
    final q = _quantityOf(p, delivered);
    if (q == null || q.isNegative) return null;
    return piecesOf(context.items[p.line.lineNo]!, p.line.unit, q);
  }

  void readTag(PutAwayLine p, String raw, AppLocalizations l10n) {
    final cap = followsDelivery ? null : piecesOf(context.items[p.line.lineNo]!, p.line.unit, p.line.remaining);
    if (p.tags.read(raw, l10n, readElsewhere: (c) => parts.any((x) => x.tags.codes.contains(c)), cap: cap)) _followTags(p);
    onChanged?.call();
  }

  void dropTag(PutAwayLine p, String code) {
    p.tags.drop(code);
    _followTags(p);
    onChanged?.call();
  }

  /// A line counted in the item's own unit takes the number of tags read as its quantity.
  void _followTags(PutAwayLine p) {
    if (countsInPieces(context.items[p.line.lineNo]!, p.line.unit)) p.qty.text = '${p.tags.codes.length}';
  }

  void dispose() {
    scanner?.dispose();
    for (final p in parts) {
      p.dispose();
    }
  }

  /// The scanner of this sheet (#4359), when the business uses one.
  StockScanFeed? scanner;
  VoidCallback? onChanged;

  /// Records the put-away; scans wait while it is in flight. Null when done, else what to say.
  Future<String?> submit(AppLocalizations l10n, PutAwayServices services, {required String workspaceId, required String receiptId}) async {
    scanner?.pause();
    try {
      return await guardSave(
        domain: 'stock',
        message: 'a put-away was not recorded',
        requestId: requestId,
        action: () => services.commands.putAway(workspaceId, receiptId, toAllocations(), requestId),
        problem: (e) => problemOf(l10n, e),
      );
    } finally {
      scanner?.resume();
    }
  }

  /// Starts listening to a scanner when the business uses one (#4359).
  void listen(ProviderContainer container, {required String workspaceId, required List<StockPlace> places}) {
    if (!container.read(stockScanningProvider)) return;
    scanner = StockScanFeed(
      resolver: LazyStockCodeResolver(() => container.read(stockCodeResolverProvider)),
      workspaceId: workspaceId,
      session: StockScanSession(addsOne: container.read(stockScanAddsOneProvider)),
      onResult: scanned,
      placeAllowed: (p) => places.any((x) => x.id == p.id),
      itemAllowed: carries,
    );
  }

  /// Whether a scanned item is on this delivery.
  bool carries(ScannedItem item) => parts.any((p) => context.items[p.line.lineNo]?.itemId == item.id);

  /// What a scan did: a place becomes the place of the lines not counted yet, an item counts its line (the
  /// first scan replaces the quantity the form started with) and puts it into the current place, a lot label
  /// sets the lot.
  void scanned(ScanResult result) {
    final place = result.place;
    final line = result.line;
    if (result.outcome == ScanOutcome.place && place != null) {
      for (final p in parts) {
        if (!p.scanned) p.place = place.id;
      }
    } else if (result.outcome == ScanOutcome.line && line != null) {
      final part = parts.where((p) => context.items[p.line.lineNo]?.itemId == line.itemId).firstOrNull;
      if (part != null) _countOn(part, line, asksQuantity: result.asksQuantity);
    }
    onChanged?.call();
  }

  /// A scanned item counts on its line: the first scan replaces the quantity the form started with, the current
  /// place is its place, and a lot label or a GS1 lot and expiry set what the item tracks.
  void _countOn(PutAwayLine part, ScanLine line, {required bool asksQuantity}) {
    part.scanned = true;
    // A quantity with no six-decimal value (a third of a box) is asked of the person, as a scan that asks does.
    final text = line.quantityText;
    if (asksQuantity || text == null) {
      part.focus.requestFocus();
    } else {
      part.qty.text = text;
    }
    final current = scanner?.session.current;
    if (current != null) part.place = current.id;
    final tracking = ItemTracking.of(context.items[part.line.lineNo]?.tracking);
    final lot = line.lotCode;
    if (tracking.asksLot && lot != null && lot.isNotEmpty) part.lot.text = lot;
    final expiry = tracking.asksExpiry && line.expiresOn != null ? DateTime.tryParse(line.expiresOn!) : null;
    if (expiry != null) part.expiry = (date: expiry, problem: null);
  }

  /// The quantity of a part: what was typed, or (empty, while recording a
  /// delivery) everything that delivery brings of the line.
  ExactQuantity? _quantityOf(PutAwayLine p, Map<int, ExactQuantity>? delivered) {
    final typed = p.qty.text.trim();
    return typed.isEmpty && followsDelivery ? (delivered?[p.line.lineNo] ?? ExactQuantity.zero) : _typed(typed);
  }

  /// A typed quantity, read exactly in the member's own format (the format the remaining quantity is shown in).
  ExactQuantity? _typed(String text) => stockQuantityOrNull(text, locale: format.locale);

  /// #5227 -- the total typed, an amount of the valuation currency in the member's format: minor units here, once.
  AmountRead _total(PutAwayLine p) => format.readAmount(p.total.text, currency: context.currency, allowNegative: false);

  /// [delivered]: the delivery being recorded, by line number.
  List<PutAwayAllocation> toAllocations({Map<int, ExactQuantity>? delivered}) => [
    for (final p in parts)
      if (_quantityOf(p, delivered) case final q? when q > ExactQuantity.zero)
        PutAwayAllocation(
          lineNo: p.line.lineNo,
          quantity: q.text,
          unit: p.unit,
          locationId: placeOf(p) ?? '',
          variantId: p.variant,
          lotCode: p.lot.text.trim().isEmpty ? null : p.lot.text.trim(),
          expiresOn: p.expiry.date == null ? null : isoDay(p.expiry.date!),
          tags: context.perUnit.contains(p.line.lineNo) ? List.unmodifiable(p.tags.codes) : const [],
          cost: switch (p.cost) {
            PutAwayCostChoice.entered => PutAwayCost.known(totalMinor: _total(p).minor ?? -1),
            PutAwayCostChoice.order => PutAwayCost.orderPrice(
              sourceRate: order.currency != context.currency && p.rate.text.trim().isNotEmpty
                ? decimalTextFromInput(p.rate.text, grouping: false) ?? p.rate.text.trim()
                : null,
            ),
            PutAwayCostChoice.unknown => const PutAwayCost.unknown(),
          },
        ),
  ];

  /// What keeps the put-away from being recorded; [delivered]: what the delivery being recorded with it brings.
  FieldErrors validate(AppLocalizations l10n, {Map<int, ExactQuantity>? delivered}) => {
    for (final p in parts) ..._lineErrors(l10n, p, delivered),
    if (delivered != null) ..._overDelivered(l10n, delivered),
    ..._tagErrors(l10n, delivered),
  };

  /// What is wrong with the total, the quantity and the place of [p].
  FieldErrors _lineErrors(AppLocalizations l10n, PutAwayLine p, Map<int, ExactQuantity>? delivered) {
    final n = p.line.lineNo;
    final q = _quantityOf(p, delivered);
    final unread = q == null || q.isNegative;
    // a delivery that brings nothing of the line puts nothing of it away: neither its cost nor its place is asked
    if (delivered != null && q == ExactQuantity.zero) return const {};
    final total = p.cost == PutAwayCostChoice.entered ? _total(p) : null;
    return {
      if (total case (minor: null, :final problem))
        'putaway-$n-total': problem == null ? l10n.amountFieldRequired : amountInputProblemText(l10n, problem, currency: context.currency),
      if (unread || (p.unit == null && q > p.line.remaining))
        'putaway-$n-qty': stockRefusalText(l10n, unread ? StockRefusal.quantityInvalid : StockRefusal.overAllocated),
      if (placeOf(p) == null && !unread && q > ExactQuantity.zero)
        asksPlace && (followsDelivery || parts.length > 1) && context.places.length != 1 ? 'putaway-place' : 'putaway-$n-place': l10n.stockRequiredPlace,
    };
  }
}
