// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4165 / #4718 -- a credit note on a standalone invoice, as the server issues it: once under its request id, only
// on what is left of each line (the last of a line takes exactly what is left), due the day it is issued, in the
// language its business has today (0753); the goods it credits return to the main store (#4558), no more than the
// deliveries took when they left on deliveries (#4561).
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import '../../../../codes/dk_code.dart';
import '../../demo_money.dart';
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
    return credited;
  }

  Future<StandaloneIssued> issue(
    String workspaceId, {
    required String invoiceId,
    required String requestId,
    required List<({String lineId, String quantity})> lines,
  }) async {
    final key = '$workspaceId|$requestId';
    if (_issue.replay(key) case final known?) return known;
    final invoice = _creditable(workspaceId, invoiceId);
    final credited = _credited(invoice, lines, requestId);
    final series = demoSeriesOf(_m, 'credit_note');
    final counter = series.nextValue;
    final id = 'inv-${_m.nextInvoiceNumber++}';
    final total = credited.fold<int>(0, (s, l) => s + l.amountCents);
    final credit = _b.frozenLocale(workspaceId, invoice.memberId);
    _m.invoices.insert(
      0,
      invoice.copyWith(
        id: id,
        number: series.format(counter, _m.clock()),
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
      ),
    );
    _m.numberSequences['credit_note'] = series.copyWith(nextValue: counter + 1);
    await _returnGoods(id, invoiceId, credited);
    _m.invoiceReceipts[key] = id;
    return StandaloneIssued(
      invoiceId: id,
      number: _m.invoices.first.number,
      replayed: false,
    );
  }

  /// #4558 -- the goods the credited lines sold come back to the main store, linked to the credit note.
  Future<void> _returnGoods(
    String creditId,
    String invoiceId,
    List<InvoiceLine> credited,
  ) async {
    final sold = {
      for (final d in _b.drafts.values)
        if (d.invoiceId == invoiceId)
          for (final l in d.draft.lines)
            if (l.supply == 'goods' && l.itemId != null && l.lineId != null)
              l.lineId!: l,
    };
    final back = <({String itemId, ExactQuantity quantity})>[];
    for (final line in credited) {
      final c = line.commercial! as CommercialLineV1;
      final l = sold[c.creditsLineId];
      if (l == null) continue;
      final asked = ExactQuantity.parse(c.quantity.text);
      final out = _b.onDelivery.contains(invoiceId)
          ? _b.deliveredOf?.call(invoiceId, c.creditsLineId)
          : null;
      final q = out != null && out < asked ? out : asked;
      if (q.isZero) continue;
      back.add((
        itemId: l.itemId!,
        quantity: _b.goods?.inInventoryUnit(l.itemId!, l.unitCode, q) ?? q,
      ));
    }
    if (back.isNotEmpty) await _b.goods?.returnOnCredit(creditId, back);
  }
}
