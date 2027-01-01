// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4165 / #4718 -- a credit note on a standalone invoice, as the server issues it: once under its request id, only
// on what is left of each line (the last of a line takes exactly what is left), due the day it is issued, in the
// language its business has today (0753); the goods it credits return to the main store, go to the place chosen for them
// or stay with the customer, no more than the
// deliveries took when they left on deliveries (#4561).
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import '../../../../codes/dk_code.dart';
import '../../demo_money.dart';
import '../../demo_stock_ids.dart';
import '../demo_credit_returns.dart' show DemoCreditedGoods;
import '../demo_frozen_terms.dart' show demoCreditedFacts;
import '../demo_payment_apply.dart';
import 'demo_standalone_book.dart';
import 'demo_standalone_domain.dart';
import 'demo_standalone_issue.dart';
import 'demo_standalone_rules.dart';

class DemoStandaloneCredit {
  DemoStandaloneCredit(this._b, this._issue);

  final DemoStandaloneBook _b;
  final DemoStandaloneIssue _issue;

  DemoMoney get _m => _b.money;

  /// The standalone invoice [invoiceId] of [workspaceId], refused unless a credit note may be issued on it.
  Invoice _creditable(String workspaceId, String invoiceId) {
    final invoice = _m.invoices
        .where((i) => i.id == invoiceId && i.workspaceId == workspaceId)
        .firstOrNull;
    if (invoice == null ||
        invoice.source != 'standalone' ||
        invoice.totalCents <= 0 ||
        invoice.creditOfInvoiceId != null) {
      throw _b.refused('not_creditable');
    }
    if (invoice.isVoided) {
      throw const PostgrestException(
        message: 'invoice already voided',
        code: DkCode.dki03,
        details: '{"reason": "voided"}',
      );
    }
    if (_b.deposits.deductedBy(invoiceId) case final number?) throw _b.refused('deposit_deducted:$number');
    return invoice;
  }

  /// The credit lines asked for, or the refusal naming what each lacks.
  List<InvoiceLine> _credited(
    Invoice invoice,
    List<({String lineId, String quantity})> lines,
    String requestId,
  ) {
    final left = {
      for (final c in creditableLines(invoice, _m.invoices)) c.lineId: c,
    };
    final credited = <InvoiceLine>[];
    final missing = <String>[];
    for (final (i, l) in lines.indexed) {
      final line = left[l.lineId];
      final problem = line == null
          ? 'unknown'
          : demoCreditProblem(line, l.quantity);
      if (problem != null) {
        missing.add('line_${i + 1}_$problem');
      } else {
        credited.add(
          demoCreditLine(
            line!,
            ExactQuantity.parse(l.quantity),
            requestId,
            () => demoCreditedGross(line, _m.invoices),
          ),
        );
      }
    }
    if (lines.isEmpty) missing.add('lines');
    if (missing.isNotEmpty) throw _b.refused(missing.join(','));
    if (_b.deposits.lacksLine(invoice, credited)) throw _b.refused('deposit_line');
    return credited;
  }

  Future<StandaloneIssued> issue(
    String workspaceId, {
    required String invoiceId,
    required String requestId,
    required List<({String lineId, String quantity})> lines,
    String? reason,
    CreditNoteGoods? goods,
  }) async {
    final key = '$workspaceId|$requestId';
    if (_issue.replay(key) case final known?) return known;
    final invoice = _creditable(workspaceId, invoiceId);
    final said = (reason ?? '').trim();
    _checkChoices(goods, said);
    final credited = _credited(invoice, lines, requestId);
    // #2356 / #4880 -- the credit-note series once the space has one, else the invoice series: no hole either way
    final number = demoDrawNumber(_m, demoInvoiceJournal(_m, credit: true));
    final id = 'inv-${_m.nextInvoiceId++}';
    final total = credited.fold<int>(0, (s, l) => s + l.amountCents);
    final credit = _b.frozenLocale(workspaceId, invoice.memberId);
    _m.invoices.insert(
      0,
      invoice.copyWith(
        id: id,
        correctionReason: said,
        number: number,
        issuedAt: _m.clock(),
        lines: credited,
        lineTracks: const {},
        totalCents: total,
        // 1043: the sum of the credit's lines per rate and category, due the day it is issued
        vatTotals: demoVatTotalsOf(credited),
        dueOn: _b.today,
        maturityBasis: 'document_term',
        // 0753: the credit note is a new insert, written in the language its business has today
        documentLanguage: credit?.language,
        formatLocale: credit?.formatLocale,
        creditOfInvoiceId: invoiceId,
        settledByInvoiceId: null,
        legalSnapshot: demoCreditedFacts(invoice),
      ),
    );
    if (goods?.to != CreditGoodsTo.customer) {
      final back = _goodsOf(invoiceId, credited);
      if (back.isNotEmpty) await _b.goods?.returnOnCredit(id, back, to: goods?.placeId, soldOn: invoiceId);
    }
    _m.invoiceReceipts[key] = id;
    return StandaloneIssued(
      invoiceId: id,
      number: _m.invoices.first.number,
      replayed: false,
    );
  }

