// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The fees of a freelance teacher's supplier for one month: the lines, the sessions still to settle, the bill the fees are
// owed by and the supplier's own invoice. What the server answers of a statement, and the port of every command on it. The
// server decides what is on a statement and what is owed; nothing here adds up an amount the server did not.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show JsonReader;
import 'package:meta/meta.dart';

import 'practitioner_engagements.dart' show EngagementKind;
import 'session_fee_rules.dart';

/// What a line of a statement is about.
enum FeeLineKind {
  session('session'),

  /// An amount beside the sessions, under its name.
  adjustment('adjustment'),

  /// What a session confirmed before is paid more, or less.
  correction('correction'),

  /// A kind this app does not know: shown with its amount, never acted on.
  other('');

  const FeeLineKind(this.wire);

  /// The kind as the server writes it.
  final String wire;

  /// The kind [wire] names; [other] for anything else.
  static FeeLineKind of(String? wire) => values.where((k) => k != other && k.wire == wire).firstOrNull ?? other;
}

/// One line of a statement.
@immutable
class SessionFeeLine {
  const SessionFeeLine({
    required this.id,
    required this.kind,
    required this.feeMinor,
    this.sessionId,
    this.practitionerId,
    this.practitionerName,
    this.serviceId,
    this.serviceName,
    this.day,
    this.startsAt,
    this.minutes,
    this.calledOff = false,
    this.booked = 0,
    this.attended = 0,
    this.noShows = 0,
    this.lateCancelled = 0,
    this.basis,
    this.rateMinor,
    this.label,
    this.correctsLineId,
  });

  /// Reads one entry of a statement's `lines`.
  factory SessionFeeLine.fromJson(Object? json) {
    final r = JsonReader.of(json, context: 'session_fee_statement.lines');
    return SessionFeeLine(
      id: r.string('id'),
      kind: FeeLineKind.of(r.stringOrNull('kind')),
      sessionId: r.stringOrNull('session_id'),
      practitionerId: r.stringOrNull('practitioner_id'),
      practitionerName: r.stringOrNull('practitioner_name'),
      serviceId: r.stringOrNull('service_id'),
      serviceName: r.stringOrNull('service_name'),
      day: feeDayOf(r.stringOrNull('day')),
      startsAt: r.dateTimeOrNull('starts_at'),
      minutes: r.intOrNull('minutes'),
      calledOff: r.stringOrNull('outcome') == 'called_off',
      booked: r.intOrNull('booked') ?? 0,
      attended: r.intOrNull('attended') ?? 0,
      noShows: r.intOrNull('no_shows') ?? 0,
      lateCancelled: r.intOrNull('late_cancelled') ?? 0,
      basis: FeeBasis.of(r.stringOrNull('basis')),
      rateMinor: r.intOrNull('rate_minor'),
      feeMinor: r.integer('fee_minor'),
      label: r.stringOrNull('label'),
      correctsLineId: r.stringOrNull('corrects_line_id'),
    );
  }

  final String id;
  final FeeLineKind kind;
  final String? sessionId;

  /// The teacher the line is about; null for an adjustment of the supplier's alone.
  final String? practitionerId;
  final String? practitionerName;
  final String? serviceId;
  final String? serviceName;

  /// The day of the session where the business is.
  final DateTime? day;
  final DateTime? startsAt;
  final int? minutes;

  /// The session did not take place: its fee is 0.
  final bool calledOff;
  final int booked;
  final int attended;
  final int noShows;
  final int lateCancelled;
  final FeeBasis? basis;
  final int? rateMinor;
  final int feeMinor;

  /// What an adjustment or a correction is for.
  final String? label;
  final String? correctsLineId;
}

/// Why a session is not on the statement yet.
enum FeeSettleReason {
  /// Nobody said under which engagement it was given.
  noEngagement('no_engagement'),

  /// No rule says what it earns.
  noRule('no_rule'),

  /// Its attendance is not closed.
  notClosed('not_closed'),

  /// A reason this app does not know.
  other('');

  const FeeSettleReason(this.wire);

  /// The reason as the server writes it.
  final String wire;

  /// The reason [wire] names; [other] for anything else.
  static FeeSettleReason of(String? wire) => values.where((r) => r != other && r.wire == wire).firstOrNull ?? other;
}

/// A session somebody settles before it comes on a statement.
@immutable
class FeeSessionToSettle {
  const FeeSessionToSettle({
    required this.sessionId,
    required this.revision,
    required this.practitionerId,
    required this.practitionerName,
    required this.serviceName,
    required this.day,
    required this.startsAt,
    required this.reason,
    this.serviceId,
    this.engagementId,
    this.minutes = 0,
    this.choices = const [],
  });

