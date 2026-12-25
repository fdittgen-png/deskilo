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
import 'in_memory_fee_worth.dart';

/// The [SessionFeePort] of the Demo and the tests.
class InMemorySessionFees implements SessionFeePort {
  /// The fees of [books], starting with [rules], or going on with what [store] holds.
  InMemorySessionFees(this.books, {List<SessionFeeRule> rules = const [], this.mayRead = true, SessionFeeStore? store})
    : _store = store ?? SessionFeeStore(rules);

  /// The business the fees are about.
  final FeeBooks books;

  /// Whether the signed-in person manages the purchases and reads the finances; a teacher reads only [mine].
  bool mayRead;

  final SessionFeeStore _store;

  List<SessionFeeRule> get _rules => _store.rules;
  List<KeptFeeStatement> get _statements => _store.statements;
  Map<String, Object> get _answered => _store.answered;

  /// A refusal as the server words it: [reason] in its detail, with what else it says ([more]).
  static PostgrestException _refused(SessionFeeRefusalReason reason, [Map<String, Object?> more = const {}]) =>
      PostgrestException(
        message: reason.name,
        code: DkCode.dko18,
        details: jsonEncode({'reason': reason.wire, ...more}),
      );

  /// What the teachers of the session [sessionId] earn for it together; null when there is no fee to say, and for whoever
  /// may not read the fees.
  ({int minor, String currency})? classFee(String sessionId) =>
      mayRead ? feeOfClass(books, _rules, _statements, sessionId) : null;

  void _authorize() {
    if (!mayRead) throw const PostgrestException(message: 'fees are not for this person', code: DkCode.dkn01);
  }

  /// Answers [requestId] as before, or does [act] once.
  Future<T> _once<T extends Object>(String requestId, Future<T> Function() act) async {
    _authorize();
    final before = _answered[requestId];
    if (before != null) return before as T;
    final answer = await act();
    // a difference did nothing: the same request may come again with the decision
    if (answer is! FeeAnswer || answer.difference == null) _answered[requestId] = answer;
    return answer;
  }

  /// [rule] with the last day a confirmed statement paid with it.
  SessionFeeRule _withUse(SessionFeeRule rule) {
    DateTime? last;
    for (final s in _statements.where((s) => s.confirmed)) {
      for (final l in s.lines.where((l) => s.ruleOf[l.id] == rule.id)) {
        if (last == null || l.day!.isAfter(last)) last = l.day;
      }
    }
    return SessionFeeRule(
      id: rule.id,
      engagementId: rule.engagementId,
      practitionerId: rule.practitionerId,
      serviceId: rule.serviceId,
      serviceName: rule.serviceId == null ? null : books.serviceNames[rule.serviceId],
      basis: rule.basis,
      amountMinor: rule.amountMinor,
      sharePoints: rule.sharePoints,
      currency: rule.currency,
      validFrom: rule.validFrom,
      validUntil: rule.validUntil,
      usedUntil: last,
    );
  }

  @override
  Future<List<SessionFeeRule>> rules(String workspaceId, {String? practitionerId}) async {
    _authorize();
    return [
      for (final r in _rules)
        if (practitionerId == null || r.practitionerId == practitionerId) _withUse(r),
    ]..sort((a, b) => a.validFrom.compareTo(b.validFrom));
  }

