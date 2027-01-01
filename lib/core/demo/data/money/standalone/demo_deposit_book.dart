// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The deposits asked on the quotes of one space, over its money: which invoice asked a deposit on which quote, whether
// it stands and is paid, what the final invoice takes off, and which document keeps which. The Demo's twin of the
// server's quote_deposit_standing, quote_deposit_json, standalone_invoice_deposit_lines, deposit_deducted_by,
// credit_note_lacks_deposit_line and credit_note_kept_by.
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';
import 'package:deskilo_tax_reference/deskilo_tax_reference.dart';

import '../../../../documents/deposit_wording.dart';
import '../../../demo_workspace_context.dart';
import '../../demo_line_prices.dart';
import '../demo_invoice_standing.dart';
import '../demo_payment_apply.dart';
import 'demo_deposit_rate_pairs.dart';
import 'demo_standalone_book.dart';

/// One deposit of a quote or of an order, with the lines of its invoice as they were frozen; paymentId is the ledger
/// credit it was made from, null when it was asked before the money.
typedef DemoAskedDeposit = ({
  String? quoteId,
  String? orderId,
  String? paymentId,
  String invoiceId,
  num? percent,
  int amountCents,
  DateTime askedOn,
  List<Map<String, Object?>> lines,
});

/// Net, tax and gross of some lines, in whole minor units.
typedef _Sums = ({int net, int tax, int gross});

/// The amounts of the line snapshot [line].
_Sums _sumsOf(Map<String, Object?> line) {
  final amounts = (line['commercial']! as Map)['amounts']! as Map;
  int of(String key) => int.parse(amounts[key]! as String);
  return (net: of('net_minor'), tax: of('tax_minor'), gross: of('gross_minor'));
}

/// The deposits of one space's quotes and orders.
class DemoDepositBook {
  DemoDepositBook(this._b);

  final DemoStandaloneBook _b;

  /// Every deposit that was issued, the oldest first.
  final List<DemoAskedDeposit> asked = [];

  /// The quote whose final invoice a draft is, directly or through its order.
  final Map<String, String> finalOf = {};

  /// The order whose final invoice a draft is.
  final Map<String, String> finalOfOrder = {};

  /// What each line of a deposit's draft was asked for, 'goods' or 'service'.
  final Map<String, List<String>> askedFor = {};

  /// The day the money of a deposit's draft came in, where it came in before the day of its invoice.
  final Map<String, DateTime> receivedOn = {};

  /// The drafts whose deposits cannot be taken off because a rate was edited since.
  final Set<String> rateEdited = {};

  Invoice? _invoice(String id) => _b.money.invoices.where((i) => i.id == id).firstOrNull;

  /// The credit notes of [invoiceId] that count.
  Iterable<Invoice> _credits(String invoiceId) =>
      _b.money.invoices.where((c) => c.creditOfInvoiceId == invoiceId && !c.isVoided);

  /// What credit notes left of [invoice].
  int _left(Invoice invoice) => _credits(invoice.id).fold(invoice.totalCents, (sum, c) => sum + c.totalCents);

  /// The deposit asked on [quoteId] that stands; null without one.
  DemoAskedDeposit? standing(String? quoteId) =>
      quoteId == null ? null : standingOf(quoteId: quoteId).lastOrNull;

  /// Whether [d] is a deposit of the order [orderId] or of the quote [quoteId] it was made from.
  static bool _belongs(DemoAskedDeposit d, String? orderId, String? quoteId) =>
      (orderId != null && d.orderId == orderId) || (quoteId != null && d.quoteId == quoteId);

  /// Every deposit of the order [orderId] and of the quote [quoteId] it was made from whose invoice is neither void nor
  /// credited in full, the oldest first.
  List<DemoAskedDeposit> standingOf({String? orderId, String? quoteId}) => [
    for (final d in asked)
      if (_belongs(d, orderId, quoteId))
        if (_invoice(d.invoiceId) case final invoice? when !invoice.isVoided && _left(invoice) > 0) d,
  ];

