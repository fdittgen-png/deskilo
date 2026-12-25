// SPDX-License-Identifier: AGPL-3.0-or-later
import '../../../core/data/unreadable_rows.dart';
import '../../../core/trace/trace_logger.dart';
import '../domain/bank/bank_records.dart';
import '../domain/bank/bank_statement.dart';
import '../domain/bank/bank_statement_check.dart';
import '../domain/bank/reconciliation_report.dart';
import '../domain/bank/reconciliation_source.dart';

/// Reads one statement through the same server-authorized bank read paths.
/// These calls do not create a cross-request snapshot. Errors are propagated;
/// neither a refusal nor a missing statement is an empty report. The accounts
/// of the business tell which statements are of one account, as on the page.
class BankReconciliationReader {
  const BankReconciliationReader(this.repository);

  final BankStatementRepository repository;

  Future<BankReconciliationReport> read({
    required String workspaceId,
    required String statementId,
    List<BankAccount> accounts = const [],
    BankFileLimits? sourceLimits,
  }) async {
    final statements = await repository.fetchStatements(workspaceId);
    final selected = statements.where((s) => s.id == statementId).toList();
    if (selected.isEmpty) _refuseIfLeftOut(bankStatementsArea(workspaceId));
    if (selected.length != 1) {
      throw StateError('statement unavailable or ambiguous');
    }
    return _readSelected(workspaceId, selected.single, sourceLimits, others: statements, accounts: accounts);
  }

  /// Reads each statement overlapping the year from one authorized statement
  /// listing; this is a selection, not evidence of full-year coverage.
  Future<List<BankReconciliationReport>> readYear({
    required String workspaceId,
    required int year,
    List<BankAccount> accounts = const [],
    BankFileLimits? sourceLimits,
  }) async {
    final statements = await repository.fetchStatements(workspaceId);
    // #3913 — a year read without a statement is no year's report.
    _refuseIfLeftOut(bankStatementsArea(workspaceId));
    if (statements.map((s) => s.id).toSet().length != statements.length) {
      throw StateError('ambiguous statement list');
    }
    final reports = <BankReconciliationReport>[];
    for (final statement in statements) {
      if (statement.from.year <= year && statement.to.year >= year) {
        reports.add(
          await _readSelected(workspaceId, statement, sourceLimits, others: statements, accounts: accounts, year: year),
        );
      }
    }
    return reports;
  }

  Future<BankReconciliationReport> _readSelected(
    String workspaceId,
    StoredBankStatement statement,
    BankFileLimits? sourceLimits, {
    required List<StoredBankStatement> others,
    required List<BankAccount> accounts,
    int? year,
  }) async {
    final lines = await repository.fetchLines(statement.id);
    _refuseIfLeftOut(bankLinesArea(statement.id));
    try {
      final verified = await _verify(
        workspaceId,
        statement,
        lines,
        sourceLimits,
      );
      return BankReconciliationReport(
        statement: statement,
        lines: verified.lines ?? lines,
        check: _check(statement, lines, others, accounts),
        acceptedSourceLinesMatch:
            verified.lines != null && verified.issue == null,
        sourceAssociationUnavailable:
            verified.unmapped != null && verified.lines == null,
        fileDifferenceCents: verified.difference,
        unmappedSourceCount: verified.unmapped,
        sourceIssue: verified.issue,
        requestedFrom: year == null ? null : DateTime.utc(year),
        requestedTo: year == null ? null : DateTime.utc(year, 12, 31),
      );
    } on BankOriginalUnavailable catch (e, st) {
      TraceLogger.instance.log(TraceLevel.debug, 'money', 'bank_reconciliation_reader: BankOriginalUnavailable handled', error: e, stackTrace: st);
      return _unavailable(workspaceId, statement.id, accounts, year);
    }
  }

  Future<
    ({
      List<StoredBankLine>? lines,
      int? difference,
      int? unmapped,
      BankSourceIssue? issue,
    })
  >
  _verify(
    String workspaceId,
    StoredBankStatement statement,
    List<StoredBankLine> lines,
    BankFileLimits? limits,
  ) async {
    if (statement.format == BankFileFormat.csv) {
      return (
        lines: null,
        difference: null,
        unmapped: null,
        issue: BankSourceIssue.csvMapping,
      );
    }
    if (statement.sourceSha256.isEmpty) {
      return (
        lines: null,
        difference: null,
        unmapped: null,
        issue: BankSourceIssue.notRetained,
      );
    }
    if (statement.format != BankFileFormat.camt053 || limits == null) {
      return (
        lines: null,
        difference: null,
        unmapped: null,
        issue: BankSourceIssue.unsupportedFormat,
      );
    }
    final bytes = await repository.fetchOriginal(
      workspaceId,
      statement.sourceSha256,
    );
    final analysis = analyzeBankSource(
      statement: statement,
      lines: lines,
      original: bytes,
      limits: limits,
    );
    final direct = verifiedBankSourceMovements(
      statement: statement,
      lines: lines,
      original: bytes,
      limits: limits,
    );
    return (
      lines: direct,
      difference: analysis.difference,
      unmapped: analysis.unmapped,
      issue: analysis.issue,
    );
  }

  Future<BankReconciliationReport> _unavailable(
    String workspaceId,
    String statementId,
    List<BankAccount> accounts,
    int? year,
  ) async {
    // A 404 may conceal a refusal; re-authorize both reads.
    final statements = await repository.fetchStatements(workspaceId);
    final selected = statements.where((s) => s.id == statementId).toList();
    if (selected.length != 1) {
      throw StateError('statement unavailable or ambiguous');
    }
    final lines = await repository.fetchLines(statementId);
    _refuseIfLeftOut(bankLinesArea(statementId));
    return BankReconciliationReport(
      statement: selected.single,
      lines: lines,
      check: _check(selected.single, lines, statements, accounts),
      sourceUnavailableOrInaccessible: true,
      sourceIssue: BankSourceIssue.readUnavailable,
      requestedFrom: year == null ? null : DateTime.utc(year),
      requestedTo: year == null ? null : DateTime.utc(year, 12, 31),
    );
  }

  /// The answers on top of [statement], among all statements of the business.
  static BankStatementCheck _check(
    StoredBankStatement statement,
    List<StoredBankLine> lines,
    List<StoredBankStatement> others,
    List<BankAccount> accounts,
  ) => BankStatementCheck.of(statement, lines, others, sameAccount: sameBankAccount(accounts, statement.account));

  /// #3913 — a report never leaves out a movement (or a statement) this
  /// build could not read: it is refused instead.
  static void _refuseIfLeftOut(String area) {
    if (UnreadableRows.instance.count(area) > 0) {
      throw const BankRowsUnreadable();
    }
  }
}
