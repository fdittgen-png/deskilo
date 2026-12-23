// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The Demo's twin of `qualify_purchase_tax_v1` and `vat_input_left_out_v1`: the same fields, reasons and codes.
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import '../../../../features/money/domain/purchase.dart';
import '../../../../features/money/domain/purchase_tax_points.dart';
import '../../../../features/money/domain/purchase_tax_repository.dart';
import '../../../../features/money/domain/vat_period_lock.dart';
import '../../../time/workspace_time.dart';
import '../demo_money.dart';
import '../purchase_repository.dart';
import 'demo_purchase_tax.dart';

/// States and lists the tax of the approved bills held in [_purchases], against the filed returns of [_money].
class DemoPurchaseTaxRepository implements PurchaseTaxRepository {
  DemoPurchaseTaxRepository(this._purchases, this._money);

  final FakePurchaseRepository _purchases;
  final DemoMoney _money;

  /// What each request asked and was answered, by its id.
  final Map<String, (String asked, PurchaseTaxStated answer)> _answers = {};

  @override
  Future<PurchaseTaxStated> stateTax(
    String workspaceId,
    String purchaseId, {
    required List<PurchaseTaxStatement> lines,
    required String requestId,
    DateTime? originalDate,
  }) async {
    if (_purchases.mayDecide?.call(workspaceId) == false) throw const PurchaseTaxRefused(PurchaseTaxRefusal.noRight);
    if (lines.isEmpty && originalDate == null) throw _wrong('lines', 'missing');
    final asked = '$purchaseId $lines $originalDate';
    if (_answers[requestId] case (final before, final answer)?) {
      if (before != asked) throw const PurchaseTaxRefused(PurchaseTaxRefusal.requestReused);
      return answer;
    }
    final i = _purchases.doc(purchaseId);
    if (i < 0) throw _wrong('purchase', 'unknown');
    final d = _purchases.held[i];
    if (d.summary.kind == PurchaseKind.memberReceipt) throw _wrong('purchase', 'not_a_bill');
    if (d.summary.state != PurchaseState.approved) throw const PurchaseTaxRefused(PurchaseTaxRefusal.notApproved);
    _checkDate(d, originalDate);
    final stated = _stated(d, lines);
    try {
      return await _purchases.decideOwn(
        workspaceId,
        _purchases.creditStep(d),
        message: 'another person must state the tax of a bill you submitted',
        record: () => _purchases.recordOf(d, SoleDecisionKind.billTaxStated),
        act: () {
          final after = _withTax(d, stated, originalDate);
          _purchases.held[i] = after;
          final event = _money.eventRepository?.recordPurchaseTaxQualified(_purchases.actor(), {
            'purchase_id': purchaseId,
            'reference': d.summary.reference,
            'currency': d.summary.currency,
            'before': _facts(d),
            'after': _facts(after),
          });
          final answer = (
            purchaseId: purchaseId,
            eventId: event ?? '',
            originalDate: after.summary.originalDate,
            lines: [for (final l in after.lines) if (l.taxRatePercent != null) _statementOf(l)],
          );
          _answers[requestId] = (asked, answer);
          return answer;
        },
      );
    } on PostgrestException catch (e, st) {
      Error.throwWithStackTrace(PurchaseTaxRefused.read(e.code, e.details as String?) ?? e, st);
    }
  }

  @override
  Future<List<VatLeftOut>> leftOut(String workspaceId, DateTime start, DateTime end) async {
    // Who sees only their own purchases may not read the books.
    if (_purchases.ownOnlyFor?.call() != null) throw const PurchaseTaxRefused(PurchaseTaxRefusal.noRight);
    if (end.isBefore(start)) throw const PurchaseTaxRefused(PurchaseTaxRefusal.badPeriod);
    final filed = [
      for (final l in vatPeriodLocksOf(_money.vatDeclarations))
        if (l.end.isBefore(start)) l,
    ];
    final on = demoInputVatOn(_money);
    return [
      for (final d in _purchases.approvedDocuments())
        if (countsPurchaseTax(d) ? d.bookedOn : null case final day?)
          if (_why(d, inputVat: on) case final why?)
            if (!day.isBefore(start) && !day.isAfter(end) || _staysOut(why) && filed.any((l) => l.covers(day)))
              (
                purchaseId: d.summary.id,
                reason: why,
                creditNote: d.summary.kind == PurchaseKind.creditNote,
                number: d.summary.reference,
                supplier: d.supplierName ?? '',
                day: day,
                taxCents: d.summary.kind == PurchaseKind.creditNote ? -d.taxCents : d.taxCents,
                currency: d.summary.currency,
              ),
    ]..sort((a, b) => a.day != b.day ? a.day.compareTo(b.day) : a.number.compareTo(b.number));
  }

