// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #5136 -- a failure the app cannot explain still tells the person where to
// take it. A message says what happened, what caused it and how to fix it;
// when the cause is not known, the sentence of what happened is followed by
// the two places a report goes to: the project's issues and its author. The
// About section shows the same two; they are named once, here.
import '../../l10n/app_localizations.dart';
import '../links/external_hosts.dart';
import '../trace/support_number.dart';

/// Where a problem with the app is reported.
abstract final class ProblemReport {
  /// The project's issues: a new report.
  static const String issuesUrl = '${ExternalHosts.repository}/issues/new';

  /// The author's address, for a report written by e-mail.
  static const String contact = 'fdittgen@gmail.com';
}

/// [what] happened (a whole sentence, with how to try again where there is a
/// way), followed by the admission that the cause is not known and by where
/// to report it. For the failures nothing more precise can be said of: a
/// known refusal, a lost connection or a held validation has its own sentence.
/// The number of the failure follows where it is known ([sayingOf]).
String causeUnknown(AppLocalizations l10n, String what) => withSupportNumber(
  l10n,
  l10n.failureCauseUnknown(what, ProblemReport.issuesUrl, ProblemReport.contact),
  supportNumberSaid,
);

/// [sentence] followed by the [number] its failure is found by, or alone without one.
String withSupportNumber(AppLocalizations l10n, String sentence, String? number) =>
    number == null ? sentence : '$sentence ${l10n.failureSupportNumber(number)}';
