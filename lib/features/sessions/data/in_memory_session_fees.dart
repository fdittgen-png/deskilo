// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The fees of freelance teachers kept in memory (the Demo's, and the tests'), under the rules the server applies: a rule
// that paid is ended and never changed, a session is paid once to each teacher, a confirmed statement keeps its lines, and
// its fees are owed by one bill. What the fees are about is asked of the business each time ([FeeBooks]), so a session
// closed or an engagement named elsewhere is on the next proposal.
import 'dart:convert' show jsonEncode;

import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show isoDay;
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import '../../../core/codes/dk_code.dart';
import '../domain/session_fee_port.dart';
import '../domain/session_fee_refusal.dart';
import '../domain/session_fee_rules.dart';
import '../domain/session_fee_statements.dart';
import 'in_memory_fee_books.dart';
import 'in_memory_fee_lines.dart';
import 'in_memory_fee_rules.dart';
import 'in_memory_fee_worth.dart';

/// What becomes of the bill of a statement when the invoice of the teacher is linked.
enum _BillFate {
  /// There is no bill, or nothing is owed by it any more.
  none,

  /// Nobody approved it yet: it is cancelled.
  cancelled,

  /// It is approved, and nobody paid or credited it: it is withdrawn.
  givesWay,

  /// Something of it is paid or credited: it is still what is owed.
  stays,
}

/// The [SessionFeePort] of the Demo and the tests.
class InMemorySessionFees extends InMemoryFeeRules {
  /// The fees of [books], starting with [rules], or going on with what [store] holds.
  InMemorySessionFees(FeeBooks books, {List<SessionFeeRule> rules = const [], super.mayRead, SessionFeeStore? store})
    : super(books, store ?? SessionFeeStore(rules));

  /// What the teachers of the session [sessionId] earn for it together; null when there is no fee to say, and for whoever
  /// may not read the fees.
  ({int minor, String currency})? classFee(String sessionId) =>
      mayRead ? feeOfClass(books, keptRules, keptStatements, sessionId) : null;

  /// [s] as the server answers it.
  Future<SessionFeeStatement> _read(KeptFeeStatement s) async {
    final document = s.documentId == null ? null : await books.bills.bill(s.documentId!);
    final invoice = s.invoiceId == null ? null : await books.bills.bill(s.invoiceId!);
    return SessionFeeStatement(
      id: s.id,
      supplierId: s.supplierId,
      supplierName: books.supplierNamed(s.supplierId)?.name ?? '',
      periodStart: s.periodStart,
      periodEnd: s.periodEnd,
      currency: books.currency,
      confirmed: s.confirmed,
      revision: s.revision,
      confirmedAt: s.confirmedAt,
      lines: [...s.lines],
      totalMinor: s.totalMinor,
      toSettle: feeSessionsToSettle(books, keptRules, s, keptStatements),
      worthChanged: feeWorthChanges(books, s, keptStatements),
      document: document,
      generated: s.generated,
      invoice: invoice,
      differenceMinor: invoice == null ? null : invoice.grossMinor - s.totalMinor,
      acceptedDifferenceMinor: s.acceptedDifferenceMinor,
      makesBill: makesBill(s.supplierId),
    );
  }

  Future<FeeAnswer> _done(KeptFeeStatement s) async => FeeAnswer(statement: await _read(s));

  @override
  Future<FeeStatementsRead> statements(String workspaceId, {DateTime? day, String? supplierId}) async {
    authorize();
    if (day == null && supplierId == null) throw InMemoryFeeRules.refused(SessionFeeRefusalReason.periodMissing);
    final found = [
      for (final s in keptStatements)
        if ((day == null || s.holds(day)) && (supplierId == null || s.supplierId == supplierId)) s,
    ]..sort((a, b) => b.periodStart.compareTo(a.periodStart));
    return FeeStatementsRead(
      statements: [for (final s in found) await _read(s)],
      suppliers: books.suppliersWithTeachers(),
    );
  }

  KeptFeeStatement _hold(String id) =>
      keptStatements.where((s) => s.id == id).firstOrNull ?? (throw InMemoryFeeRules.refused(SessionFeeRefusalReason.statementUnknown));

  void _readAt(KeptFeeStatement s, int revision) {
    if (s.revision != revision) {
      throw PostgrestException(
        message: 'the statement changed since it was read',
        code: DkCode.dk409,
        details: jsonEncode({'revision': s.revision}),
      );
    }
  }