  /// The first reason that applies to [d]; null when it carries no tax or is counted with its date.
  VatLeftOutReason? _why(PurchaseDetail d, {required bool inputVat}) {
    if (d.taxCents <= 0) return null;
    if (!inputVat) return VatLeftOutReason.inputVatOff;
    final problem = purchaseTaxProblem(
      d,
      functional: _purchases.functionalCurrency,
      rate: _purchases.fxRates[d.summary.id],
    );
    if (problem != null) return problem;
    return d.summary.originalDate == null && d.summary.receivedOn == null ? VatLeftOutReason.noDate : null;
  }

  /// Whether a bill of an earlier filed period is still out for [why], so that this return would correct it.
  bool _staysOut(VatLeftOutReason why) => why.blocksLedger || why == VatLeftOutReason.noExchangeRate;

  /// Refuses a date that has not come yet, and another one for a document that has its own.
  void _checkDate(PurchaseDetail d, DateTime? date) {
    if (date == null) return;
    if (WorkspaceTime.dateOf(date).isAfter(WorkspaceTime.dateOf(_purchases.clock()))) {
      throw _wrong('original_date', 'in_future');
    }
    if (d.summary.originalDate case final held? when held != date) throw _wrong('original_date', 'already_stated');
  }

  /// [lines] by line number, each held to its line of [d].
  Map<int, PurchaseTaxStatement> _stated(PurchaseDetail d, List<PurchaseTaxStatement> lines) {
    final out = <int, PurchaseTaxStatement>{};
    for (final (n, s) in lines.indexed) {
      final line = d.lines.where((l) => l.lineNo == s.lineNo).firstOrNull;
      if (line == null) throw _wrong('lines[$n].line_no', 'unknown');
      if (out.containsKey(s.lineNo)) throw _wrong('lines[$n].line_no', 'twice');
      if (s.taxCents < 0 || s.taxCents > line.grossCents) throw _wrong('lines[$n].tax_cents', 'out_of_range');
      if (s.ratePercent <= 0 && s.taxCents > 0) throw _wrong('lines[$n].tax_rate_percent', 'missing');
      if (purchaseTaxOffRate(line.grossCents, s.ratePercent, s.taxCents)) {
        throw _wrong('lines[$n].tax_cents', 'not_the_rate');
      }
      if (s.deductibleCents < 0 || s.deductibleCents > s.taxCents) {
        throw _wrong('lines[$n].recoverable_tax_cents', 'out_of_range');
      }
      if ((s.isService ?? false) && line.purpose != PurchasePurpose.operating) {
        throw _wrong('lines[$n].is_service', 'not_operating');
      }
      out[s.lineNo] = s;
    }
    return out;
  }

  /// [d] with the tax [stated] for its lines, and with [date] where it had none.
  PurchaseDetail _withTax(PurchaseDetail d, Map<int, PurchaseTaxStatement> stated, DateTime? date) => PurchaseDetail(
    summary: date == null ? d.summary : d.summary.withOriginalDate(date),
    revision: d.revision,
    lines: [
      for (final l in d.lines)
        if (stated[l.lineNo] case final s?)
          l.withTax(
            percent: s.ratePercent,
            taxCents: s.taxCents,
            deductibleCents: s.deductibleCents,
            isService: s.isService ?? l.isService,
          )
        else
          l,
    ],
    sources: d.sources,
    supplierName: d.supplierName,
    supplierNumber: d.supplierNumber,
    dueOn: d.dueOn,
  );

  /// The lines and the date of [d] as the history keeps them.
  Map<String, Object?> _facts(PurchaseDetail d) => {
    'original_date': d.summary.originalDate?.toIso8601String().substring(0, 10),
    'lines': [
      for (final l in d.lines)
        {
          'line_no': l.lineNo,
          'tax_rate_percent': l.taxRatePercent,
          'tax_cents': l.taxCents,
          'recoverable_tax_cents': l.recoverableTaxCents,
          'is_service': l.isService,
        },
    ],
  };

  PurchaseTaxStatement _statementOf(PurchaseLine l) => (
    lineNo: l.lineNo,
    ratePercent: l.taxRatePercent ?? 0,
    taxCents: l.taxCents ?? 0,
    deductibleCents: l.recoverableTaxCents ?? 0,
    isService: l.isService,
  );

  PurchaseTaxRefused _wrong(String field, String reason) =>
      PurchaseTaxRefused(PurchaseTaxRefusal.field, field: field, reason: reason);
}