  /// The invoice of the deposit [d].
  Invoice invoiceOf(DemoAskedDeposit d) => _invoice(d.invoiceId)!;

  /// The VAT within the line snapshots [lines].
  int vatOf(List<Map<String, Object?>> lines) => lines.fold(0, (sum, l) => sum + _sumsOf(l).tax);

  /// What the standing deposits of an order and its quote took of each rate, category and kind, less what their credit
  /// notes gave back: the key demoDepositSplit reads a rate by.
  Map<(num, String, String), int> takenOf(String? orderId, String? quoteId) {
    final taken = <(num, String, String), int>{};
    for (final d in standingOf(orderId: orderId, quoteId: quoteId)) {
      for (final l in d.lines) {
        final commercial = l['commercial']! as Map;
        final kind = (commercial['deposit'] as Map?)?['for'] as String? ?? 'service';
        final key = (l['vat_percent']! as num, '${l['vat_category'] ?? ''}', kind);
        final left = _sumsOf(l).gross + _creditedOf(d.invoiceId, '${commercial['line_id']}').gross;
        taken[key] = (taken[key] ?? 0) + left;
      }
    }
    return taken;
  }

  /// The payments of the invoice [invoiceId], one by one.
  List<InvoiceMatch> _paymentsOf(String invoiceId) =>
      _b.money.invoiceMatchPaymentsStore[invoiceId] ?? [?_b.money.invoiceMatchesStore[invoiceId]];

  /// What the payment [creditId] paid on the deposits of an order and its quote, those given back among them.
  int paidWith(String creditId, {String? orderId, String? quoteId}) => asked
      .where((d) => _belongs(d, orderId, quoteId))
      .expand((d) => _paymentsOf(d.invoiceId))
      .where((p) => p.paymentLedgerId == creditId)
      .fold(0, (sum, p) => sum + p.paidCents);

  /// Takes the payment [creditId] off the invoice [invoiceId]: what it paid there is owed again.
  void unpay(String invoiceId, String creditId) {
    final money = _b.money;
    final gone = _paymentsOf(invoiceId).where((p) => p.paymentLedgerId == creditId).toList();
    if (gone.isEmpty) return;
    final cents = gone.fold(0, (sum, p) => sum + p.paidCents);
    final kept = _paymentsOf(invoiceId).where((p) => p.paymentLedgerId != creditId).toList();
    money.usePayment(creditId, -cents);
    money.invoiceMatchPaymentsStore.remove(invoiceId);
    money.invoiceMatchesStore.remove(invoiceId);
    if (kept.isEmpty) return;
    money.invoiceMatchPaymentsStore[invoiceId] = kept;
    money.invoiceMatchesStore[invoiceId] = InvoiceMatch(
      invoiceId: invoiceId,
      paidCents: kept.fold(0, (sum, p) => sum + p.paidCents),
      resolution: MatchResolution.underAccepted.wire,
      note: kept.last.note,
      paymentLedgerId: kept.last.paymentLedgerId,
      matchedAt: kept.last.matchedAt,
      byName: kept.last.byName,
    );
  }

  /// What the order says of its deposit [d], by the names of order_deposits_json on the server.
  Map<String, Object?> sayOfOrder(DemoAskedDeposit d) {
    final invoice = invoiceOf(d);
    final standing = demoInvoiceStanding(_b.money, invoice);
    return {
      'invoice_id': invoice.id,
      'number': invoice.number,
      'amount_minor': invoice.totalCents,
      'vat_minor': vatOf(d.lines),
      // a payment that waits for its approval is still in what is due
      'due_minor': standing.open,
      'given_up_minor': standing.givenUp,
      'from_payment': d.paymentId != null,
      'asked_on': isoDay(d.askedOn),
      'collective': ?demoCollectiveJson(standing),
    };
  }