  @override
  Future<FeeAnswer> propose(
    String workspaceId, {
    required String supplierId,
    required DateTime day,
    required String requestId,
  }) => once(requestId, () async {
    if (books.supplierNamed(supplierId) == null) throw InMemoryFeeRules.refused(SessionFeeRefusalReason.supplierUnknown);
    if (books.suppliersWithTeachers().every((s) => s.id != supplierId)) {
      throw InMemoryFeeRules.refused(SessionFeeRefusalReason.supplierWithoutTeacher);
    }
    final start = DateTime(day.year, day.month);
    if (start.isAfter(books.today())) throw InMemoryFeeRules.refused(SessionFeeRefusalReason.periodFuture);
    final held = keptStatements.where((s) => s.supplierId == supplierId && s.periodStart == start).firstOrNull;
    final s = held ?? KeptFeeStatement(id: 'fee-statement-${store.next++}', supplierId: supplierId, periodStart: start);
    if (held == null) keptStatements.add(s);
    if (!s.confirmed) refreshFeeLines(books, keptRules, s, keptStatements);
    return _done(s);
  });

  @override
  Future<FeeAnswer> changeLine(
    String workspaceId, {
    required String statementId,
    required int revision,
    required FeeLineChange change,
    required String requestId,
  }) => once(requestId, () async {
    final s = _hold(statementId);
    if (s.confirmed) throw InMemoryFeeRules.refused(SessionFeeRefusalReason.statementConfirmed);
    _readAt(s, revision);
    switch (change) {
      case LineTakenBack(:final lineId):
        final before = s.lines.length;
        s.lines.removeWhere((l) => l.id == lineId && l.kind != FeeLineKind.session);
        if (s.lines.length == before) throw InMemoryFeeRules.refused(SessionFeeRefusalReason.lineUnknown);
      case AdjustmentChange(:final label, :final amountMinor, :final practitionerId):
        _label(label);
        if (amountMinor == 0) throw InMemoryFeeRules.refused(SessionFeeRefusalReason.amount);
        final teachers = books.teachersOf(s.supplierId);
        if (practitionerId != null && !teachers.contains(practitionerId)) {
          throw InMemoryFeeRules.refused(SessionFeeRefusalReason.teacherUnknown);
        }
        // with one teacher there is nobody else it can be about
        final teacher = practitionerId ?? (teachers.length == 1 ? teachers.single : null);
        s.lines.add(
          SessionFeeLine(
            id: 'fee-line-${store.next++}',
            kind: FeeLineKind.adjustment,
            practitionerId: teacher,
            practitionerName: books.practitionerNames[teacher],
            feeMinor: amountMinor,
            label: label.trim(),
          ),
        );
      case CorrectionChange():
        _correct(s, change);
    }
    s.revision++;
    return _done(s);
  });

  void _label(String label) {
    final length = label.trim().length;
    if (length == 0 || length > feeLabelMaxLength) throw InMemoryFeeRules.refused(SessionFeeRefusalReason.label);
  }

  /// Writes on [s] what the confirmed session line of [change] is short of, or was paid too much.
  void _correct(KeptFeeStatement s, CorrectionChange change) {
    _label(change.label);
    if (change.feeMinor < 0) throw InMemoryFeeRules.refused(SessionFeeRefusalReason.amount);
    final confirmed = [
      for (final x in keptStatements)
        if (x.confirmed && x.supplierId == s.supplierId) ...x.lines,
    ];
    final line = confirmed.where((l) => l.id == change.lineId && l.kind == FeeLineKind.session).firstOrNull;
    if (line == null) throw InMemoryFeeRules.refused(SessionFeeRefusalReason.lineUnknown);
    if (keptStatements.any((x) => !x.confirmed && x != s && x.lines.any((l) => l.correctsLineId == line.id))) {
      throw InMemoryFeeRules.refused(SessionFeeRefusalReason.correctedElsewhere);
    }
    final paid = confirmed
        .where((l) => l.id == line.id || l.correctsLineId == line.id)
        .fold<int>(0, (sum, l) => sum + l.feeMinor);
    final worth = line.basis == FeeBasis.share ? books.worthOf(line.sessionId!).minor : null;
    // the amount was reckoned from a worth that is no longer the one of now
    if (worth != null && change.worthMinor != null && change.worthMinor != worth) throw _linesChanged(s);
    final replaces = s.lines.any((l) => l.correctsLineId == line.id);
    if (change.feeMinor == paid && !(replaces && worth != null)) {
      throw InMemoryFeeRules.refused(SessionFeeRefusalReason.nothingToCorrect);
    }
    s.lines.removeWhere((l) => l.correctsLineId == line.id);
    // a worth that is again what was paid for takes the correction off
    if (change.feeMinor == paid) return;
    s.lines.add(
        SessionFeeLine(
          id: 'fee-line-${store.next++}',
          kind: FeeLineKind.correction,
          sessionId: line.sessionId,
          practitionerId: line.practitionerId,
          practitionerName: line.practitionerName,
          serviceId: line.serviceId,
          serviceName: line.serviceName,
          day: line.day,
          startsAt: line.startsAt,
          minutes: line.minutes,
          feeMinor: change.feeMinor - paid,
          worthMinor: worth,
          label: change.label.trim(),
          correctsLineId: line.id,
        ),
      );
  }

