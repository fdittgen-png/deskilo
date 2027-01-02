// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The bills of a month as they were last read, person by person. The invoicing overview is made again at every change of
// the archive, on every page that counts work, while a bill is dear to compute: so it asks here, and the server is asked
// only for the people whose answer is missing, all of them in one request.
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart' show Provider;
import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../../../core/time/clock.dart';
import '../../../core/trace/trace_logger.dart';
import '../domain/invoice_queries.dart';
import '../domain/invoicing_wizard.dart';
import 'money_queries_providers.dart';
import 'money_workspace_seam.dart';

part 'month_bills_provider.g.dart';

/// One person's month: [line] is what of it is still to invoice, null when nothing is; its chargesCents leave out the
/// credits that take its total down. A bill that was not [checked]
/// could not be read, and never means "nothing to bill".
typedef MonthBill = ({bool checked, ({int totalCents, int chargesCents, InvoiceKind kind})? line});

/// The sign that an entry of an account or a booking changed, which can change a bill: it holds nothing and is renewed
/// by the change feed and by this app's own writes. Who reads it asks nothing of the server.
final billedChangeProvider = Provider<Object>((ref) => Object(), name: 'billedChangeProvider');

/// A bill asked for: the part of the month it is of, the [billedChangeProvider] of that moment, and its answer.
typedef _KeptBill = ({InvoiceKind kind, Object sign, Future<MonthBill> bill});

/// What a request answered: the bills of whoever it asked for, and who left, null when no answer came.
typedef _MonthAnswer = ({Map<String, MonthBill> bills, List<LeftMonth>? left});

/// Stands among the unread bills while nobody could say who left and still owes the month.
const leftUnread = 'left';

/// Who left, as a request for the month named them, with the [billedChangeProvider] of that moment; null people when no
/// answer came.
typedef _KeptLeft = ({Object sign, Future<List<LeftMonth>?> people});

/// What [MonthBills] keeps. It starts empty again when the business changes or changes may have been missed; a request
/// still under way then answers into the one before, which nobody reads any more.
class MonthBillsKept {
  final Map<String, _KeptBill> _bills = {};

  /// The people of the last [MonthBills.read], members all of them: one who is missing from the next may have left.
  Set<String> _members = {};

  /// Who left, null until a request named them or once that answer is old.
  _KeptLeft? _left;

  /// The part of the month that was to be invoiced for each of them when they were last read.
  final Map<String, InvoiceKind?> _leftParts = {};
  DateTime? _askedAt;

  /// When the server was last asked for a bill of the month, null while it never was.
  DateTime? get askedAt => _askedAt;

  /// Whether a kept bill was asked for under another [billedChangeProvider] than [sign]: something it is made of may
  /// have changed since.
  bool changedSince(Object sign) => _bills.values.any((b) => b.sign != sign) || (_left != null && _left!.sign != sign);
}

/// The bills of [period] in the business [workspaceId], each kept until another part of the month is left to invoice,
/// the business changes, changes may have been missed, or [forget] or [forgetChanged] drops it.
@Riverpod(keepAlive: true)
class MonthBills extends _$MonthBills {
  @override
  MonthBillsKept build(String workspaceId, String period) {
    // Registered for a change of business only: the key names the business asked for.
    currentWorkspaceId(ref).ignore();
    return MonthBillsKept();
  }

  /// The bills of the people of [left], each with the part of the month still to invoice; null for a person of whom
  /// nothing is left, who is not asked for and not answered.
  ///
  /// The people whose answer is missing are asked [monthPreviewBatch] at a time, one request after the other. A request
  /// that fails leaves its own people unchecked and is not repeated until they are forgotten.
  Future<Map<String, MonthBill>> read(Map<String, InvoiceKind?> left) async {
    final kept = state;
    final missing = <String, InvoiceKind>{};
    if (!left.keys.toSet().containsAll(kept._members)) kept._left = null;
    kept._members = left.keys.toSet();
    for (final MapEntry(key: id, value: kind) in left.entries) {
      if (kind == null) {
        kept._bills.remove(id);
      } else if (kept._bills[id]?.kind != kind) {
        missing[id] = kind;
      }
    }
    if (missing.isNotEmpty) {
      kept._askedAt = ref.read(realClockProvider).now();
      final sign = ref.read(billedChangeProvider);
      final queries = ref.read(invoiceQueriesProvider);
      var before = Future<void>.value();
      final answers = <Future<_MonthAnswer>>[];
      final ids = missing.keys.toList();
      for (var at = 0; at < ids.length; at += monthPreviewBatch) {
        final batch = {for (final id in ids.skip(at).take(monthPreviewBatch)) id: missing[id]!};
        final answer = before.then((_) => _ask(queries, batch));
        before = answer;
        answers.add(answer);
        for (final MapEntry(key: id, value: kind) in batch.entries) {
          kept._bills[id] = (kind: kind, sign: sign, bill: answer.then((month) => month.bills[id]!));
        }
      }
      _keepLeft(sign, answers);
    }
    // Taken before the first wait: a person forgotten meanwhile is still answered here.
    final bills = {
      for (final MapEntry(key: id, value: kind) in left.entries)
        if (kind != null) id: kept._bills[id]!.bill,
    };
    return {for (final MapEntry(key: id, value: bill) in bills.entries) id: await bill};
  }