  /// Reads one entry of a statement's `to_settle`.
  factory FeeSessionToSettle.fromJson(Object? json) {
    final r = JsonReader.of(json, context: 'session_fee_statement.to_settle');
    return FeeSessionToSettle(
      sessionId: r.string('session_id'),
      revision: r.integer('revision'),
      practitionerId: r.string('practitioner_id'),
      practitionerName: r.stringOr('practitioner_name'),
      serviceId: r.stringOrNull('service_id'),
      serviceName: r.stringOr('service_name'),
      engagementId: r.stringOrNull('engagement_id'),
      day: feeDayOf(r.string('day'))!,
      startsAt: r.dateTime('starts_at'),
      minutes: r.intOrNull('minutes') ?? 0,
      reason: FeeSettleReason.of(r.stringOrNull('reason')),
      choices: [
        if (r.raw('choices') != null)
          for (final c in r.list('choices'))
            if (JsonReader.of(c, context: 'session_fee_statement.choices') case final e)
              (id: e.string('id'), kind: EngagementKind.of(e.stringOrNull('kind'))),
      ],
    );
  }

  final String sessionId;

  /// The revision the engagement is named over.
  final int revision;
  final String practitionerId;
  final String practitionerName;
  final String? serviceId;
  final String serviceName;
  final String? engagementId;
  final DateTime day;
  final DateTime startsAt;
  final int minutes;
  final FeeSettleReason reason;

  /// The engagements the session may have been given under; empty unless one is missing.
  final List<({String id, EngagementKind kind})> choices;
}

/// A bill as a statement shows it.
@immutable
class SessionFeeBill {
  const SessionFeeBill({
    required this.purchaseId,
    required this.state,
    required this.currency,
    required this.grossMinor,
    this.reference = '',
    this.date,
  });

  /// Reads the `document` or the `invoice` of a statement.
  factory SessionFeeBill.fromJson(Object? json) {
    final r = JsonReader.of(json, context: 'session_fee_statement.document');
    return SessionFeeBill(
      purchaseId: r.string('purchase_id'),
      state: r.stringOr('state'),
      currency: r.string('currency'),
      grossMinor: r.integer('gross_minor'),
      reference: r.stringOr('reference'),
      date: feeDayOf(r.stringOrNull('date')),
    );
  }

  final String purchaseId;

  /// The state of the bill as the purchases write it.
  final String state;
  final String currency;
  final int grossMinor;

  /// The supplier's number on it; empty on the business's own record.
  final String reference;
  final DateTime? date;

  /// Rejected by the approver or withdrawn: nothing is owed by it.
  bool get dead => state == 'rejected' || state == 'cancelled';
}

/// The fees of one supplier for one month.
@immutable
class SessionFeeStatement {
  const SessionFeeStatement({
    required this.id,
    required this.supplierId,
    required this.supplierName,
    required this.periodStart,
    required this.periodEnd,
    required this.currency,
    required this.confirmed,
    required this.revision,
    required this.lines,
    required this.totalMinor,
    this.confirmedAt,
    this.toSettle = const [],
    this.document,
    this.generated = false,
    this.invoice,
    this.differenceMinor,
    this.acceptedDifferenceMinor,
  });

  /// Reads a statement as every command and the desk's read answer it.
  factory SessionFeeStatement.fromJson(Object? json) {
    final r = JsonReader.of(json, context: 'session_fee_statement');
    final document = r.raw('document');
    final invoice = r.raw('invoice');
    return SessionFeeStatement(
      id: r.string('id'),
      supplierId: r.string('supplier_id'),
      supplierName: r.stringOr('supplier_name'),
      periodStart: feeDayOf(r.string('period_start'))!,
      periodEnd: feeDayOf(r.string('period_end'))!,
      currency: r.string('currency'),
      confirmed: r.string('state') == 'confirmed',
      revision: r.integer('revision'),
      confirmedAt: r.dateTimeOrNull('confirmed_at'),
      lines: [for (final l in r.list('lines')) SessionFeeLine.fromJson(l)],
      totalMinor: r.integer('total_minor'),
      toSettle: [for (final s in r.list('to_settle')) FeeSessionToSettle.fromJson(s)],
      document: document == null ? null : SessionFeeBill.fromJson(document),
      generated: r.objectOrNull('document')?.stringOrNull('origin') == 'generated',
      invoice: invoice == null ? null : SessionFeeBill.fromJson(invoice),
      differenceMinor: r.intOrNull('difference_minor'),
      acceptedDifferenceMinor: r.intOrNull('accepted_difference_minor'),
    );
  }

  final String id;
  final String supplierId;
  final String supplierName;
  final DateTime periodStart;

  /// The first day after the period.
  final DateTime periodEnd;
  final String currency;

  /// Its lines are kept from now on; before that it is proposed.
  final bool confirmed;

  /// What a command names, so that nobody confirms lines they did not read.
  final int revision;
  final DateTime? confirmedAt;
  final List<SessionFeeLine> lines;
  final int totalMinor;
  final List<FeeSessionToSettle> toSettle;

  /// The bill the fees are owed by; null while there is none.
  final SessionFeeBill? document;

  /// Whether the business made [document] itself, as its own record of the debt.
  final bool generated;

  /// The supplier's invoice, once linked.
  final SessionFeeBill? invoice;

