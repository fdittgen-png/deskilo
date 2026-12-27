// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The fee rules kept in memory, under the rules the server applies: a rule that paid is ended and never changed, and the
// choice about a supplier's bills is saved with a rule. The statements stand on it ([InMemorySessionFees]).
import 'dart:convert' show jsonEncode;

import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show isoDay;
import 'package:meta/meta.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import '../../../core/codes/dk_code.dart';
import '../domain/session_fee_on_confirm.dart';
import '../domain/session_fee_port.dart';
import '../domain/session_fee_refusal.dart';
import '../domain/session_fee_rules.dart';
import '../domain/session_fee_statements.dart';
import 'in_memory_fee_books.dart';
import 'in_memory_fee_lines.dart';

/// The part of the [SessionFeePort] in memory that keeps the rules, with what every command in memory needs.
abstract class InMemoryFeeRules implements SessionFeePort {
  InMemoryFeeRules(this.books, this.store, {this.mayRead = true});

  /// The business the fees are about.
  final FeeBooks books;

  /// Whether the signed-in person manages the purchases and reads the finances; a teacher reads only [mine].
  bool mayRead;

  /// What is kept: the rules, the statements and the answers given.
  @protected
  final SessionFeeStore store;

  @protected
  List<SessionFeeRule> get keptRules => store.rules;
  @protected
  List<KeptFeeStatement> get keptStatements => store.statements;

  /// A refusal as the server words it: [reason] in its detail, with what else it says ([more]).
  @protected
  static PostgrestException refused(SessionFeeRefusalReason reason, [Map<String, Object?> more = const {}]) =>
      PostgrestException(
        message: reason.name,
        code: DkCode.dko18,
        details: jsonEncode({'reason': reason.wire, ...more}),
      );

  /// Refuses whoever may not read the fees.
  @protected
  void authorize() {
    if (!mayRead) throw const PostgrestException(message: 'fees are not for this person', code: DkCode.dkn01);
  }

  /// Answers [requestId] as before, or does [act] once.
  @protected
  Future<T> once<T extends Object>(String requestId, Future<T> Function() act) async {
    authorize();
    final before = store.answered[requestId];
    if (before != null) return before as T;
    final answer = await act();
    // a difference did nothing: the same request may come again with the decision
    if (answer is! FeeAnswer || answer.difference == null) store.answered[requestId] = answer;
    return answer;
  }

  /// Whether a confirmed statement of [supplierId] writes a bill: the choice of the supplier, or the setting of the business.
  @protected
  bool makesBill(String supplierId) => switch (store.onConfirm[supplierId]) {
    null => books.generates(),
    final chosen => chosen == FeeOnConfirm.writeBill,
  };

  @override
  Future<SupplierFeeTerms> supplierTerms(String workspaceId, String supplierId) async {
    authorize();
    return SupplierFeeTerms(saved: store.onConfirm[supplierId], hasVatNumber: books.hasVatNumber(supplierId));
  }

  /// [rule] with the last day a confirmed statement paid with it.
  SessionFeeRule _withUse(SessionFeeRule rule) {
    DateTime? last;
    for (final s in keptStatements.where((s) => s.confirmed)) {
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
    authorize();
    return [
      for (final r in keptRules)
        if (practitionerId == null || r.practitionerId == practitionerId) _withUse(r),
    ]..sort((a, b) => a.validFrom.compareTo(b.validFrom));
  }

  @override
  Future<SessionFeeRule> saveRule(String workspaceId, SessionFeeRuleDraft draft, {required String requestId}) =>
      once(requestId, () async {
        final held = [for (final r in keptRules) _withUse(r)];
        final changed = held.where((r) => r.id == draft.id).firstOrNull;
        if (draft.id != null && changed == null) throw refused(SessionFeeRefusalReason.ruleUnknown);
        final engagement = books.engagements().where((e) => e.id == draft.engagementId).firstOrNull;
        if (engagement == null) throw refused(SessionFeeRefusalReason.engagementUnknown);
        if (!engagement.kind.namesSupplier) throw refused(SessionFeeRefusalReason.engagementNotFreelance);
        final service = draft.serviceId;
        if (service != null && !engagement.covers(service)) throw refused(SessionFeeRefusalReason.serviceUnknown);
        if (draft.basis == null) throw refused(SessionFeeRefusalReason.basis);
        final used = changed?.usedUntil;
        if (used != null &&
            // the choice for the supplier is no part of the rule
            (jsonEncode(draft.toJson()..remove('fee_on_confirm')) != jsonEncode(changed!.endingOn(draft.validUntil).toJson()) ||
                (draft.validUntil?.isBefore(changed.earliestEnd) ?? false))) {
          throw refused(SessionFeeRefusalReason.ruleUsed, {'used_until': isoDay(used)});
        }
        switch (feeRuleProblem(draft, held)) {
          case FeeRuleProblem.amount:
            throw refused(SessionFeeRefusalReason.amount);
          case FeeRuleProblem.share:
            throw refused(SessionFeeRefusalReason.share);
          case FeeRuleProblem.start || FeeRuleProblem.end:
            throw refused(SessionFeeRefusalReason.dates);
          case FeeRuleProblem.overlap:
            throw refused(SessionFeeRefusalReason.ruleOverlap);
          case null:
        }
        final rule = SessionFeeRule(
          id: draft.id ?? 'fee-rule-${store.next++}',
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
        keptRules
          ..removeWhere((r) => r.id == rule.id)
          ..add(rule);
        if ((draft.onConfirm, engagement.supplierId) case (final chosen?, final supplier?)) store.onConfirm[supplier] = chosen;
        return _withUse(rule);
      });

  @override
  Future<void> removeRule(String workspaceId, String ruleId, {required String requestId}) => once(requestId, () async {
    final rule = keptRules.where((r) => r.id == ruleId).firstOrNull;
    if (rule == null) throw refused(SessionFeeRefusalReason.ruleUnknown);
    if (_withUse(rule).usedUntil case final used?) {
      throw refused(SessionFeeRefusalReason.ruleUsed, {'used_until': isoDay(used)});
    }
    keptRules.remove(rule);
    // the lines of a proposal made with it are made again without it
    for (final s in keptStatements.where((s) => !s.confirmed)) {
      final before = s.lines.length;
      s.lines.removeWhere((l) => s.ruleOf[l.id] == ruleId);
      if (s.lines.length != before) s.revision++;
    }
    return true;
  });
}