  /// What the quote [quoteId] and its order say about the deposit that stands, by the server's names.
  Map<String, Object?>? say(String? quoteId) {
    final d = standing(quoteId);
    if (d == null) return null;
    final money = _b.money;
    final invoice = _invoice(d.invoiceId)!;
    final credited = invoice.totalCents - _left(invoice);
    final net = d.lines.fold(0, (sum, l) => sum + _sumsOf(l).net);
    final stands = demoInvoiceStanding(money, invoice);
    // what waits and what was paid is read on the invoice that collects the money
    final collects = stands.collector ?? invoice;
    return {
      'invoice_id': d.invoiceId,
      'number': invoice.number,
      'percent': d.percent,
      'amount_minor': d.amountCents,
      'net_minor': net,
      'vat_minor': d.amountCents - net,
      'currency': invoice.currency,
      'credited_minor': credited,
      'due_minor': stands.open,
      'given_up_minor': stands.givenUp,
      'state': switch (stands.open) {
        <= 0 when stands.givenUp > 0 => 'given_up',
        <= 0 => 'paid',
        _ when demoStillDue(money, collects) <= 0 => 'awaiting_approval',
        _ when stands.open < d.amountCents - credited || stands.state == 'partly' => 'partly',
        _ => 'unpaid',
      },
      'asked_on': isoDay(d.askedOn),
      'due_on': switch (invoice.dueOn) {
        final day? => isoDay(day),
        null => null,
      },
      'paid_on': stands.open > 0
          ? null
          : switch (money.invoiceMatchesStore[collects.id]?.matchedAt) {
              final day? => isoDay(day),
              null => null,
            },
      'collective': ?demoCollectiveJson(stands),
    };
  }

  /// Net, tax and gross that the credit notes of [invoiceId] gave back of its line [lineId].
  _Sums _creditedOf(String invoiceId, String lineId) {
    var sum = (net: 0, tax: 0, gross: 0);
    for (final line in _credits(invoiceId).expand((c) => c.lines)) {
      if (line.commercial case CommercialLineV1(:final creditsLineId, :final amounts) when creditsLineId == lineId) {
        sum = (
          net: sum.net + amounts.netMinor,
          tax: sum.tax + amounts.taxMinor,
          gross: sum.gross + amounts.grossMinor,
        );
      }
    }
    return sum;
  }

  /// The [lines] of the deposit draft [draftId], each saying that it asks a deposit and for what; other drafts' stay.
  List<Map<String, Object?>> marked(String draftId, List<Map<String, Object?>> lines) {
    final kinds = askedFor[draftId];
    if (kinds == null || kinds.length != lines.length) return lines;
    return [
      for (final (i, l) in lines.indexed)
        {
          ...l,
          'commercial': {
            ...(l['commercial']! as Map).cast<String, Object?>(),
            'deposit': {
              'role': 'asked',
              'for': kinds[i],
              // the charges among the goods were counted with them, and the invoice that takes it off reads them alike
              if (kinds.contains('goods')) 'charges': 'goods',
              if (receivedOn[draftId] case final day?) 'received_on': isoDay(day),
            },
          },
        },
    ];
  }

