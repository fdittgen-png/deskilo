// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:deskilo/features/money/domain/previewed_document.dart';
import 'package:deskilo/features/money/domain/standalone_invoice.dart';
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import '../../../codes/dk_code.dart';
import '../../demo_workspace_context.dart' show demoTaxReference;
import '../demo_money.dart';
import '../workspace_repository.dart';
import 'demo_document_language.dart';
import 'demo_frozen_terms.dart';

/// #4165 -- the standalone invoice commands in the demo, answered from one
/// space's in-memory money store as the server answers them (0820): exact
/// decimals, the rate of the business's own VAT rates, half away from zero
/// per line in the currency's minor unit, a revision that guards a stale edit,
/// and an issue that replays under its request id. #4433 -- a goods line sells
/// an item of the business's goods ledger ([goods]): the preview names a line
/// the main store cannot serve, and the issue moves the goods out.
class DemoStandaloneInvoiceCommands implements StandaloneInvoiceCommands {
  DemoStandaloneInvoiceCommands(this._m);

  final DemoMoney _m;

  /// The goods ledger the invoices sell from; none refuses a goods line as the server does with the ledger off.
  DemoInvoiceGoods? goods;

  /// #4561 -- goods leave on deliveries of their own (goodsDelivery on): the issue takes nothing out of the store.
  bool Function() goodsOnDelivery = _never;
  static bool _never() => false;

  /// #4561 -- what the deliveries of an invoice took out of a line, when goods leave on deliveries: a credit gives back
  /// no more than that, as the server bounds it.
  ExactQuantity Function(String invoiceId, String lineId)? deliveredOf;

  /// The invoices issued with their goods on deliveries: only theirs are bounded by what was delivered.
  final Set<String> _onDelivery = {};
  final Map<String, ({StandaloneDraft draft, int revision, String? invoiceId})>
  _drafts = {};
  var _next = 1;

  /// The business's currency, as the demo's invoices are issued in.
  String currency = 'EUR';

  /// #4566 -- the business that issues: what a document's frozen language is read from (null: none is frozen).
  FakeWorkspaceRepository? business;
  DemoNamedTerms? namedTerms; // #4715: a draft's named profile, frozen before the invoice takes its number

  /// The language and format locale 0753 freezes on a document [workspaceId] issues to [memberId] now.
  ({String language, String formatLocale})? _frozenLocale(String workspaceId, String memberId) => switch (business) {
    final b? => demoFrozenDocumentLocale(b, demoTaxReference(),
        workspaceId: workspaceId, memberId: memberId, day: _m.clock()),
    null => null,
  };

  PostgrestException _refused(String detail) => PostgrestException(
    message: 'invoice_essentials_missing',
    code: DkCode.dki01,
    details: detail,
  );

  @override
  Future<StandaloneSaved> saveDraft({
    required String workspaceId,
    required StandaloneDraft draft,
  }) async {
    final id = draft.draftId ?? 'demo-draft-${_next++}';
    final old = _drafts[id];
    if (draft.draftId != null) {
      if (old == null) throw _refused('draft_unknown');
      if (old.invoiceId != null) throw _refused('draft_closed');
      if (old.revision != draft.revision) throw _refused('draft_stale');
    }
    final lines = [
      for (final (i, l) in draft.lines.indexed)
        if (l.lineId != null) l else l.withLineId('demo-line-$id-$i'),
    ];
    final revision = (old?.revision ?? 0) + 1;
    _drafts[id] = (
      draft: StandaloneDraft(
        draftId: id,
        revision: revision,
        subjectMemberId: draft.subjectMemberId,
        serviceDate: draft.serviceDate,
        dueOn: draft.dueOn,
        buyerReference: draft.buyerReference,
        purchaseOrder: draft.purchaseOrder,
        lines: lines,
        terms: draft.terms,
      ),
      revision: revision,
      invoiceId: null,
    );
    return StandaloneSaved(draftId: id, revision: revision, lines: lines);
  }

