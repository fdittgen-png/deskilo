// SPDX-License-Identifier: AGPL-3.0-or-later
// A read-only description of one imported statement. This is not proof that
// the bank account's entire period or any provider clearing account is complete.
import 'bank_records.dart';
import 'bank_statement_check.dart';

/// Where the movements of a statement ended, in the order the report lists
/// them. An empty list is not printed.
enum BankReportSection {
  matched,
  setAside,

  /// Open, with a note of why: somebody still has to find out what it is.
  toClarify,
  open;

  /// The list [line] stands in: open is what [BankStatementCheck] does not count as explained, also a movement of which
  /// something is free.
  static BankReportSection of(StoredBankLine line) => switch (line.status) {
    _ when line.booked.toClarify != null => toClarify,
    _ when line.isToDo => open,
    BankLineStatus.open || BankLineStatus.review => open,
    BankLineStatus.setAside || BankLineStatus.duplicate => setAside,
    BankLineStatus.recorded ||
    BankLineStatus.pending ||
    BankLineStatus.matched ||
    BankLineStatus.reconciled ||
    BankLineStatus.payout => matched,
  };
}

enum BankSourceIssue {
  notRetained,
  csvMapping,
  unsupportedFormat,
  verificationFailed,
  ambiguousIdentity,
  readUnavailable,
}

/// One statement, its movements, and what is known about its original file.
class BankReconciliationReport {
  /// Without [check] the statement is checked alone, as the first of its account.
  BankReconciliationReport({
    required this.statement,
    required List<StoredBankLine> lines,
    BankStatementCheck? check,
    this.acceptedSourceLinesMatch = false,
    this.sourceUnavailableOrInaccessible = false,
    this.sourceAssociationUnavailable = false,
    this.fileDifferenceCents,
    this.unmappedSourceCount,
    this.sourceIssue,
    this.requestedFrom,
    this.requestedTo,
  }) : lines = List.unmodifiable(lines),
       check = check ?? BankStatementCheck.of(statement, lines, const []);

  final StoredBankStatement statement;
  final List<StoredBankLine> lines;

  /// Whether the figures add up and a statement is missing before it: the same answers as on the page.
  final BankStatementCheck check;

  /// Explicit user-selected range, distinct from stored movement dates.
  /// Source movements may have been suppressed; their status is not linked.
  final bool sourceAssociationUnavailable;
  final int? fileDifferenceCents;
  final int? unmappedSourceCount;
  final BankSourceIssue? sourceIssue;
  final DateTime? requestedFrom;
  final DateTime? requestedTo;

  /// True only when movements accepted by the parser from the retained original
  /// have been compared with stored rows. The parser may exclude pending
  /// movements; matching these rows does not prove full account coverage.
  final bool acceptedSourceLinesMatch;

  /// A private original could not be found or accessed. This is not proof
  /// of absence; the bank read was re-authorized before returning the report.
  final bool sourceUnavailableOrInaccessible;

  /// A statement arithmetic check, not a comparison to the books. Refuse to
  /// calculate when a line is ambiguous, missing, duplicated or in another
  /// currency; a missing balance is never treated as zero.
  int? get statementDifferenceCents {
    if (fileDifferenceCents != null) return fileDifferenceCents;
    final opening = statement.openingCents;
    final closing = statement.closingCents;
    if (!acceptedSourceLinesMatch ||
        opening == null ||
        closing == null ||
        lines.length != statement.lineCount ||
        lines.map((line) => line.id).toSet().length != lines.length ||
        lines.any(
          (line) =>
              line.currency != statement.currency ||
              line.status == BankLineStatus.review ||
              line.status == BankLineStatus.duplicate,
        )) {
      return null;
    }
    return closing -
        opening -
        lines.fold(0, (sum, line) => sum + line.amountCents);
  }

  /// The movements that stand in [section].
  List<StoredBankLine> linesOf(BankReportSection section) => [
    for (final line in lines)
      if (BankReportSection.of(line) == section) line,
  ];
}