  /// The refusal of a command read from what the sessions of [s] no longer say.
  static PostgrestException _linesChanged(KeptFeeStatement s) => PostgrestException(
    message: 'the sessions changed since the statement was proposed',
    code: DkCode.dk409,
    details: jsonEncode({'revision': s.revision, 'reason': 'lines_changed'}),
  );

  /// Makes the bill of [s] and sends it to approval.
  Future<String> _makeBill(KeptFeeStatement s) async {
    if (!books.supplierNamed(s.supplierId)!.active) throw InMemoryFeeRules.refused(SessionFeeRefusalReason.supplierArchived);
    return books.bills.make(
      supplierId: s.supplierId,
      grossMinor: s.totalMinor,
      currency: books.currency,
      from: s.periodStart,
    );
  }

  @override
  Future<FeeAnswer> confirm(
    String workspaceId, {
    required String statementId,
    required int revision,
    required String requestId,
    FeeConfirmation how = const FeeConfirmation(),
  }) => once(requestId, () async {
    final s = _hold(statementId);
    final document = s.documentId == null ? null : await books.bills.bill(s.documentId!);
    if (s.confirmed) {
      if (how.replaceRejected && makesBill(s.supplierId) && (document?.dead ?? false)) {
        s
          ..documentId = await _makeBill(s)
          ..generated = true
          ..invoiceId = null
          ..acceptedDifferenceMinor = null
          ..revision += 1;
      }
      return _done(s);
    }
    _readAt(s, revision);
    _confirmable(s, leaveOpen: how.leaveOpen);
    if (document != null) {
      if (document.dead) throw InMemoryFeeRules.refused(SessionFeeRefusalReason.invoiceNotLive);
      final difference = document.grossMinor - s.totalMinor;
      if (difference != s.acceptedDifferenceMinor) {
        if (await _asked(s, document, how.acceptDifferenceMinor) case final question?) return question;
      }
      s.acceptedDifferenceMinor = difference == 0 ? null : difference;
    } else if (makesBill(s.supplierId) && s.totalMinor > 0) {
      s
        ..documentId = await _makeBill(s)
        ..generated = true;
    }
    s
      ..confirmed = true
      ..confirmedAt = books.today()
      ..revision += 1;
    return _done(s);
  });

  /// The question about the difference between [bill] and [s]; null when there is none, or the person [accepted] it.
  Future<FeeAnswer?> _asked(KeptFeeStatement s, SessionFeeBill bill, int? accepted) async {
    final difference = bill.grossMinor - s.totalMinor;
    if (difference == 0 || difference == accepted) return null;
    return FeeAnswer(
      statement: await _read(s),
      difference: FeeDifference(statementMinor: s.totalMinor, invoice: bill, differenceMinor: difference),
    );
  }

  /// Refuses a statement that cannot be confirmed as it is.
  void _confirmable(KeptFeeStatement s, {required bool leaveOpen}) {
    if (s.periodEnd.isAfter(books.today())) {
      throw InMemoryFeeRules.refused(SessionFeeRefusalReason.periodRunning, {'period_end': isoDay(s.periodEnd)});
    }
    // a session closed or a rule set since the lines were read: refused, and the lines stay as they were read
    if (refreshFeeLines(books, keptRules, s, keptStatements, dryRun: true)) {
      throw _linesChanged(s);
    }
    final open = feeSessionsToSettle(books, keptRules, s, keptStatements).length;
    if (open > 0 && !leaveOpen) throw InMemoryFeeRules.refused(SessionFeeRefusalReason.toSettle, {'count': open});
    final total = s.totalMinor;
    if (total < 0) throw InMemoryFeeRules.refused(SessionFeeRefusalReason.negativeTotal, {'total_minor': total});
  }