  /// The frozen line, or the facts it lacks.
  ({Map<String, Object?>? line, List<String> missing}) _line(
    int n,
    StandaloneLine l,
    double percent,
  ) {
    final missing = <String>[];
    final qty = parseCommercialDecimal(l.quantity);
    final price = parseCommercialDecimal(l.unitPrice, positive: false);
    final base = parseCommercialDecimal(l.baseQuantity);
    if (l.description.isEmpty) missing.add('line_${n}_description');
    if (qty.value == null) missing.add('line_${n}_quantity');
    if (price.value == null) missing.add('line_${n}_unit_price');
    if (base.value == null) missing.add('line_${n}_base_quantity');
    final sells = l.supply == 'goods';
    if (sells && goods == null) {
      missing.add('line_${n}_goods_off');
    } else if (sells && (l.itemId == null || !goods!.sells(l.itemId!))) {
      missing.add('line_${n}_item');
    } else if (sells && qty.value != null && goods!.inInventoryUnit(l.itemId!, l.unitCode, ExactQuantity.parse(l.quantity)) == null) {
      // a unit the item has no defined conversion from (0942: `unit`), never read as one
      missing.add('line_${n}_unit');
    } else if (!sells && l.supply != 'general' && l.supply != 'property') {
      missing.add('line_${n}_supply');
    }
    if (missing.isNotEmpty) return (line: null, missing: missing);
    final exp = Currencies.minorDigits(currency);
    // quantity x price / base, in minor units, half away from zero
    final q = qty.value!.value;
    final pr = price.value!.value;
    final b = base.value!.value;
    final num = q.units * pr.units * BigInt.from(10).pow(exp) * b.denominator;
    final den = q.denominator * pr.denominator * b.units;
    final rounded = (num * BigInt.two + den) ~/ (den * BigInt.two);
    final amount = rounded.toInt();
    final net = l.grossPrice
        ? (amount * 100.0 / (100 + percent)).round()
        : amount;
    final gross = l.grossPrice ? amount : amount + (net * percent / 100).round();
    final tax = gross - net;
    return (
      missing: const [],
      line: {
        'kind': sells ? 'goods' : 'service',
        'label': l.description,
        'quantity': 1,
        'amount_cents': gross,
        'vat_percent': percent,
        'vat_category': 'S',
        'supply': l.supply,
        if (sells) 'stock': {'item_id': l.itemId},
        'commercial': {
          'version': 1,
          'line_id': l.lineId,
          if (l.serviceId != null) 'service_id': l.serviceId,
          'quantity': qty.value!.text,
          'unit': {'code': l.unitCode, 'un_ece_code': l.unEceCode, 'label': l.unitLabel},
          'unit_price': {
            'amount': price.value!.text,
            'currency': currency,
            'basis': l.grossPrice ? 'gross' : 'net',
            'base_quantity': base.value!.text,
          },
          'supply': l.supply,
          'tax_facts': <String, Object?>{},
          'amounts': {
            'currency': currency,
            'net_minor': '$net',
            'tax_minor': '$tax',
            'gross_minor': '$gross',
            'rule': 'half_up_per_line',
          },
        },
      },
    );
  }

  ({Map<String, Object?>? preview, List<String> missing}) _build(String draftId) {
    final d = _drafts[draftId]!.draft;
    final missing = <String>[];
    if (d.lines.isEmpty) missing.add('lines');
    if (d.dueOn.isBefore(DateTime(_m.clock().year, _m.clock().month, _m.clock().day))) {
      missing.add('due_on_before_issue');
    }
    final lines = <Map<String, Object?>>[];
    for (final (i, l) in d.lines.indexed) {
      final rate = _m.vatRates.where((r) => r.id == l.vatRateId).firstOrNull;
      final built = _line(i + 1, l, rate?.percent ?? _m.defaultVatPercent);
      missing.addAll(built.missing);
      if (built.line != null) lines.add(built.line!);
    }
    final sold = missing.isEmpty && !goodsOnDelivery() ? _sold(d.lines) : const <_Sold>[];
    if (sold.isNotEmpty) {
      final short = goods!.shortLine([for (final s in sold) (itemId: s.itemId, quantity: s.quantity)]);
      if (short != null) missing.add('line_${sold[short].n}_stock_not_enough');
    }
    if (missing.isNotEmpty) return (preview: null, missing: missing);
    final byRate = <double, List<int>>{};
    for (final l in lines) {
      final a = (l['commercial']! as Map)['amounts']! as Map;
      final s = byRate.putIfAbsent((l['vat_percent']! as num).toDouble(), () => [0, 0]);
      s[0] += int.parse(a['net_minor']! as String);
      s[1] += int.parse(a['gross_minor']! as String);
    }
    return (
      missing: const [],
      preview: {
        'lines': lines,
        'vat_totals': [
          for (final e in byRate.entries)
            {
              'percent': e.key,
              'category': 'S',
              'net_cents': e.value[0],
              'gross_cents': e.value[1],
              'vat_cents': e.value[1] - e.value[0],
            },
        ],
        'total_cents': lines.fold<int>(0, (s, l) => s + (l['amount_cents']! as int)),
        'currency': currency,
      },
    );
  }

