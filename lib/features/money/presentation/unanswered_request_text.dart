// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What a form says when the request it sent under an id was not taken: refused, or without an answer, which is never said
// as refused.
import '../../../core/backend/write_may_be_saved.dart';
import '../../../core/failure/problem_report.dart';
import '../../../core/trace/guarded.dart';
import '../../../l10n/app_localizations.dart';

/// Whether a request that failed with [error] may stand all the same.
bool requestMayStand(Object error) => writeMayBeSaved(error);

/// The sentence for a request that failed with [error]: that it may stand and is sent again as it is, or why it was not
/// taken.
String requestFailureText(AppLocalizations l10n, Object error) =>
    requestMayStand(error)
    ? l10n.requestUnanswered
    : guardedFailureText(
        l10n,
        error,
        otherwise: causeUnknown(l10n, l10n.failureNothingSaved),
      );