  /// Keeps who left as the first of [answers] that came names them: each request names all of them.
  void _keepLeft(Object sign, List<Future<_MonthAnswer>> answers) {
    state._leftParts.clear();
    state._left = (sign: sign, people: Future.wait(answers).then((all) => all.map((a) => a.left).nonNulls.firstOrNull));
  }

  /// Who left and still owes the month, each with the bill of what [remainingOf] their invoices leaves; null when nobody
  /// could say. Called after [read], whose request names them too: one of its own is made only when no answer is kept,
  /// so also for a business without a member, or when an invoice of theirs changed what is left.
  Future<List<({LeftMonth person, MonthBill bill})>?> readLeft(InvoiceKind? Function(String memberId) remainingOf) async {
    final kept = state;
    if (kept._left == null) _askLeft();
    var people = await kept._left!.people;
    InvoiceKind? partOf(LeftMonth p) => remainingOfLeft(remainingOf(p.memberId), p.kind);
    // as for a member: another part of the month than before is a bill that is not known yet
    bool other(LeftMonth p) =>
        partOf(p) != null && kept._leftParts.containsKey(p.memberId) && kept._leftParts[p.memberId] != partOf(p);
    if (people != null && people.any(other)) {
      _askLeft();
      people = await kept._left!.people;
    }
    if (people == null) return null;
    return [
      for (final person in people)
        if (kept._leftParts[person.memberId] = partOf(person) case final kind?)
          (person: person, bill: (checked: person.bill != null, line: _lineOf(person.bill, kind))),
    ];
  }

  /// One request that asks for nobody by name, so only who left is answered.
  void _askLeft() {
    state._askedAt = ref.read(realClockProvider).now();
    _keepLeft(ref.read(billedChangeProvider), [_ask(ref.read(invoiceQueriesProvider), const {})]);
  }

  /// One request for the people of [batch]. Never throws: a failure is an answer too, so it is not repeated behind the
  /// person's back.
  Future<_MonthAnswer> _ask(InvoiceQueries queries, Map<String, InvoiceKind> batch) async {
    try {
      final month = await queries.previewMonth(workspaceId: workspaceId, period: period, memberIds: [...batch.keys]);
      final leftFailed = month.left.where((l) => l.bill == null).length;
      if (month.failed.isNotEmpty || leftFailed > 0) {
        TraceLogger.instance.warn(
          'invoicing',
          'overview: ${month.failed.length} of ${batch.length} bills failed, and $leftFailed of who left',
        );
      }
      return (
        bills: {
          for (final MapEntry(key: id, value: kind) in batch.entries)
            id: (checked: !month.failed.contains(id), line: _lineOf(month.bills[id], kind)),
        },
        left: month.left,
      );
    } on Object catch (e, st) {
      TraceLogger.instance.warn('invoicing', 'overview: the bills of the month failed', error: e, stackTrace: st);
      return (bills: {for (final id in batch.keys) id: (checked: false, line: null)}, left: null);
    }
  }

  /// What of [bill] is still to invoice, by the server's rule: a month whose subscription went ahead still lists its
  /// usage, and never proposes the subscription again.
  static ({int totalCents, int chargesCents, InvoiceKind kind})? _lineOf(InvoicePreview? bill, InvoiceKind kind) {
    if (bill == null) return null;
    final part = billPartOf(bill, kind);
    if (part.lines.isEmpty) return null;
    final charges = part.lines.where((l) => l.amountCents > 0).fold<int>(0, (sum, l) => sum + l.amountCents + l.taxCents);
    return (totalCents: part.totalCents, chargesCents: charges, kind: kind);
  }

  /// Drops the bills of [memberIds], members or who left: the next [read] asks for them.
  void forget(Iterable<String> memberIds) {
    memberIds.forEach(state._bills.remove);
    if (!state._members.containsAll(memberIds)) state._left = null;
  }

  /// Drops every bill asked for before the last change.
  void forgetChanged() {
    final sign = ref.read(billedChangeProvider);
    state._bills.removeWhere((_, b) => b.sign != sign);
    if (state._left?.sign != sign) state._left = null;
  }
}