  @override
  Future<PreviewedDocument> preview({
    required String workspaceId,
    required String draftId,
    required int revision,
  }) async {
    final d = _drafts[draftId];
    if (d == null) return const PreviewedDocument(missing: ['draft_unknown']);
    if (d.revision != revision) return const PreviewedDocument(missing: ['draft_stale']);
    final built = _build(draftId);
    return PreviewedDocument.fromJson({
      'missing': built.missing,
      'preview': built.preview,
    });
  }

  @override
  Future<StandaloneIssued> issue({
    required String workspaceId,
    required String draftId,
    required int revision,
    required String requestId,
  }) async {
    final key = '$workspaceId|$requestId';
    final known = _m.invoiceReceipts[key];
    if (known != null) {
      final number = _m.invoices.firstWhere((i) => i.id == known).number;
      return StandaloneIssued(invoiceId: known, number: number, replayed: true);
    }
    final d = _drafts[draftId];
    if (d == null) throw _refused('draft_unknown');
    if (d.revision != revision) throw _refused('draft_stale');
    if (d.invoiceId != null) throw _refused('draft_closed');
    final named = d.draft.terms?.profileId; // #4715: wait only for a named profile (`goods` is shared)
    final frozen = named == null ? null : await demoFrozenTerms(business, workspaceId, named, namedTerms);
    final built = _build(draftId);
    if (built.missing.isNotEmpty) throw _refused(built.missing.join(','));
    final p = built.preview!;
    final series = demoSeriesOf(_m, 'invoice');
    final counter = series.nextValue;
    final number = series.format(counter, _m.clock());
    final buyer = _m.invoiceQueries.buyers.of?.call(d.draft.subjectMemberId) ??
        (name: d.draft.subjectMemberId, address: '');
    final id = 'inv-${_m.nextInvoiceNumber}';
    final invoiceLines = [for (final l in p['lines']! as List) invoiceLineFromSnapshot(l as Map)];
    final locale = _frozenLocale(workspaceId, d.draft.subjectMemberId);
    // #4433, #4436 -- the goods leave the store, and what each line took is frozen with the invoice
    if (goodsOnDelivery()) _onDelivery.add(id);
    final sold = _onDelivery.contains(id) ? const <_Sold>[] : _sold(d.draft.lines);
    final took = sold.isEmpty ? const <int, List<LineTrack>>{} : await goods!.sellOnInvoice(id, sold);
    _m.invoices.insert(
      0,
      Invoice(
        id: id,
        workspaceId: workspaceId,
        memberId: d.draft.subjectMemberId,
        number: number,
        issuedAt: _m.clock(),
        title: d.draft.serviceDay,
        lines: invoiceLines,
        lineTracks: {
          for (final MapEntry(:key, :value) in took.entries)
            if (invoiceLines[key - 1].commercialLineId case final lineId? when value.isNotEmpty) lineId: value,
        },
        totalCents: p['total_cents']! as int,
        currency: currency,
        memberName: buyer.name,
        memberAddress: buyer.address,
        workspaceName: 'Test Space',
        workspaceAddress: '2 Place du Marché, 34120 Pézenas',
        issuerName: 'Flo',
        signature: 'f' * 64,
        keepsOriginal: true,
        source: 'standalone',
        // what the server freezes at issue: the breakdown per rate and the due date (invoice_maturities, document_term)
        vatTotals: _vatTotalsOf(invoiceLines),
        dueOn: d.draft.dueOn,
        maturityBasis: 'document_term',
        legalSnapshot: frozen,
        documentLanguage: locale?.language,
        formatLocale: locale?.formatLocale,
      ),
    );
    _m.nextInvoiceNumber =
        (counter > _m.nextInvoiceNumber ? counter : _m.nextInvoiceNumber) + 1;
    if (series.stored) {
      _m.numberSequences['invoice'] = series.copyWith(nextValue: counter + 1);
    }
    _drafts[draftId] = (draft: d.draft, revision: d.revision, invoiceId: id);
    _m.invoiceReceipts[key] = id;
    return StandaloneIssued(invoiceId: id, number: number, replayed: false);
  }

