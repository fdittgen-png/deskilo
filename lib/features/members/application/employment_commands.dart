// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The changes of one person's employment, and why one was refused. A person types the last day somebody is employed; what
// is kept is the first day they no longer are, and that turn is made here once.
import '../../../core/codes/dk_code.dart';
import '../../../core/data/app_failure_from.dart';
import '../../../core/failure/app_failure.dart';
import '../domain/employment.dart';
import '../domain/employment_overview.dart';
import '../domain/employment_repository.dart';

/// Writes the employment of [memberId] in [workspaceId]. Every answer is the revision that was written.
class EmploymentCommands {
  const EmploymentCommands(this._repository, {required this.workspaceId, required this.memberId});

  final EmploymentRepository _repository;
  final String workspaceId;
  final String memberId;

  /// What a change that [follows] a revision carries under [requestId].
  EmploymentChange change({required int follows, required String requestId}) =>
      EmploymentChange(memberId: memberId, follows: follows, requestId: requestId);

  /// Adds terms, or corrects those [termId] names: they hold from [firstDay] to [lastDay], both included.
  Future<int> saveTerm(
    EmploymentChange change, {
    String? termId,
    required DateTime? firstDay,
    required DateTime? lastDay,
    required EmploymentPay pay,
  }) => _repository.saveTerm(
    workspaceId,
    change,
    termId: termId,
    validFrom: firstDay,
    validUntil: lastDay == null ? null : dayAfter(lastDay),
    pay: pay,
  );

  /// Ends the employment: the person is employed on [lastDay] and no longer after it.
  Future<int> end(EmploymentChange change, {required DateTime lastDay}) =>
      _repository.end(workspaceId, change, until: dayAfter(lastDay));

  /// States the bank account, or with three empty texts that there is none any more.
  Future<int> saveAccount(EmploymentChange change, {required String holder, required String iban, required String bic}) =>
      _repository.saveAccount(workspaceId, change, holder: holder, iban: iban, bic: bic);
}

/// Why a change of an employment was not made.
enum EmploymentRefusal {
  /// Somebody wrote another revision in the meantime.
  changed,

  /// The reader may not see or change it (any more).
  closed,

  /// The same request was sent before with something else in it.
  otherRequest,

  /// No answer came: whether it was written is not known, and the same request may be sent again.
  unanswered,

  dates('employment_dates'),
  overlap('employment_overlap'),
  amount('employment_amount'),
  details('employment_details'),
  termGone('employment_term_unknown'),
  nothingToEnd('employment_nothing_to_end'),
  account('account_details'),
  accountErased('account_erased'),

  /// The switch cannot say what this employment holds.
  hasTerms('employment_page'),

  /// The server refused what was sent for a reason of the employment that this app does not know.
  unnamed,

  /// Anything else: a refusal every page may meet, or a failure.
  other;

  const EmploymentRefusal([this._detail]);

  /// What the server names beside its code for the reasons that share one.
  final String? _detail;

  /// The reason the server names with [code] and [details], or null when they are not about an employment.
  static EmploymentRefusal? named(String? code, String? details) {
    if (code != DkCode.dko01 || details == null) return null;
    for (final refusal in values) {
      if (refusal._detail == details) return refusal;
    }
    return null;
  }

  /// The reason [error] carries.
  static EmploymentRefusal of(Object error) => switch (appFailureFrom(error)) {
    Refusal(code: DkCode.dko05) => changed,
    Refusal(code: DkCode.dkn01) => closed,
    Refusal(code: DkCode.dkg07 || DkCode.dkg31) => otherRequest,
    Refusal(code: DkCode.dko01, :final details) => named(DkCode.dko01, details) ?? unnamed,
    TransportFailure() => unanswered,
    _ => other,
  };
}
