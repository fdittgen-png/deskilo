// SPDX-License-Identifier: AGPL-3.0-or-later
//
// How an employment reads: its days, its amounts, and why the server refused a change of it.
import 'package:flutter/widgets.dart';

import '../../../core/failure/problem_report.dart';
import '../../../core/i18n/app_format.dart';
import '../../../core/i18n/format_controller.dart';
import '../../../core/l10n/context_l10n.dart';
import '../../../core/privacy/private_values.dart' show privateValueMask;
import '../../../core/trace/feature_refusals.dart';
import '../../../core/trace/refusal_text.dart';
import '../../../core/trace/trace_logger.dart';
import '../../../l10n/app_localizations.dart';
import '../application/employment_commands.dart';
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

  /// The day of an instant, on the clock the reader asked for.
  String when(DateTime instant) => day(format.wall(instant));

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
bool employmentChangedMeanwhile(Object error) => EmploymentRefusal.of(error) == EmploymentRefusal.changed;

/// What a page says when the server refused to show an employment; null for a failure worded by its kind.
String? employmentReadProblem(AppLocalizations l10n, Object error) =>
    EmploymentRefusal.of(error) == EmploymentRefusal.closed ? l10n.employmentRefusedClosed : null;

/// What a form says when a change of an employment failed with [error].
String employmentProblem(AppLocalizations l10n, Object error) =>
    _refusalText(l10n, isTransientNetworkFailure(error) ? EmploymentRefusal.unanswered : EmploymentRefusal.of(error)) ??
    knownRefusalText(l10n, error) ??
    causeUnknown(l10n, l10n.employmentRefusedUnknown);

/// The sentence of [refusal]; null for what is not about an employment.
String? _refusalText(AppLocalizations l10n, EmploymentRefusal refusal) => switch (refusal) {
  EmploymentRefusal.changed => l10n.employmentChanged,
  EmploymentRefusal.closed => l10n.employmentRefusedClosed,
  EmploymentRefusal.otherRequest => l10n.employmentRefusedRequest,
  EmploymentRefusal.unanswered => l10n.employmentLost,
  EmploymentRefusal.dates => l10n.employmentRefusedDates,
  EmploymentRefusal.overlap => l10n.employmentRefusedOverlap,
  EmploymentRefusal.amount => l10n.employmentRefusedAmount,
  EmploymentRefusal.details => l10n.employmentRefusedDetails,
  EmploymentRefusal.termGone => l10n.employmentRefusedTerm,
  EmploymentRefusal.nothingToEnd => l10n.employmentRefusedEnd,
  EmploymentRefusal.account => l10n.employmentRefusedAccount,
  EmploymentRefusal.accountErased => l10n.employmentRefusedErased,
  EmploymentRefusal.hasTerms => l10n.employmentRefusedSwitch,
  EmploymentRefusal.unnamed => causeUnknown(l10n, l10n.employmentRefusedUnknown),
  EmploymentRefusal.other => null,
};

/// Gives the app the sentences of an employment's refusals, so that every place that meets one says the same.
void registerEmploymentRefusals() => FeatureRefusals.register(_employmentWords);

/// The sentence of the employment refusal [code] and [details] name, or null when they name none.
String? _employmentWords(AppLocalizations l10n, String code, String? details) =>
    switch (EmploymentRefusal.named(code, details)) {
      null => null,
      final refusal => _refusalText(l10n, refusal),
    };