/// Labels are supplied by the presentation layer so the same report data can
/// be rendered in the chosen language or archived with explicit wording.
class BankReconciliationWords {
  const BankReconciliationWords({
    required this.account,
    required this.coverageUnavailable,
    required this.recordedDateRange,
    required this.requestedDateRange,
    required this.valueDate,
    required this.separateReadsNotice,
    required this.sourceUnavailableOrInaccessible,
    required this.sourceAssociationUnavailable,
    required this.opening,
    required this.closing,
    required this.statementDifference,
    required this.clearingUnavailable,
    required this.bookDifferenceUnavailable,
    required this.check,
    required this.section,
    required this.total,
    required this.status,
    this.sourceIssueText = _emptySourceIssue,
    this.unmappedLabel = '',
    this.fileArithmeticScope = '',
  });
  final String account;
  final String coverageUnavailable;
  final String recordedDateRange;
  final String requestedDateRange;
  final String valueDate;
  final String separateReadsNotice;
  final String sourceUnavailableOrInaccessible;
  final String sourceAssociationUnavailable;
  final String opening;
  final String closing;
  final String statementDifference;
  final String clearingUnavailable;
  final String bookDifferenceUnavailable;

  /// The sentences on top of the statement, as the page says them.
  final List<String> Function(BankStatementCheck check, String Function(int cents) money) check;

  /// The heading of a list with [count] movements.
  final String Function(BankReportSection section, int count) section;
  final String total;

  /// Where a movement stands, with its amounts and days in the reader's format.
  final String Function(StoredBankLine line, String Function(int cents) money, String Function(DateTime day) date)
  status;
  final String Function(BankSourceIssue) sourceIssueText;
  final String unmappedLabel;
  final String fileArithmeticScope;
}

String _emptySourceIssue(BankSourceIssue issue) => '';

/// The rows of the report: what the statement says about itself, then every
/// movement under where it ended, each list with its total. The reservations
/// are no rows: they stand once at the foot, outside the editable template.
Map<String, Object?> bankReconciliationReportData(
  BankReconciliationReport report, {
  required BankReconciliationWords words,
  required String Function(int, String) money,
  required String Function(DateTime) date,
}) {
  final statement = report.statement;
  final check = report.check;
  String amount(int cents) => money(cents, statement.currency);
  Map<String, Object?> row(String label, {String detail = '', String value = '', bool heading = false, bool strong = false}) => {
    'heading': heading,
    'strong': strong,
    'label': label,
    'detail': detail,
    'debit': '',
    'credit': '',
    'balance': value,
  };
  String days(StoredBankLine line) => line.valueDate == line.bookingDate
      ? date(line.bookingDate)
      : '${date(line.bookingDate)} · ${words.valueDate}: ${date(line.valueDate)}';
  // The sentence of the sum names both balances, or none of them.
  final summed = check.openingCents != null && check.closingCents != null;
  return {
    'bank_account': statement.account,
    'bank_currency': statement.currency,
    'book_period': '${words.recordedDateRange}: ${date(statement.from)} – ${date(statement.to)}',
    'book_rows': [
      row(words.account, detail: '${statement.account} · ${statement.currency}'),
      if (report.requestedFrom != null && report.requestedTo != null)
        row(words.requestedDateRange, detail: '${date(report.requestedFrom!)} – ${date(report.requestedTo!)}'),
      for (final sentence in words.check(check, amount)) row(sentence),
      if (!summed && check.openingCents != null) row(words.opening, value: amount(check.openingCents!)),
      if (!summed && check.closingCents != null) row(words.closing, value: amount(check.closingCents!)),
      for (final section in BankReportSection.values)
        if (report.linesOf(section) case final lines when lines.isNotEmpty) ...[
          row(words.section(section, lines.length), heading: true),
          for (final line in lines)
            row(
              days(line),
              detail: [
                words.status(line, amount, date),
                line.counterpartyName,
                line.reference,
                line.remittance,
              ].where((s) => s.isNotEmpty).join(' · '),
              value: money(line.amountCents, line.currency),
            ),
          row(words.total, value: amount(lines.fold(0, (sum, l) => sum + l.amountCents)), strong: true),
        ],
    ],
  };
}