  @override
  Future<StandaloneIssued> issueCreditNote({
    required String workspaceId,
    required String invoiceId,
    required String requestId,
    required List<({String lineId, String quantity})> lines,
  }) async {
    final key = '$workspaceId|$requestId';
    if (_m.invoiceReceipts[key] case final known?) {
      final number = _m.invoices.firstWhere((i) => i.id == known).number;
      return StandaloneIssued(invoiceId: known, number: number, replayed: true);
    }
    final invoice = _m.invoices.where((i) => i.id == invoiceId && i.workspaceId == workspaceId).firstOrNull;
    if (invoice == null || invoice.source != 'standalone' || invoice.totalCents <= 0 || invoice.creditOfInvoiceId != null) {
      throw _refused('not_creditable');
    }
    if (invoice.isVoided) {
      throw const PostgrestException(message: 'invoice already voided', code: DkCode.dki03, details: '{"reason": "voided"}');
    }
    final left = {for (final c in creditableLines(invoice, _m.invoices)) c.lineId: c};
    final credited = <InvoiceLine>[];
    final missing = <String>[];
    for (final (i, l) in lines.indexed) {
      final line = left[l.lineId];
      final problem = line == null ? 'unknown' : _creditProblem(line, l.quantity);
      if (problem != null) {
        missing.add('line_${i + 1}_$problem');
      } else {
        credited.add(_creditLine(line!, ExactQuantity.parse(l.quantity), requestId));
      }
    }
    if (lines.isEmpty) missing.add('lines');
    if (missing.isNotEmpty) throw _refused(missing.join(','));
    final series = demoSeriesOf(_m, 'credit_note');
    final counter = series.nextValue;
    final id = 'inv-${_m.nextInvoiceNumber++}';
    final total = credited.fold<int>(0, (s, l) => s + l.amountCents);
    final credit = _frozenLocale(workspaceId, invoice.memberId);
    _m.invoices.insert(0, invoice.copyWith(
      id: id,
      number: series.format(counter, _m.clock()),
      issuedAt: _m.clock(),
      lines: credited,
      lineTracks: const {},
      totalCents: total,
      // 1043: the sum of the credit's lines per rate and category, due the day it is issued
      vatTotals: _vatTotalsOf(credited),
      dueOn: DateTime(_m.clock().year, _m.clock().month, _m.clock().day),
      maturityBasis: 'document_term',
      // 0753: the credit note is a new insert, written in the language its business has today
      documentLanguage: credit?.language,
      formatLocale: credit?.formatLocale,
      creditOfInvoiceId: invoiceId,
      settledByInvoiceId: null,
    ));
    _m.numberSequences['credit_note'] = series.copyWith(nextValue: counter + 1);
    await _returnGoods(id, invoiceId, credited);
    _m.invoiceReceipts[key] = id;
    return StandaloneIssued(invoiceId: id, number: _m.invoices.first.number, replayed: false);
  }

  /// What a requested quantity lacks for [line]: `quantity` (not a positive decimal), `quantity_over`, or null.
  String? _creditProblem(CreditableLine line, String quantity) => switch (creditQuantityProblem(line, quantity)) {
    CreditQuantityProblem.overLeft => 'quantity_over',
    null when quantity.trim().isNotEmpty => null,
    _ => 'quantity',
  };

  /// The credit line: the invoice line at [quantity], negated; the last of a line takes exactly what is left of it.
  InvoiceLine _creditLine(CreditableLine line, ExactQuantity quantity, String requestId) {
    final c = line.line.commercial! as CommercialLineV1;
    final whole = ExactQuantity.parse(c.quantity.text);
    final gross = quantity == line.left
        ? c.amounts.grossMinor - _creditedGross(line, whole)
        : (c.amounts.grossMinor * quantity.micro.toInt() / whole.micro.toInt()).round();
    final net = (gross * c.amounts.netMinor / (c.amounts.grossMinor == 0 ? 1 : c.amounts.grossMinor)).round();
    return line.line.copyWith(
      amountCents: -gross,
      commercial: CommercialLineV1(
        lineId: 'demo-credit-$requestId-${c.lineId}',
        creditsLineId: c.lineId,
        quantity: parseCommercialDecimal(quantity.text).value!,
        unit: c.unit,
        unitPrice: c.unitPrice,
        supply: c.supply,
        amounts: CommercialAmounts(currency: c.amounts.currency, netMinor: -net, taxMinor: net - gross, grossMinor: -gross, rule: c.amounts.rule),
        itemId: c.itemId,
      ),
    );
  }

  /// The gross the live credit notes already took from [line] (positive), at the line's quantity [whole] less what is left.
  /// The VAT breakdown the server freezes with a document: its lines' frozen amounts summed per rate and category,
  /// the highest rate first (1043:327-340).
  List<InvoiceVatTotal> _vatTotalsOf(List<InvoiceLine> lines) {
    final by = <(double, String), List<int>>{};
    for (final l in lines) {
      final a = (l.commercial! as CommercialLineV1).amounts;
      final s = by.putIfAbsent((l.vatPercent, l.vatCategory), () => [0, 0]);
      s[0] += a.netMinor;
      s[1] += a.grossMinor;
    }
    final keys = by.keys.toList()..sort((x, y) => y.$1 != x.$1 ? y.$1.compareTo(x.$1) : x.$2.compareTo(y.$2));
    return [
      for (final k in keys)
        InvoiceVatTotal(
          percent: k.$1, category: k.$2, netCents: by[k]![0], grossCents: by[k]![1], vatCents: by[k]![1] - by[k]![0]),
    ];
  }

