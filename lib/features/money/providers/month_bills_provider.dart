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

/// One person's month: [line] is what of it is still to invoice, null when nothing is. A bill that was not [checked]
/// could not be read, and never means "nothing to bill".
typedef MonthBill = ({bool checked, ({int totalCents, InvoiceKind kind})? line});

/// The sign that an entry of an account or a booking changed, which can change a bill: it holds nothing and is renewed
/// by the change feed and by this app's own writes. Who reads it asks nothing of the server.
final billedChangeProvider = Provider<Object>((ref) => Object(), name: 'billedChangeProvider');

/// A bill asked for: the part of the month it is of, the [billedChangeProvider] of that moment, and its answer.
typedef _KeptBill = ({InvoiceKind kind, Object sign, Future<MonthBill> bill});

/// What [MonthBills] keeps. It starts empty again when the business changes or changes may have been missed; a request
/// still under way then answers into the one before, which nobody reads any more.
class MonthBillsKept {
  final Map<String, _KeptBill> _bills = {};
  DateTime? _askedAt;

  /// When the server was last asked for a bill of the month, null while it never was.
  DateTime? get askedAt => _askedAt;

  /// Whether a kept bill was asked for under another [billedChangeProvider] than [sign]: something it is made of may
  /// have changed since.
  bool changedSince(Object sign) => _bills.values.any((b) => b.sign != sign);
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
    for (final MapEntry(key: id, value: kind) in left.entries) {
      if (kind == null) {
        kept._bills.remove(id);
      } else if (kept._bills[id]?.kind != kind) {
        missing[id] = kind;
      }
    }
    if (missing.isNotEmpty) {
      kept._askedAt = ref.read(clockProvider).now();
      final sign = ref.read(billedChangeProvider);
      final queries = ref.read(invoiceQueriesProvider);
      var before = Future<void>.value();
      final ids = missing.keys.toList();
      for (var at = 0; at < ids.length; at += monthPreviewBatch) {
        final batch = {for (final id in ids.skip(at).take(monthPreviewBatch)) id: missing[id]!};
        final answer = before.then((_) => _ask(queries, batch));
        before = answer;
        for (final MapEntry(key: id, value: kind) in batch.entries) {
          kept._bills[id] = (kind: kind, sign: sign, bill: answer.then((bills) => bills[id]!));
        }
      }
    }
    // Taken before the first wait: a person forgotten meanwhile is still answered here.
    final bills = {
      for (final MapEntry(key: id, value: kind) in left.entries)
        if (kind != null) id: kept._bills[id]!.bill,
    };
    return {for (final MapEntry(key: id, value: bill) in bills.entries) id: await bill};
  }

  /// One request for the people of [batch]. Never throws: a failure is an answer too, so it is not repeated behind the
  /// person's back.
  Future<Map<String, MonthBill>> _ask(InvoiceQueries queries, Map<String, InvoiceKind> batch) async {
    try {
      final month = await queries.previewMonth(workspaceId: workspaceId, period: period, memberIds: [...batch.keys]);
      if (month.failed.isNotEmpty) {
        TraceLogger.instance.warn('invoicing', 'overview: ${month.failed.length} of ${batch.length} bills failed');
      }
      return {
        for (final MapEntry(key: id, value: kind) in batch.entries)
          id: (checked: !month.failed.contains(id), line: _lineOf(month.bills[id], kind)),
      };
    } on Object catch (e, st) {
      TraceLogger.instance.warn('invoicing', 'overview: the bills of the month failed', error: e, stackTrace: st);
      return {for (final id in batch.keys) id: (checked: false, line: null)};
    }
  }

  /// What of [bill] is still to invoice, by the server's rule: a month whose subscription went ahead still lists its
  /// usage, and never proposes the subscription again.
  static ({int totalCents, InvoiceKind kind})? _lineOf(InvoicePreview? bill, InvoiceKind kind) {
    final lines = [for (final l in bill?.lines ?? const <InvoiceLine>[]) if (lineBelongsTo(l, kind)) l];
    if (bill == null || lines.isEmpty) return null;
    return (
      totalCents: kind == InvoiceKind.full ? bill.totalCents : lines.fold<int>(0, (sum, l) => sum + l.amountCents + l.taxCents),
      kind: kind,
    );
  }

  /// Drops the bills of [memberIds]: the next [read] asks for them.
  void forget(Iterable<String> memberIds) => memberIds.forEach(state._bills.remove);

  /// Drops every bill asked for before the last change.
  void forgetChanged() {
    final sign = ref.read(billedChangeProvider);
    state._bills.removeWhere((_, b) => b.sign != sign);
  }
}