  @override
  Future<SessionFeeRule> saveRule(String workspaceId, SessionFeeRuleDraft draft, {required String requestId}) =>
      _once(requestId, () async {
        final held = [for (final r in _rules) _withUse(r)];
        final changed = held.where((r) => r.id == draft.id).firstOrNull;
        if (draft.id != null && changed == null) throw _refused(SessionFeeRefusalReason.ruleUnknown);
        final engagement = books.engagements().where((e) => e.id == draft.engagementId).firstOrNull;
        if (engagement == null) throw _refused(SessionFeeRefusalReason.engagementUnknown);
        if (!engagement.kind.namesSupplier) throw _refused(SessionFeeRefusalReason.engagementNotFreelance);
        final service = draft.serviceId;
        if (service != null && !engagement.covers(service)) throw _refused(SessionFeeRefusalReason.serviceUnknown);
        if (draft.basis == null) throw _refused(SessionFeeRefusalReason.basis);
        final used = changed?.usedUntil;
        if (used != null &&
            (jsonEncode(draft.toJson()) != jsonEncode(changed!.endingOn(draft.validUntil).toJson()) ||
                (draft.validUntil?.isBefore(changed.earliestEnd) ?? false))) {
          throw _refused(SessionFeeRefusalReason.ruleUsed, {'used_until': isoDay(used)});
        }
        switch (feeRuleProblem(draft, held)) {
          case FeeRuleProblem.amount:
            throw _refused(SessionFeeRefusalReason.amount);
          case FeeRuleProblem.share:
            throw _refused(SessionFeeRefusalReason.share);
          case FeeRuleProblem.start || FeeRuleProblem.end:
            throw _refused(SessionFeeRefusalReason.dates);
          case FeeRuleProblem.overlap:
            throw _refused(SessionFeeRefusalReason.ruleOverlap);
          case null:
        }
        final rule = SessionFeeRule(
          id: draft.id ?? 'fee-rule-${_store.next++}',
          engagementId: engagement.id,
          practitionerId: engagement.practitionerId,
          serviceId: service,
          basis: draft.basis,
          amountMinor: draft.basis == FeeBasis.share ? 0 : draft.amountMinor!,
          sharePoints: draft.basis == FeeBasis.share ? draft.sharePoints : null,
          currency: used == null ? books.currency : changed!.currency,
          validFrom: draft.validFrom!,
          validUntil: draft.validUntil,
        );
        _rules
          ..removeWhere((r) => r.id == rule.id)
          ..add(rule);
        return _withUse(rule);
      });

