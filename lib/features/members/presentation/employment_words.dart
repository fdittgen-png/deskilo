// SPDX-License-Identifier: AGPL-3.0-or-later
//
// How an employment reads: its days, its amounts, and why the server refused a change of it.
import 'package:flutter/widgets.dart';

import '../../../core/codes/dk_code.dart';
import '../../../core/data/app_failure_from.dart';
import '../../../core/failure/app_failure.dart';
import '../../../core/i18n/app_format.dart';
import '../../../core/i18n/format_controller.dart';
import '../../../core/l10n/context_l10n.dart';
import '../../../core/privacy/private_values.dart' show privateValueMask;
import '../../../core/trace/refusal_text.dart';
import '../../../core/trace/trace_logger.dart';
import '../../../l10n/app_localizations.dart';
import '../domain/employment.dart';
import '../domain/employment_overview.dart';

/// The words of an employment in one place: the reader's language and formats, and whether the app is being [filmed].
class EmploymentWords {
  EmploymentWords(BuildContext context, {required this.filmed}) : l10n = context.l10n, format = appFormatOf(context);

  final AppLocalizations l10n;
  final AppFormat format;

  /// Hides the amounts.
  final bool filmed;

  /// A calendar day.
  String day(DateTime day) => format.dates(DateShape.date).format(day);

  /// The monthly amount of [pay], or that it is not given.
  String amount(EmploymentPay pay) => switch ((pay.monthlyAmountMinor, pay.currencyCode)) {
    (final int minor, final String currency) => l10n.employmentMonthly(sum(minor, currency)),
    _ => l10n.employmentAmountMissing,
  };

  /// [minor] in [currency], hidden while the app is filmed.
  String sum(int minor, String currency) => filmed ? privateValueMask : format.moneyIn(currency).formatMinor(minor);

  /// Since when [term] holds and, where it is known, its last day.
  String period(EmploymentTerm term) {
    final from = switch (term.validFrom) {
      null => l10n.employmentSinceUnknown,
      final first => l10n.employmentSince(day(first)),
    };
    final until = term.validUntil;
    return until == null ? from : l10n.employmentPeriod(from, day(dayBefore(until)));
  }

  /// The basis, the due day and the number of [pay], as far as they are given.
  List<String> details(EmploymentPay pay) => [
    if (pay.basis.isNotEmpty) l10n.employmentBasisIs(pay.basis),
    if (pay.dueDay case final day?) l10n.employmentDueOn(day),
    if (pay.employeeNumber.isNotEmpty) l10n.employmentNumberIs(pay.employeeNumber),
  ];

  /// [term] in one line.
  String line(EmploymentTerm term) => '${period(term)} · ${amount(term.pay)}';

  /// What changes next, or that nothing is planned.
  String next(EmploymentNextChange? change) => switch (change) {
    EmploymentNextChange(term: final term?) => l10n.employmentNextFrom(
      term.validFrom == null ? '' : day(term.validFrom!),
      amount(term.pay),
    ),
    EmploymentNextChange(lastDay: final last?) => l10n.employmentNextEnd(day(last)),
    _ => l10n.employmentNextNone,
  };
}

/// Whether [error] says that another revision was written since the employment was read.
bool employmentChangedMeanwhile(Object error) => switch (appFailureFrom(error)) {
  Refusal(code: DkCode.dko05) => true,
  _ => false,
};

/// What a page says when the server refused to show an employment; null for a failure worded by its kind.
String? employmentReadProblem(AppLocalizations l10n, Object error) => switch (appFailureFrom(error)) {
  Refusal(code: DkCode.dkn01) => l10n.employmentRefusedClosed,
  _ => null,
};

/// What a form says when a change of an employment failed with [error].
String employmentProblem(AppLocalizations l10n, Object error) {
  if (isTransientNetworkFailure(error)) return l10n.employmentLost;
  return switch (appFailureFrom(error)) {
    Refusal(code: DkCode.dko05) => l10n.employmentChanged,
    Refusal(code: DkCode.dkn01) => l10n.employmentRefusedClosed,
    Refusal(code: DkCode.dkg07 || DkCode.dkg31) => l10n.employmentRefusedRequest,
    Refusal(code: DkCode.dko01, :final details) => switch (details) {
      'employment_dates' => l10n.employmentRefusedDates,
      'employment_overlap' => l10n.employmentRefusedOverlap,
      'employment_amount' => l10n.employmentRefusedAmount,
      'employment_details' => l10n.employmentRefusedDetails,
      'employment_term_unknown' => l10n.employmentRefusedTerm,
      'employment_nothing_to_end' => l10n.employmentRefusedEnd,
      'account_details' => l10n.employmentRefusedAccount,
      'account_erased' => l10n.employmentRefusedErased,
      'employment_page' => l10n.employmentRefusedSwitch,
      _ => l10n.employmentRefusedUnknown,
    },
    Refusal() => knownRefusalText(l10n, error) ?? l10n.employmentRefusedUnknown,
    // the outcome is not known: the same request may be sent again
    TransportFailure() => l10n.employmentLost,
    _ => l10n.employmentRefusedUnknown,
  };
}