  /// The invoice less the statement; null without an invoice.
  final int? differenceMinor;

  /// The difference a person accepted; null for none.
  final int? acceptedDifferenceMinor;

  /// A difference nobody accepted: the invoice was edited since, or differs before the statement is confirmed.
  int? get openDifferenceMinor =>
      (differenceMinor ?? 0) == (acceptedDifferenceMinor ?? 0) ? null : differenceMinor;

  /// The bill was rejected or withdrawn, so the fees are owed by nothing.
  bool get billRejected => confirmed && (document?.dead ?? false);
}

/// How the fees of a supplier stand for a month.
enum FeeStanding {
  /// No statement was proposed.
  none,
  proposed,

  /// Confirmed with nothing to pay.
  nothingOwed,

  /// Confirmed, and the supplier's invoice is awaited.
  awaitingInvoice,

  /// The bill waits for its approval.
  toApprove,

  /// The bill is approved: it is owed, or paid.
  approved,

  /// The bill was rejected or withdrawn.
  rejected;

  /// How [statement] stands; [none] without one.
  static FeeStanding of(SessionFeeStatement? statement) => switch (statement) {
    null => none,
    SessionFeeStatement(confirmed: false) => proposed,
    SessionFeeStatement(document: null, totalMinor: 0) => nothingOwed,
    SessionFeeStatement(document: null) => awaitingInvoice,
    SessionFeeStatement(:final document?) when document.dead => rejected,
    SessionFeeStatement(:final document?) when document.state == 'approved' => approved,
    _ => toApprove,
  };
}

/// A supplier a statement can be made for, with the teachers it sends.
@immutable
class FeeSupplier {
  const FeeSupplier({required this.id, required this.name, this.active = true, this.teachers = const []});

  /// Reads one entry of `session_fee_statements_v1.suppliers`.
  factory FeeSupplier.fromJson(Object? json) {
    final r = JsonReader.of(json, context: 'session_fee_statements_v1.suppliers');
    return FeeSupplier(
      id: r.string('id'),
      name: r.stringOr('name'),
      active: r.stringOrNull('status') == 'active',
      teachers: [if (r.raw('teachers') != null) ...r.strings('teachers')],
    );
  }

  final String id;
  final String name;

  /// An archived supplier gets no new bill.
  final bool active;
  final List<String> teachers;
}

/// What the desk reads: the statements asked for, and every supplier one can be made for.
@immutable
class FeeStatementsRead {
  const FeeStatementsRead({required this.statements, required this.suppliers});

  /// Reads the answer of `session_fee_statements_v1`.
  factory FeeStatementsRead.fromJson(Object? json) {
    final r = JsonReader.of(json, context: 'session_fee_statements_v1');
    return FeeStatementsRead(
      statements: [for (final s in r.list('statements')) SessionFeeStatement.fromJson(s)],
      suppliers: [for (final s in r.list('suppliers')) FeeSupplier.fromJson(s)],
    );
  }

  final List<SessionFeeStatement> statements;
  final List<FeeSupplier> suppliers;

  /// The statement of [supplierId] among those read; null when there is none.
  SessionFeeStatement? of(String supplierId) => statements.where((s) => s.supplierId == supplierId).firstOrNull;
}

/// What a command on a statement answers: it was done, or nothing was done because an amount differs and a person decides.
@immutable
class FeeAnswer {
  const FeeAnswer({required this.statement, this.difference});

  /// Reads the answer of a command on a statement.
  factory FeeAnswer.fromJson(Object? json) {
    final r = JsonReader.of(json, context: 'session_fee_answer');
    final statement = SessionFeeStatement.fromJson(r.raw('statement'));
    // a statement that was linked before names its own invoice; one being linked names it beside the statement
    final invoice = r.raw('invoice');
    final bill = invoice == null ? statement.invoice : SessionFeeBill.fromJson(invoice);
    return FeeAnswer(
      statement: statement,
      difference: r.string('answer') != 'difference' || bill == null
          ? null
          : FeeDifference(
              statementMinor: statement.totalMinor,
              invoice: bill,
              differenceMinor: r.intOrNull('difference_minor') ?? statement.differenceMinor ?? 0,
            ),
    );
  }

  final SessionFeeStatement statement;

  /// The difference a person accepts or leaves; null when the command was done.
  final FeeDifference? difference;
}

/// An invoice that is not of the amount of its statement.
@immutable
class FeeDifference {
  const FeeDifference({required this.statementMinor, required this.invoice, required this.differenceMinor});

  final int statementMinor;
  final SessionFeeBill invoice;

  /// The invoice less the statement: the amount a person accepts, exactly.
  final int differenceMinor;
}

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
  const CorrectionChange({required this.lineId, required this.feeMinor, required this.label});

  final String lineId;
  final int feeMinor;
  final String label;

  @override
  Map<String, Object?> toJson() => {
    'kind': FeeLineKind.correction.wire,
    'corrects_line_id': lineId,
    'fee_minor': feeMinor,
    'label': label,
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
