// SPDX-License-Identifier: AGPL-3.0-or-later
import 'dart:convert';

import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import '../../codes/dk_code.dart';

/// Refuses to close the books up to [to] while that day is not over, as the server does; [ofReturn]: the filing of a VAT
/// return would close them.
Never demoPeriodNotOver(DateTime to, {bool ofReturn = false}) => throw PostgrestException(
  message: ofReturn ? 'the period of this return has not ended' : 'a period that has not ended cannot be closed',
  code: DkCode.dkb09,
  details: jsonEncode({
    'reason': 'not_over',
    if (ofReturn) 'what': 'return',
    'from': isoDay(DateTime(to.year, to.month, to.day + 1)),
  }),
);

/// #2365 — the book periods in memory, with the server's rules the screen
/// shows: a period closes once, never overlaps another closed one, ends
/// before today, and reopens with a reason.
class FakeBookPeriodRepository implements BookPeriodRepository {
  FakeBookPeriodRepository({
    required this.today,
    Iterable<BookPeriod> periods = const [],
    Iterable<BookExport> exports = const [],
    this.actorMemberId,
    this.actorName = '',
  }) : periods = [...periods],
       exports = [...exports];

  final DateTime today;

  /// The member the server would name as the one who exported.
  final String? actorMemberId;

  /// The name the server would give of who closes a period.
  final String actorName;
  final List<BookPeriod> periods;
  final List<BookExport> exports;
  var _next = 1;

  /// Whether the books of [day] are closed, as the server's book_period_closed answers.
  bool closedOn(DateTime day) {
    final date = DateTime(day.year, day.month, day.day);
    return periods.any((p) => p.closed && !date.isBefore(p.from) && !date.isAfter(p.to));
  }

  @override
  Future<BookPeriodsOverview> fetch(String workspaceId) async =>
      BookPeriodsOverview(periods: [...periods], exports: [...exports]);

  /// Refuses a closing as the server does, with [reason] in the detail.
  Never _refuse(String reason, String message) =>
      throw PostgrestException(message: message, code: DkCode.dkb09, details: jsonEncode({'reason': reason}));

  @override
  Future<BookPeriod> close(String workspaceId, DateTime from, DateTime to) async {
    if (to.isBefore(from)) _refuse('backwards', 'the period ends before it starts');
    if (!bookPeriodIsOver(to, today)) demoPeriodNotOver(to);
    if (periods.any((p) => p.closed && !to.isBefore(p.from) && !from.isAfter(p.to))) {
      _refuse('overlap', 'part of this period is already closed');
    }
    final period = BookPeriod(
      id: 'demo-period-${_next++}',
      from: from,
      to: to,
      reason: BookPeriodReason.owner,
      closedAt: today,
      closedBy: actorName,
    );
    periods.add(period);
    return period;
  }

  @override
  Future<BookPeriod> reopen(String workspaceId, String periodId, String reason) async {
    final i = periods.indexWhere((p) => p.id == periodId);
    if (i < 0) throw StateError('unknown period');
    if (reason.trim().isEmpty) throw StateError('say why the period is reopened');
    final p = periods[i];
    return periods[i] = BookPeriod(
      id: p.id,
      from: p.from,
      to: p.to,
      reason: p.reason,
      reopenedAt: today,
      reopenReason: reason.trim(),
      closedAt: p.closedAt,
      closedBy: p.closedBy,
    );
  }

  @override
  Future<String?> recordExport(String workspaceId, BookExportRecord record) async {
    final closed = periods.any(
      (p) => p.closed && !record.from.isBefore(p.from) && !record.to.isAfter(p.to),
    );
    final id = 'demo-export-${_next++}';
    exports.insert(
      0,
      BookExport(
        id: id,
        formatId: record.formatId,
        from: record.from,
        to: record.to,
        sha256: record.sha256,
        byteCount: record.bytes,
        rowCount: record.rows,
        documentCount: record.documents,
        closedPeriod: closed,
        exportedAt: today,
        exportedByMemberId: actorMemberId,
      ),
    );
    return id;
  }

  @override
  Future<List<BookExport>> fetchExportLog(
    String workspaceId,
    DateTime from,
    DateTime to,
  ) async => [
    for (final e in exports.reversed)
      if (!e.from.isAfter(to) && !e.to.isBefore(from)) e,
  ];
}