  /// The lines that take every standing deposit off the final invoice of [draftId], whose own lines are [lines] (null
  /// while one is incomplete), and what stops it: an unpaid deposit is never taken off, nor more than what a rate has.
  /// What was paid at a rate that was edited since is stated at that rate first, where the country lets it keep it.
  ({List<Map<String, Object?>> lines, List<String> missing}) deduction(
    String workspaceId,
    String draftId,
    List<Map<String, Object?>>? lines,
  ) {
    rateEdited.remove(draftId);
    final deposits = standingOf(orderId: finalOfOrder[draftId], quoteId: finalOf[draftId]);
    if (deposits.any((d) => demoInvoiceStanding(_b.money, invoiceOf(d)).open > 0)) {
      return (lines: const [], missing: const ['deposit_unpaid']);
    }
    final off = <Map<String, Object?>>[];
    final deducted = <DemoDeducted>[];
    for (final d in deposits) {
      final invoice = invoiceOf(d);
      final label = depositDeductionLabel(
        invoice.number,
        language: languageOf(workspaceId, invoice.memberId),
        arrhes: isArrhes(workspaceId, invoice.memberId),
      );
      final taken = d.lines.map((l) => _taken(d, l, label)).nonNulls;
      off.addAll(taken);
      final (:paidOn, :datedByPayment) = _paidAs(workspaceId, d, invoice);
      deducted.addAll([
        for (final line in taken) (line: line, invoiceId: d.invoiceId, paidOn: paidOn, datedByPayment: datedByPayment),
      ]);
    }
    var corrected = const <num>{};
    if (lines != null) {
      final pairs = _pairs(workspaceId, draftId, lines, deducted);
      if (pairs.exceeds) return (lines: const [], missing: const ['deposit_exceeds']);
      off.insertAll(0, pairs.lines);
      corrected = pairs.corrected;
      // cheaper than what was paid for it: that is money to give back, not an invoice
      if (corrected.isNotEmpty && [...lines, ...off].fold(0, (sum, l) => sum + _sumsOf(l).gross) < 0) {
        return (lines: const [], missing: const ['deposit_exceeds']);
      }
    }
    final all = [
      for (final l in [...?lines, ...off])
        // the group of an old rate comes out below zero there, by exactly the deposit it takes off
        if (!corrected.contains(l['vat_percent']) || (lines ?? const []).contains(l))
          (l['vat_percent']! as num, '${l['vat_category']}', _sumsOf(l)),
    ];
    // net and tax are rounded for each deposit: together they may pass the order's by a cent for each
    if (lines != null && _belowZero(all, netCents: deposits.length)) {
      return (lines: const [], missing: const ['deposit_exceeds']);
    }
    return (lines: off, missing: const []);
  }

  /// The day the deposit [d] was paid by its [invoice], and whether the money that came in dates its VAT: the country
  /// says so, and the business did not choose its invoices.
  ({DateTime paidOn, bool datedByPayment}) _paidAs(String workspaceId, DemoAskedDeposit d, Invoice invoice) {
    final country = countryOf(workspaceId);
    // in a collective invoice the money came with the payment that completed it; with no such day it is the deposit's own
    final paidAt =
        _b.money.invoiceMatchesStore[d.invoiceId]?.matchedAt ?? demoPaidAnswer(_b.money, invoice).completedAt;
    return (
      paidOn: (d.paymentId == null ? paidAt : null) ?? invoice.issuedAt,
      datedByPayment:
          vatTaxPointPolicy(country, reference: demoTaxReference()).standard == VatTaxPointRule.receipt &&
          invoice.legalSnapshot?['vat_exigibility'] != 'invoice',
    );
  }

  /// The pairs that keep the rate of what [deducted] says was paid, for the [lines] of [draftId]; the draft is noted
  /// where an edited rate is why there is no invoice.
  /// Where the new rate applies to the whole sale there are no pairs, and `corrected` names the old rates of the deposits.
  ({List<Map<String, Object?>> lines, bool exceeds, Set<num> corrected}) _pairs(
    String workspaceId,
    String draftId,
    List<Map<String, Object?>> lines,
    List<DemoDeducted> deducted,
  ) {
    final money = _b.money;
    final standard = money.vatRates.where((r) => r.active && r.isDefault).firstOrNull?.id;
    final typed = {for (final l in _b.drafts[draftId]!.draft.lines) l.lineId: l};
    final sold = [
      for (final line in lines)
        if (typed['${(line['commercial']! as Map)['line_id']}'] case final l)
          (line: line, rateId: l?.reservationChargeId == null ? l?.vatRateId ?? standard : null),
    ];
    final whole = demoTaxReference().depositNewRateWhole(countryOf(workspaceId));
    if (!whole && !demoTaxReference().depositRateKept(countryOf(workspaceId))) {
      final edited = demoDepositRateEdited(sold, deducted, money.formerVatPercents);
      if (edited) rateEdited.add(draftId);
      return (lines: const [], exceeds: edited, corrected: const {});
    }
    final pairs = demoDepositRatePairs(
      sold: sold,
      // there the day of the money decides nothing about the rate
      deducted: whole
          ? [for (final d in deducted) (line: d.line, invoiceId: d.invoiceId, paidOn: d.paidOn, datedByPayment: false)]
          : deducted,
      former: money.formerVatPercents,
      language: languageOf(workspaceId, _b.drafts[draftId]!.draft.subjectMemberId),
      currency: _b.currency,
    );
    if (pairs.late) rateEdited.add(draftId);
    return (
      lines: whole ? const [] : pairs.lines,
      exceeds: pairs.exceeds,
      corrected: {
        if (whole)
          for (final l in pairs.lines)
            if (((l['commercial']! as Map)['deposit']! as Map)['role'] == DepositRole.ratePaid.wire)
              l['vat_percent']! as num,
      },
    );
  }