  /// The bill [purchaseId] as an invoice for [s]; refused when it cannot be one.
  Future<SessionFeeBill> _invoiceFor(KeptFeeStatement s, String purchaseId) async {
    final invoice = await books.bills.bill(purchaseId);
    if (invoice == null || (purchaseId == s.documentId && s.generated)) {
      throw InMemoryFeeRules.refused(SessionFeeRefusalReason.invoiceUnknown);
    }
    if (await books.bills.supplierOf(purchaseId) != s.supplierId) {
      throw InMemoryFeeRules.refused(SessionFeeRefusalReason.invoiceOtherSupplier);
    }
    if (invoice.dead) throw InMemoryFeeRules.refused(SessionFeeRefusalReason.invoiceNotLive);
    if (keptStatements.any((x) => x.documentId == purchaseId || x.invoiceId == purchaseId)) {
      throw InMemoryFeeRules.refused(SessionFeeRefusalReason.invoiceLinked);
    }
    if (invoice.currency != books.currency) throw InMemoryFeeRules.refused(SessionFeeRefusalReason.invoiceCurrency);
    if (invoice.grossMinor <= 0) throw InMemoryFeeRules.refused(SessionFeeRefusalReason.amount);
    return invoice;
  }

  /// What becomes of the bill [document] of [s] when [invoice] is linked, asked before anything is written.
  Future<_BillFate> _fateOf(KeptFeeStatement s, SessionFeeBill? document, SessionFeeBill invoice) async {
    if (document == null || document.dead) return _BillFate.none;
    if (document.state != 'approved') return s.generated ? _BillFate.cancelled : _BillFate.none;
    if (!s.generated) throw InMemoryFeeRules.refused(SessionFeeRefusalReason.documentApproved);
    final settled = await books.bills.settled(document.purchaseId);
    // credited in full, or never owed: the invoice takes its place and nothing is left to turn round
    if (settled == null || (settled.paidMinor == 0 && settled.creditedMinor >= document.grossMinor)) return _BillFate.none;
    if (settled.paidMinor != 0 || settled.creditedMinor != 0) return _BillFate.stays;
    if (!books.approvesExpenses()) throw InMemoryFeeRules.refused(SessionFeeRefusalReason.withdrawalRight);
    await books.bills.requireGivingWay(document.purchaseId, invoiceId: invoice.purchaseId);
    return _BillFate.givesWay;
  }

  /// Files [invoice] beside the approved bill [document], which stays what is owed: one of what is left of it only.
  Future<void> _fileBeside(SessionFeeBill document, SessionFeeBill invoice) async {
    if (invoice.state == 'approved') throw InMemoryFeeRules.refused(SessionFeeRefusalReason.twoPayables);
    if (await books.bills.statesTax(invoice.purchaseId)) throw InMemoryFeeRules.refused(SessionFeeRefusalReason.approvedWithoutTax);
    final credited = (await books.bills.settled(document.purchaseId))?.creditedMinor ?? 0;
    if (invoice.grossMinor != document.grossMinor - credited) {
      throw InMemoryFeeRules.refused(SessionFeeRefusalReason.approvedOtherAmount, {
        'owed_minor': document.grossMinor - credited,
        'invoice_minor': invoice.grossMinor,
      });
    }
    await books.bills.withdraw(invoice.purchaseId);
  }

  @override
  Future<FeeAnswer> linkInvoice(
    String workspaceId, {
    required String statementId,
    required String purchaseId,
    required String requestId,
    int? acceptDifferenceMinor,
  }) => once(requestId, () async {
    final s = _hold(statementId);
    if (s.invoiceId == purchaseId) return _done(s);
    final invoice = await _invoiceFor(s, purchaseId);
    final document = s.documentId == null ? null : await books.bills.bill(s.documentId!);
    final difference = invoice.grossMinor - s.totalMinor;
    final fate = await _fateOf(s, document, invoice);
    if (fate == _BillFate.stays) {
      await _fileBeside(document!, invoice);
    } else {
      if (await _asked(s, invoice, acceptDifferenceMinor) case final question?) return question;
      if (fate == _BillFate.cancelled) await books.bills.withdraw(document!.purchaseId);
      if (fate == _BillFate.givesWay) await books.bills.giveWay(document!.purchaseId, invoiceId: purchaseId);
      s
        ..documentId = purchaseId
        ..generated = false;
    }
    s
      ..invoiceId = purchaseId
      ..acceptedDifferenceMinor = difference == 0 ? null : difference
      ..revision += 1;
    return _done(s);
  });

  @override
  Future<List<MyFeeStatement>> mine(String workspaceId) async => [
    for (final s in [...keptStatements]..sort((a, b) => b.periodStart.compareTo(a.periodStart)))
      if (s.confirmed)
        if ([
              for (final l in s.lines)
                if (books.myPractitionerIds().contains(l.practitionerId)) l,
            ]
            case final own when own.isNotEmpty)
          MyFeeStatement(
            id: s.id,
            periodStart: s.periodStart,
            periodEnd: s.periodEnd,
            currency: books.currency,
            confirmedAt: s.confirmedAt,
            totalMinor: own.fold(0, (sum, l) => sum + l.feeMinor),
            lines: own,
          ),
  ];
}
