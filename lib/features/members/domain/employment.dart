// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Somebody's employment as the server answers it: the terms that count, every revision of them, and the bank account. What
// the reader may not see is absent, never empty. A word a newer server sends reads as unknown. Pure Dart.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';

/// Where terms stand on the business's own day, as the server judged it.
enum EmploymentStanding {
  /// Over.
  past,

  /// In force today.
  inForce,

  /// Beginning on a later day.
  coming,

  /// A word this app does not know.
  unknown;

  /// The standing the server's word [raw] stands for.
  static EmploymentStanding fromWire(String? raw) => switch (raw) {
    'past' => past,
    'in_force' => inForce,
    'coming' => coming,
    _ => unknown,
  };
}

/// What the outside pay office is told of one term: the monthly amount, the basis, the due day and the person's number.
class EmploymentPay {
  const EmploymentPay({this.monthlyAmountMinor, this.currencyCode, this.basis = '', this.dueDay, this.employeeNumber = ''});

  /// The pay in the row [json].
  factory EmploymentPay.fromReader(JsonReader json) => EmploymentPay(
    monthlyAmountMinor: json.intOrNull('monthly_amount_minor'),
    currencyCode: json.stringOrNull('currency_code'),
    basis: json.stringOr('pay_basis'),
    dueDay: json.intOrNull('due_day'),
    employeeNumber: json.stringOr('employee_number'),
  );

  /// The monthly amount in minor units; null when none was given, which is not zero.
  final int? monthlyAmountMinor;

  /// The currency of the amount; null without one.
  final String? currencyCode;

  /// The pay basis in the words of the pay office.
  final String basis;

  /// The day of the month the pay is due; null when not given.
  final int? dueDay;

  /// The person's number at the pay office.
  final String employeeNumber;
}

/// One term of an employment: from a day, that day included, until a day, that day not.
class EmploymentTerm {
  const EmploymentTerm({
    required this.id,
    required this.revision,
    required this.validFrom,
    required this.validUntil,
    required this.pay,
    this.standing = EmploymentStanding.unknown,
  });

  /// The term in the row [row].
  factory EmploymentTerm.fromJson(Object? row) {
    final json = JsonReader.of(row, context: 'employment_terms_v1 term');
    return EmploymentTerm(
      id: json.string('term_id'),
      revision: json.integer('revision'),
      validFrom: _dayOrNull(json, 'valid_from'),
      validUntil: _dayOrNull(json, 'valid_until'),
      pay: EmploymentPay.fromReader(json),
      standing: EmploymentStanding.fromWire(json.stringOrNull('standing')),
    );
  }

  final String id;

  /// The revision of the employment that last stated this term.
  final int revision;

  /// The first day; null when the person is employed and nobody stated since when.
  final DateTime? validFrom;

  /// The first day the term no longer holds; null while it is open.
  final DateTime? validUntil;
  final EmploymentPay pay;
  final EmploymentStanding standing;
}

/// One entry of the history: what a revision stated of a term, or that it took the term back.
class EmploymentRevision {
  const EmploymentRevision({required this.term, required this.withdrawn, required this.changedAt, this.changedBy});

  /// The entry in the row [row].
  factory EmploymentRevision.fromJson(Object? row) {
    final json = JsonReader.of(row, context: 'employment_terms_v1 history');
    return EmploymentRevision(
      term: EmploymentTerm.fromJson(row),
      withdrawn: json.string('state') == 'withdrawn',
      changedAt: DateTime.parse(json.string('changed_at')),
      changedBy: json.stringOrNull('changed_by'),
    );
  }

  final EmploymentTerm term;
  final bool withdrawn;
  final DateTime changedAt;

  /// The member who wrote it; null for what was carried over from the switch.
  final String? changedBy;
}

/// A person's bank account, with what the check said when it was stated.
class EmployeeAccount {
  const EmployeeAccount({required this.holder, required this.iban, required this.bic, required this.valid, this.detail = ''});

  /// The account in the object [json].
  factory EmployeeAccount.fromReader(JsonReader json) => EmployeeAccount(
    holder: json.stringOr('account_holder'),
    iban: json.stringOr('iban'),
    bic: json.stringOr('bic'),
    valid: json.string('validation') == 'valid',
    detail: json.stringOr('validation_detail'),
  );

  final String holder;
  final String iban;
  final String bic;

  /// Whether the check passed. One that did not is kept and shown as such.
  final bool valid;

  /// What the check found, such as `iban_checksum`.
  final String detail;
}

/// What the reader is told of one member's employment.
class Employment {
  const Employment({
    required this.memberId,
    required this.accountGiven,
    this.revision,
    this.employed,
    this.terms,
    this.history,
    this.accountRevision,
    this.account,
  });

  /// The employment in the item [row].
  factory Employment.fromJson(Object? row) {
    final json = JsonReader.of(row, context: 'employment_terms_v1 item');
    final account = json.objectOrNull('account');
    return Employment(
      memberId: json.string('member_id'),
      accountGiven: json.boolOr('account_given', fallback: false),
      revision: json.intOrNull('revision'),
      employed: json.json.containsKey('employed') ? json.boolOr('employed', fallback: false) : null,
      terms: _rowsOrNull(json, 'terms', EmploymentTerm.fromJson),
      history: _rowsOrNull(json, 'history', EmploymentRevision.fromJson),
      accountRevision: json.intOrNull('account_revision'),
      account: account == null ? null : EmployeeAccount.fromReader(account),
    );
  }

  final String memberId;

  /// Whether a bank account is given: told to everybody who reads the employment at all.
  final bool accountGiven;

  /// The revision a change of the terms follows, 0 before the first; null when the reader may not see the terms.
  final int? revision;

  /// Whether the person is employed today; null when the reader may not see the terms.
  final bool? employed;

  /// The terms that count, the earliest first; null when the reader may not see them.
  final List<EmploymentTerm>? terms;

  /// Every revision, the last first; null in the list of all and when the reader may not see the terms.
  final List<EmploymentRevision>? history;

  /// The revision a change of the account follows, 0 before the first; null when the reader may not see the account.
  final int? accountRevision;

  /// The account; null when none is given or the reader may not see it: [accountRevision] tells which.
  final EmployeeAccount? account;
}

/// The rows under [key], or null when the answer leaves the key out.
List<T>? _rowsOrNull<T>(JsonReader json, String key, T Function(Object?) read) =>
    json.json.containsKey(key) ? [for (final row in json.requiredList(key)) read(row)] : null;

/// The calendar day under [key], or null.
DateTime? _dayOrNull(JsonReader json, String key) => switch (json.stringOrNull(key)) {
  null => null,
  final day => DateTime.parse(day),
};