  /// The line [l] of the deposit [d] less what was credited of it, below zero; null when nothing of it is left.
  Map<String, Object?>? _taken(DemoAskedDeposit d, Map<String, Object?> l, String label) {
    final commercial = (l['commercial']! as Map).cast<String, Object?>();
    final whole = _sumsOf(l);
    final back = _creditedOf(d.invoiceId, '${commercial['line_id']}');
    final left = (net: whole.net + back.net, tax: whole.tax + back.tax, gross: whole.gross + back.gross);
    if (left.gross == 0 && left.net == 0) return null;
    return {
      ...l,
      'label': label,
      'amount_cents': -left.gross,
      'commercial': {
        ...commercial,
        'line_id': 'deducted-${commercial['line_id']}',
        'unit_price': {
          ...(commercial['unit_price']! as Map).cast<String, Object?>(),
          'amount': demoAmountText(-left.gross, currency: _b.currency),
        },
        'amounts': {
          ...(commercial['amounts']! as Map).cast<String, Object?>(),
          'net_minor': '${-left.net}',
          'tax_minor': '${-left.tax}',
          'gross_minor': '${-left.gross}',
        },
        'deposit': {
          'role': 'deducted',
          'for': (commercial['deposit'] as Map?)?['for'] ?? 'service',
          'charges': ?(commercial['deposit'] as Map?)?['charges'],
          'invoice_id': d.invoiceId,
        },
      }..remove('description'),
    };
  }

  /// Whether the [lines], given as rate, category and amounts, come below zero in one rate and category, their net by
  /// more than [netCents].
  bool _belowZero(Iterable<(num, String, _Sums)> lines, {int netCents = 0}) {
    final sums = <(num, String), ({int net, int gross})>{};
    for (final (percent, category, s) in lines) {
      final before = sums[(percent, category)] ?? (net: 0, gross: 0);
      sums[(percent, category)] = (net: before.net + s.net, gross: before.gross + s.gross);
    }
    return sums.values.any((s) => s.net < -netCents || s.gross < 0);
  }

  /// The [lines] of issued documents as [_belowZero] reads them.
  Iterable<(num, String, _Sums)> _rated(Iterable<InvoiceLine> lines) sync* {
    for (final line in lines) {
      if (line.commercial case CommercialLineV1(:final amounts)) {
        yield (
          line.vatPercent,
          line.vatCategory,
          (net: amounts.netMinor, tax: amounts.taxMinor, gross: amounts.grossMinor),
        );
      }
    }
  }

  /// The number of the live invoice other than [except] that takes the deposit invoice [invoiceId] off; null when none
  /// does, or when credit notes gave that line back whole.
  String? deductedBy(String invoiceId, {String? except}) {
    for (final f in _b.money.invoices.reversed) {
      if (f.isVoided || f.creditOfInvoiceId != null || f.id == except) continue;
      for (final line in f.lines) {
        if (line.commercial case CommercialLineV1(:final lineId, :final amounts)
            when line.deductsDeposit && line.deposit!.invoiceId == invoiceId) {
          if (amounts.grossMinor + _creditedOf(f.id, lineId).gross < 0) return f.number;
        }
      }
    }
    return null;
  }