  int _creditedGross(CreditableLine line, ExactQuantity whole) {
    final c = line.line.commercial! as CommercialLineV1;
    var taken = 0;
    for (final credit in _m.invoices.where((i) => i.creditOfInvoiceId != null && !i.isVoided)) {
      for (final l in credit.lines) {
        if (l.commercial case final CommercialLineV1 cl when cl.creditsLineId == c.lineId) taken -= l.amountCents;
      }
    }
    return taken;
  }

  /// #4561 -- the item and unit of an issued invoice's goods line, as its draft named them; null for another line.
  ({String itemId, String unitCode})? goodsLineOf(String invoiceId, String lineId) {
    for (final d in _drafts.values) {
      if (d.invoiceId != invoiceId) continue;
      for (final l in d.draft.lines) {
        if (l.lineId == lineId && l.supply == 'goods' && l.itemId != null) {
          return (itemId: l.itemId!, unitCode: l.unitCode);
        }
      }
    }
    return null;
  }

  /// #4558 -- the goods the credited lines sold come back to the main store, linked to the credit note.
  Future<void> _returnGoods(String creditId, String invoiceId, List<InvoiceLine> credited) async {
    final sold = {
      for (final d in _drafts.values)
        if (d.invoiceId == invoiceId)
          for (final l in d.draft.lines)
            if (l.supply == 'goods' && l.itemId != null && l.lineId != null) l.lineId!: l,
    };
    final back = <({String itemId, ExactQuantity quantity})>[];
    for (final line in credited) {
      final c = line.commercial! as CommercialLineV1;
      final l = sold[c.creditsLineId];
      if (l == null) continue;
      final credited = ExactQuantity.parse(c.quantity.text);
      final out = _onDelivery.contains(invoiceId) ? deliveredOf?.call(invoiceId, c.creditsLineId) : null;
      final q = out != null && out < credited ? out : credited;
      if (q.isZero) continue;
      back.add((itemId: l.itemId!, quantity: goods?.inInventoryUnit(l.itemId!, l.unitCode, q) ?? q));
    }
    if (back.isNotEmpty) await goods?.returnOnCredit(creditId, back);
  }

  /// The goods lines of [lines]: their number on the invoice, the item and the exact quantity.
  List<({int n, String itemId, ExactQuantity quantity})> _sold(List<StandaloneLine> lines) => [
    for (final (i, l) in lines.indexed)
      // the ledger moves the item's inventory unit: a carton of 12 leaves 12 pieces (0942 stock_to_inventory)
      if (l.supply == 'goods' && l.itemId != null)
        (n: i + 1, itemId: l.itemId!, quantity: goods?.inInventoryUnit(l.itemId!, l.unitCode, ExactQuantity.parse(l.quantity)) ?? ExactQuantity.parse(l.quantity)),
  ];
}

/// A goods line an invoice sells: its number on the invoice, the item and the exact quantity.
typedef _Sold = ({int n, String itemId, ExactQuantity quantity});

/// #4433 -- the Demo's goods ledger, as the invoices sell from it.
abstract interface class DemoInvoiceGoods {
  /// Whether [itemId] is an item the ledger keeps.
  bool sells(String itemId);

  /// #4479 -- [quantity] counted in [unit] as the item's inventory unit, or null when no conversion is defined.
  ExactQuantity? inInventoryUnit(String itemId, String unit, ExactQuantity quantity);

  /// The index of the first line the main store cannot serve, or null.
  int? shortLine(List<({String itemId, ExactQuantity quantity})> lines);

  /// Moves the goods of an issued invoice out of the main store, linked to it, and answers the track IDs each line took
  /// (by the line's number on the invoice): the lots it was taken from, as received. A line that took nothing traced has
  /// none.
  Future<Map<int, List<LineTrack>>> sellOnInvoice(String invoiceId, List<({int n, String itemId, ExactQuantity quantity})> lines);

  /// #4623 -- a delivery from an order takes its goods out of the main store, linked to [deliveryId].
  Future<void> sellOnDelivery(String deliveryId, List<({String itemId, ExactQuantity quantity})> lines);

  /// #4558 -- the goods a credit note gives back return from the customer to the main store, linked to [creditId].
  Future<void> returnOnCredit(String creditId, List<({String itemId, ExactQuantity quantity})> lines);
}
