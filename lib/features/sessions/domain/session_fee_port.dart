// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What a person does with fees and fee statements, and the port the server's commands and reads are reached through.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show JsonReader;
import 'package:meta/meta.dart';

import 'session_fee_on_confirm.dart';
import 'session_fee_rules.dart';
import 'session_fee_statements.dart';

/// A line a person decides on a proposed statement.
@immutable
sealed class FeeLineChange {
  const FeeLineChange();

  /// As `session_fee_statement_line_v1` takes it.
  Map<String, Object?> toJson();
}

/// An amount beside the sessions, more or less than zero; about one teacher, or about the supplier alone.
final class AdjustmentChange extends FeeLineChange {
  const AdjustmentChange({required this.label, required this.amountMinor, this.practitionerId});

  final String label;
  final int amountMinor;
  final String? practitionerId;

  @override
  Map<String, Object?> toJson() => {
    'kind': FeeLineKind.adjustment.wire,
    'label': label,
    'amount_minor': amountMinor,
    if (practitionerId != null) 'practitioner_id': practitionerId,
  };
}

/// What a session confirmed before should have been paid: the server writes the amount that is missing, or too much.
final class CorrectionChange extends FeeLineChange {
  const CorrectionChange({required this.lineId, required this.feeMinor, required this.label, this.worthMinor});

  final String lineId;
  final int feeMinor;
  final String label;

  /// The worth of the class [feeMinor] was reckoned from; null when a person said the fee. One that is no longer the worth of
  /// now is refused.
  final int? worthMinor;

  @override
  Map<String, Object?> toJson() => {
    'kind': FeeLineKind.correction.wire,
    'corrects_line_id': lineId,
    'fee_minor': feeMinor,
    'label': label,
    if (worthMinor != null) 'worth_minor': worthMinor,
  };
}

/// An adjustment or a correction taken back.
final class LineTakenBack extends FeeLineChange {
  const LineTakenBack(this.lineId);

  final String lineId;

  @override
  Map<String, Object?> toJson() => {'id': lineId, 'remove': true};
}

/// The longest name of an adjustment or a correction the server keeps.
const int feeLabelMaxLength = 120;

/// What a teacher reads of a confirmed statement: their own lines and the sum of these, nothing of the studio or of another
/// teacher.
@immutable
class MyFeeStatement {
  const MyFeeStatement({
    required this.id,
    required this.periodStart,
    required this.periodEnd,
    required this.currency,
    required this.totalMinor,
    required this.lines,
    this.confirmedAt,
  });

  /// Reads one entry of `session_fee_my_statements_v1`.
  factory MyFeeStatement.fromJson(Object? json) {
    final r = JsonReader.of(json, context: 'session_fee_my_statements_v1');
    return MyFeeStatement(
      id: r.string('id'),
      periodStart: feeDayOf(r.string('period_start'))!,
      periodEnd: feeDayOf(r.string('period_end'))!,
      currency: r.string('currency'),
      confirmedAt: r.dateTimeOrNull('confirmed_at'),
      totalMinor: r.integer('total_minor'),
      lines: [for (final l in r.list('lines')) SessionFeeLine.fromJson(l)],
    );
  }

  final String id;
  final DateTime periodStart;

  /// The first day after the period.
  final DateTime periodEnd;
  final String currency;
  final DateTime? confirmedAt;
  final int totalMinor;
  final List<SessionFeeLine> lines;
}

/// What a person decided when confirming a statement.
@immutable
class FeeConfirmation {
  const FeeConfirmation({this.leaveOpen = false, this.acceptDifferenceMinor, this.replaceRejected = false});

  /// Leaves the sessions to settle for the next statement.
  final bool leaveOpen;

  /// The difference to the linked invoice the person accepted.
  final int? acceptDifferenceMinor;

  /// Makes the bill of a confirmed statement again.
  final bool replaceRejected;
}

/// Where fees are set, stated and read: the server, or the Demo.
abstract interface class SessionFeePort {
  /// The rules of [workspaceId], or of one teacher.
  Future<List<SessionFeeRule>> rules(String workspaceId, {String? practitionerId});

  /// Saves [draft]: a new rule, or a change of the one it names. Answers the rule.
  Future<SessionFeeRule> saveRule(String workspaceId, SessionFeeRuleDraft draft, {required String requestId});

  /// Takes back [ruleId], which no confirmed statement was made with.
  Future<void> removeRule(String workspaceId, String ruleId, {required String requestId});

  /// What is kept about the bills and invoices of [supplierId]'s fees.
  Future<SupplierFeeTerms> supplierTerms(String workspaceId, String supplierId);

  /// The statements of the month [day] lies in, or of [supplierId], or of both; one of them is given.
  Future<FeeStatementsRead> statements(String workspaceId, {DateTime? day, String? supplierId});

  /// Proposes the statement of [supplierId] for the month [day] lies in, or brings the proposed one up to date.
  Future<FeeAnswer> propose(
    String workspaceId, {
    required String supplierId,
    required DateTime day,
    required String requestId,
  });

  /// Writes or takes back a line of the proposed statement read at [revision].
  Future<FeeAnswer> changeLine(
    String workspaceId, {
    required String statementId,
    required int revision,
    required FeeLineChange change,
    required String requestId,
  });

  /// Confirms the statement read at [revision] the way the person decided, [how].
  Future<FeeAnswer> confirm(
    String workspaceId, {
    required String statementId,
    required int revision,
    required String requestId,
    FeeConfirmation how = const FeeConfirmation(),
  });

  /// Makes the captured bill [purchaseId] the document of the statement.
  Future<FeeAnswer> linkInvoice(
    String workspaceId, {
    required String statementId,
    required String purchaseId,
    required String requestId,
    int? acceptDifferenceMinor,
  });

  /// The confirmed statements the signed-in teacher has lines on.
  Future<List<MyFeeStatement>> mine(String workspaceId);
}
