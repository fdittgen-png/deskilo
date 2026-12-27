// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The imported files as the server keeps them (`bank_statements`) and what an
// import did. Their movements are in bank_records.dart. Pure Dart.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';
import 'package:meta/meta.dart';

import 'bank_statement.dart';

/// One imported file.
@immutable
class StoredBankStatement {
  const StoredBankStatement({
    required this.id,
    required this.format,
    required this.account,
    required this.currency,
    required this.from,
    required this.to,
    required this.lineCount,
    required this.openCount,
    this.statementRef = '',
    this.fileName = '',
    this.sourceSha256 = '',
    this.openingCents,
    this.closingCents,
  });

  /// A row of `bank_statements_v1`; null when its file format is one this
  /// build does not know (#3913).
  static StoredBankStatement? fromJson(Object? json) {
    final r = JsonReader.of(json, context: 'bank');
    final format = r.string('format');
    final known = BankFileFormat.values.where((f) => f.name == format);
    if (known.isEmpty) return null;
    return StoredBankStatement(
      id: r.string('id'),
      format: known.first,
      account: r.string('account'),
      currency: r.string('currency'),
      from: _day(r, 'period_from'),
      to: _day(r, 'period_to'),
      lineCount: r.integer('lines'),
      openCount: r.integer('open'),
      statementRef: r.stringOr('statement_ref'),
      fileName: r.stringOr('file_name'),
      sourceSha256: r.stringOr('source_sha256'),
      openingCents: r.intOrNull('opening_cents'),
      closingCents: r.intOrNull('closing_cents'),
    );
  }

  final String id;
  final BankFileFormat format;
  final String account;
  final String currency;
  final DateTime from;
  final DateTime to;
  final int lineCount;

  /// Movements still waiting for a person.
  final int openCount;
  final String statementRef;
  final String fileName;

  /// #2380 — the digest of the file it was read from, which names the
  /// original kept beside it; empty from a server before 0621.
  final String sourceSha256;
  final int? openingCents;
  final int? closingCents;
}

/// The work left in several statements: the task, the accounting status and the page they open all say this count.
extension BankStatementsToDo on Iterable<StoredBankStatement> {
  /// The statements with a movement that still waits for a person, in their order.
  List<StoredBankStatement> get withWork => [for (final s in this) if (s.openCount > 0) s];

  /// The statements in which nothing waits any more, in their order.
  List<StoredBankStatement> get completed => [for (final s in this) if (s.openCount == 0) s];

  /// How many movements wait for a person in all of them together.
  int get toDoCount => fold(0, (sum, s) => sum + s.openCount);
}

/// What an import did: the statement, whether the very same file had been
/// imported before (then nothing was added), and the movements created,
/// already known by their bank id, and kept for a review.
@immutable
class BankImportResult {
  const BankImportResult({
    required this.statementId,
    required this.repeated,
    required this.created,
    required this.known,
    required this.review,
  });

  factory BankImportResult.fromJson(Object? json) {
    final r = JsonReader.of(json, context: 'bank');
    return BankImportResult(
      statementId: r.string('statement_id'),
      repeated: r.boolOr('repeated', fallback: false),
      created: r.integer('created'),
      known: r.integer('known'),
      review: r.integer('review'),
    );
  }

  final String statementId;
  final bool repeated;
  final int created;
  final int known;
  final int review;
}

/// A calendar day of the wire (`YYYY-MM-DD`) at UTC midnight.
DateTime _day(JsonReader r, String key) {
  final d = r.dateTime(key);
  return DateTime.utc(d.year, d.month, d.day);
}