  @override
  Future<void> removeRule(String workspaceId, String ruleId, {required String requestId}) => _once(requestId, () async {
    final rule = _rules.where((r) => r.id == ruleId).firstOrNull;
    if (rule == null) throw _refused(SessionFeeRefusalReason.ruleUnknown);
    if (_withUse(rule).usedUntil case final used?) {
      throw _refused(SessionFeeRefusalReason.ruleUsed, {'used_until': isoDay(used)});
    }
    _rules.remove(rule);
    // the lines of a proposal made with it are made again without it
    for (final s in _statements.where((s) => !s.confirmed)) {
      final before = s.lines.length;
      s.lines.removeWhere((l) => s.ruleOf[l.id] == ruleId);
      if (s.lines.length != before) s.revision++;
    }
    return true;
  });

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
      toSettle: feeSessionsToSettle(books, _rules, s, _statements),
      worthChanged: feeWorthChanges(books, s, _statements),
      document: document,
      generated: s.generated,
      invoice: invoice,
      differenceMinor: invoice == null ? null : invoice.grossMinor - s.totalMinor,
      acceptedDifferenceMinor: s.acceptedDifferenceMinor,
    );
  }

  Future<FeeAnswer> _done(KeptFeeStatement s) async => FeeAnswer(statement: await _read(s));

  @override
  Future<FeeStatementsRead> statements(String workspaceId, {DateTime? day, String? supplierId}) async {
    _authorize();
    if (day == null && supplierId == null) throw _refused(SessionFeeRefusalReason.periodMissing);
    final found = [
      for (final s in _statements)
        if ((day == null || s.holds(day)) && (supplierId == null || s.supplierId == supplierId)) s,
    ]..sort((a, b) => b.periodStart.compareTo(a.periodStart));
    return FeeStatementsRead(
      statements: [for (final s in found) await _read(s)],
      suppliers: books.suppliersWithTeachers(),
    );
  }

  KeptFeeStatement _hold(String id) =>
      _statements.where((s) => s.id == id).firstOrNull ?? (throw _refused(SessionFeeRefusalReason.statementUnknown));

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
  }) => _once(requestId, () async {
    if (books.supplierNamed(supplierId) == null) throw _refused(SessionFeeRefusalReason.supplierUnknown);
    if (books.suppliersWithTeachers().every((s) => s.id != supplierId)) {
      throw _refused(SessionFeeRefusalReason.supplierWithoutTeacher);
    }
    final start = DateTime(day.year, day.month);
    if (start.isAfter(books.today())) throw _refused(SessionFeeRefusalReason.periodFuture);
    final held = _statements.where((s) => s.supplierId == supplierId && s.periodStart == start).firstOrNull;
    final s = held ?? KeptFeeStatement(id: 'fee-statement-${_store.next++}', supplierId: supplierId, periodStart: start);
    if (held == null) _statements.add(s);
    if (!s.confirmed) refreshFeeLines(books, _rules, s, _statements);
    return _done(s);
  });

  @override
  Future<FeeAnswer> changeLine(
    String workspaceId, {
    required String statementId,
    required int revision,
    required FeeLineChange change,
    required String requestId,
  }) => _once(requestId, () async {
    final s = _hold(statementId);
    if (s.confirmed) throw _refused(SessionFeeRefusalReason.statementConfirmed);
    _readAt(s, revision);
    switch (change) {
      case LineTakenBack(:final lineId):
        final before = s.lines.length;
        s.lines.removeWhere((l) => l.id == lineId && l.kind != FeeLineKind.session);
        if (s.lines.length == before) throw _refused(SessionFeeRefusalReason.lineUnknown);
      case AdjustmentChange(:final label, :final amountMinor, :final practitionerId):
        _label(label);
        if (amountMinor == 0) throw _refused(SessionFeeRefusalReason.amount);
        final teachers = books.teachersOf(s.supplierId);
        if (practitionerId != null && !teachers.contains(practitionerId)) {
          throw _refused(SessionFeeRefusalReason.teacherUnknown);
        }
        // with one teacher there is nobody else it can be about
        final teacher = practitionerId ?? (teachers.length == 1 ? teachers.single : null);
        s.lines.add(
          SessionFeeLine(
            id: 'fee-line-${_store.next++}',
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
    if (length == 0 || length > feeLabelMaxLength) throw _refused(SessionFeeRefusalReason.label);
  }

  /// Writes on [s] what the confirmed session line of [change] is short of, or was paid too much.
  void _correct(KeptFeeStatement s, CorrectionChange change) {
    _label(change.label);
    if (change.feeMinor < 0) throw _refused(SessionFeeRefusalReason.amount);
    final confirmed = [
      for (final x in _statements)
        if (x.confirmed && x.supplierId == s.supplierId) ...x.lines,
    ];
    final line = confirmed.where((l) => l.id == change.lineId && l.kind == FeeLineKind.session).firstOrNull;
    if (line == null) throw _refused(SessionFeeRefusalReason.lineUnknown);
    if (_statements.any((x) => !x.confirmed && x != s && x.lines.any((l) => l.correctsLineId == line.id))) {
      throw _refused(SessionFeeRefusalReason.correctedElsewhere);
    }
    final paid = confirmed
        .where((l) => l.id == line.id || l.correctsLineId == line.id)
        .fold<int>(0, (sum, l) => sum + l.feeMinor);
    final worth = line.basis == FeeBasis.share ? books.worthOf(line.sessionId!).minor : null;
    // the amount was reckoned from a worth that is no longer the one of now
    if (worth != null && change.worthMinor != null && change.worthMinor != worth) throw _linesChanged(s);
    final replaces = s.lines.any((l) => l.correctsLineId == line.id);
    if (change.feeMinor == paid && !(replaces && worth != null)) {
      throw _refused(SessionFeeRefusalReason.nothingToCorrect);
    }
    s.lines.removeWhere((l) => l.correctsLineId == line.id);
    // a worth that is again what was paid for takes the correction off
    if (change.feeMinor == paid) return;
    s.lines.add(
        SessionFeeLine(
          id: 'fee-line-${_store.next++}',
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
    if (!books.supplierNamed(s.supplierId)!.active) throw _refused(SessionFeeRefusalReason.supplierArchived);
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
  }) => _once(requestId, () async {
    final s = _hold(statementId);
    final document = s.documentId == null ? null : await books.bills.bill(s.documentId!);
    if (s.confirmed) {
      if (how.replaceRejected && books.generates() && (document?.dead ?? false)) {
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
      if (document.dead) throw _refused(SessionFeeRefusalReason.invoiceNotLive);
      final difference = document.grossMinor - s.totalMinor;
      if (difference != s.acceptedDifferenceMinor) {
        if (await _asked(s, document, how.acceptDifferenceMinor) case final question?) return question;
      }
      s.acceptedDifferenceMinor = difference == 0 ? null : difference;
    } else if (books.generates() && s.totalMinor > 0) {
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
      throw _refused(SessionFeeRefusalReason.periodRunning, {'period_end': isoDay(s.periodEnd)});
    }
    // a session closed or a rule set since the lines were read: refused, and the lines stay as they were read
    if (refreshFeeLines(books, _rules, s, _statements, dryRun: true)) {
      throw _linesChanged(s);
    }
    final open = feeSessionsToSettle(books, _rules, s, _statements).length;
    if (open > 0 && !leaveOpen) throw _refused(SessionFeeRefusalReason.toSettle, {'count': open});
    final total = s.totalMinor;
    if (total < 0) throw _refused(SessionFeeRefusalReason.negativeTotal, {'total_minor': total});
  }

  /// The bill [purchaseId] as an invoice for [s]; refused when it cannot be one.
  Future<SessionFeeBill> _invoiceFor(KeptFeeStatement s, String purchaseId) async {
    final invoice = await books.bills.bill(purchaseId);
    if (invoice == null || (purchaseId == s.documentId && s.generated)) {
      throw _refused(SessionFeeRefusalReason.invoiceUnknown);
    }
    if (await books.bills.supplierOf(purchaseId) != s.supplierId) {
      throw _refused(SessionFeeRefusalReason.invoiceOtherSupplier);
    }
    if (invoice.dead) throw _refused(SessionFeeRefusalReason.invoiceNotLive);
    if (_statements.any((x) => x.documentId == purchaseId || x.invoiceId == purchaseId)) {
      throw _refused(SessionFeeRefusalReason.invoiceLinked);
    }
    if (invoice.currency != books.currency) throw _refused(SessionFeeRefusalReason.invoiceCurrency);
    if (invoice.grossMinor <= 0) throw _refused(SessionFeeRefusalReason.amount);
    return invoice;
  }

  /// Files [invoice] beside the approved bill [document], which stays what is owed: one of its amount only.
  Future<void> _fileBeside(KeptFeeStatement s, SessionFeeBill document, SessionFeeBill invoice) async {
    if (!s.generated) throw _refused(SessionFeeRefusalReason.documentApproved);
    if (invoice.state == 'approved') throw _refused(SessionFeeRefusalReason.twoPayables);
    if (await books.bills.statesTax(invoice.purchaseId)) throw _refused(SessionFeeRefusalReason.approvedWithoutTax);
    if (invoice.grossMinor != document.grossMinor) throw _refused(SessionFeeRefusalReason.approvedOtherAmount);
    await books.bills.withdraw(invoice.purchaseId);
  }

  @override
  Future<FeeAnswer> linkInvoice(
    String workspaceId, {
    required String statementId,
    required String purchaseId,
    required String requestId,
    int? acceptDifferenceMinor,
  }) => _once(requestId, () async {
    final s = _hold(statementId);
    if (s.invoiceId == purchaseId) return _done(s);
    final invoice = await _invoiceFor(s, purchaseId);
    final document = s.documentId == null ? null : await books.bills.bill(s.documentId!);
    final difference = invoice.grossMinor - s.totalMinor;
    if (document != null && document.state == 'approved') {
      await _fileBeside(s, document, invoice);
    } else {
      if (await _asked(s, invoice, acceptDifferenceMinor) case final question?) return question;
      if (s.generated && document != null && !document.dead) await books.bills.withdraw(document.purchaseId);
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
    for (final s in [..._statements]..sort((a, b) => b.periodStart.compareTo(a.periodStart)))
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