  /// Whether a credit note of [invoice] with [credited] needs the line that takes the deposit off as well: it would
  /// come above zero, or the credit notes together would exceed the invoice in a rate. Where the paid part kept its rate,
  /// its lines are given back together, each in the same quantity.
  bool lacksLine(Invoice invoice, List<InvoiceLine> credited) {
    if (!invoice.lines.any((l) => l.deductsDeposit)) return false;
    if (credited.fold(0, (sum, l) => sum + l.amountCents) > 0) return true;
    final given = [..._credits(invoice.id).expand((c) => c.lines), ...credited];
    return _belowZero(_rated([...invoice.lines, ...given])) || _partsPair(invoice, given);
  }

  /// Whether [given] gives back only some of the lines [invoice] has about one deposit whose rate it kept.
  bool _partsPair(Invoice invoice, List<InvoiceLine> given) {
    final kept = {
      for (final l in invoice.lines)
        if (l.deposit case final d? when d.role == DepositRole.rateOff) d.invoiceId,
    };
    num back(InvoiceLine line) => given.fold(0, (sum, g) => switch (g.commercial) {
      CommercialLineV1(:final creditsLineId, :final quantity) when creditsLineId == line.commercialLineId =>
        sum + (num.tryParse(quantity.text) ?? 0),
      _ => sum,
    });
    return kept.any((id) => {for (final l in invoice.lines) if (l.deposit?.invoiceId == id) back(l)}.length > 1);
  }

  /// The number of the document that keeps the credit note [credit] from being marked void: the final invoice that
  /// reckoned with it, or what became of the deposit since the credit note gave its line back. Null when none does.
  String? keptBy(Invoice credit) {
    final creditedId = credit.creditOfInvoiceId;
    if (creditedId == null) return null;
    if (deductedBy(creditedId) case final number?) return number;
    final source = _invoice(creditedId);
    if (source == null) return null;
    final back = {
      for (final l in credit.lines)
        if (l.deductsDeposit) l.deposit!.invoiceId,
    };
    for (final deposit in back.map(_invoice).nonNulls) {
      if (deposit.isVoided) return deposit.number;
      if (deductedBy(deposit.id, except: source.id) case final number?) return number;
      final taken = source.lines
          .where((l) => l.deductsDeposit && l.deposit!.invoiceId == deposit.id)
          .fold(0, (sum, l) => sum - l.amountCents);
      if (_left(deposit) != taken) return _credits(deposit.id).firstOrNull?.number ?? deposit.number;
    }
    final others = _credits(source.id).where((c) => c.id != credit.id).expand((c) => c.lines);
    return back.isNotEmpty && _belowZero(_rated([...source.lines, ...others])) ? source.number : null;
  }

  /// The language a document [workspaceId] issues to [memberId] is written in, the one its paper is printed in: a line the
  /// business adds itself reads like the words around it. '' where the business is not known. The server still writes such a
  /// line in the language of the business, in English where the business has chosen none.
  String languageOf(String workspaceId, String memberId) => _b.frozenLocale(workspaceId, memberId)?.language ?? '';

  /// The country of the business of [workspaceId], '' when it names none.
  String countryOf(String workspaceId) => _seller(workspaceId).country;

  /// Whether the business of [workspaceId] charges VAT.
  bool chargesVat(String workspaceId) => _seller(workspaceId).vat;

  ({String country, bool vat}) _seller(String workspaceId) {
    final w = _b.business?.workspaces.where((w) => w.id == workspaceId).firstOrNull;
    return (country: w?.countryCode ?? '', vat: w?.vatRegime == 'vat_registered');
  }

  /// Whether the deposit of [memberId] is "arrhes": a private customer's only, in a country that knows the word.
  bool isArrhes(String workspaceId, String memberId) =>
      demoTaxReference().depositIsArrhes(countryOf(workspaceId)) &&
      _b.tax.customerOf?.call(workspaceId, memberId)?.capacity == 'consumer';
}