  /// The figures of a credit note over [lines] before it is issued: the credit note is made as the issue makes it, read
  /// against its invoice, and taken away again; it draws no number.
  CreditNotePreview preview(
    String workspaceId, {
    required String invoiceId,
    required List<({String lineId, String quantity})> lines,
    CreditNoteGoods? goods,
  }) {
    final invoice = _creditable(workspaceId, invoiceId);
    _checkChoices(goods, '');
    final credited = _credited(invoice, lines, 'preview');
    final vat = demoVatTotalsOf(credited);
    final note = invoice.copyWith(
      id: 'preview',
      issuedAt: _m.clock(),
      totalCents: credited.fold<int>(0, (s, l) => s + l.amountCents),
      creditOfInvoiceId: invoiceId,
      settledByInvoiceId: null,
    );
    final goodsLines = _soldLines(invoiceId);
    final hasGoods = credited.any((line) => switch (line.commercial) {
      CommercialLineV1(:final creditsLineId) => switch (goodsLines[creditsLineId]) {
        final sold? => !_outOf(invoiceId, creditsLineId, sold).isZero,
        null => false,
      },
      _ => false,
    });
    _m.invoices.insert(0, note);
    try {
      return CreditNotePreview(
        netCents: -vat.fold<int>(0, (s, v) => s + v.netCents),
        vatCents: -vat.fold<int>(0, (s, v) => s + v.vatCents),
        totalCents: -note.totalCents,
        currency: note.currency,
        stillDueCents: demoStillDue(_m, invoice),
        refundDueCents: demoRefundDue(_m, note),
        hasGoods: hasGoods,
        goodsPlaces: [
          if (_b.goods case final stock? when hasGoods) (id: DemoStockPlace.main, name: stock.soldFrom),
        ],
      );
    } finally {
      _m.invoices.remove(note);
    }
  }

  /// Refuses a place that takes no goods and a reason that is too long, as the server does.
  void _checkChoices(CreditNoteGoods? goods, String reason) {
    if (goods?.to == CreditGoodsTo.place && !(_b.goods?.takesGoods(goods!.placeId) ?? false)) {
      throw _b.refused('goods_place');
    }
    if (reason.length > creditNoteReasonMax) throw _b.refused('reason_too_long');
  }

  /// The lines of the invoice that sold an item, by their identity.
  Map<String, StandaloneLine> _soldLines(String invoiceId) => {
    for (final d in _b.drafts.values)
      if (d.invoiceId == invoiceId)
        for (final l in d.draft.lines)
          if (l.supply == 'goods' && l.itemId != null && l.lineId != null) l.lineId!: l,
  };

  /// How much of the line [lineId] is with the customer by the deliveries; all of it where the goods left with the invoice.
  ExactQuantity _outOf(String invoiceId, String lineId, StandaloneLine line) =>
      (_b.onDelivery.contains(invoiceId) ? _b.deliveredOf?.call(invoiceId, lineId) : null) ??
      ExactQuantity.parse(line.quantity);

  /// The goods the credited lines sold, in their inventory unit: what goes back into the stock.
  List<DemoCreditedGoods> _goodsOf(String invoiceId, List<InvoiceLine> credited) {
    final sold = _soldLines(invoiceId);
    ExactQuantity counted(StandaloneLine l, ExactQuantity q) =>
        _b.goods?.inInventoryUnit(l.itemId!, l.unitCode, q) ?? q;
    final back = <DemoCreditedGoods>[];
    for (final line in credited) {
      final c = line.commercial! as CommercialLineV1;
      final l = sold[c.creditsLineId];
      if (l == null) continue;
      final asked = ExactQuantity.parse(c.quantity.text);
      final beyond = asked - (ExactQuantity.parse(l.quantity) - _outOf(invoiceId, c.creditsLineId, l));
      back.add((
        lineId: c.lineId,
        itemId: l.itemId!,
        quantity: counted(l, beyond.isNegative ? ExactQuantity.zero : beyond),
        asked: counted(l, asked),
        invoiced: [
          for (final s in sold.values)
            if (s.itemId == l.itemId) counted(s, ExactQuantity.parse(s.quantity)),
        ].fold(ExactQuantity.zero, (a, b) => a + b),
      ));
    }
    return back;
  }
}
