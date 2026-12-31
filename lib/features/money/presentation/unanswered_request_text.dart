// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What a form says of the request it sent under an id: not taken, without an answer, which is never said as refused, or,
// asked again after that, what became of it meanwhile.
import 'package:flutter/widgets.dart';

import '../../../core/backend/write_may_be_saved.dart';
import '../../../core/failure/problem_report.dart';
import '../../../core/l10n/context_l10n.dart';
import '../../../core/trace/guarded.dart';
import '../../../core/ui/app_snack.dart';
import '../../../l10n/app_localizations.dart';

/// Whether a request that failed with [error] may stand all the same.
bool requestMayStand(Object error) => writeMayBeSaved(error);

/// The sentence for a request that failed with [error]: that it may stand and is sent again as it is, or why it was not
/// taken.
String requestFailureText(AppLocalizations l10n, Object error) =>
    requestMayStand(error)
    ? l10n.requestUnanswered
    : requestRefusalText(l10n, error, otherwise: l10n.failureNothingSaved);

/// Why something was refused, or, where the reason is not known, [otherwise] with that said.
String requestRefusalText(AppLocalizations l10n, Object error, {required String otherwise}) =>
    guardedFailureText(l10n, error, otherwise: causeUnknown(l10n, otherwise));

/// What became of a request that somebody else decides.
enum RequestFate {
  /// Nobody decided it yet.
  waits,

  /// It was approved.
  approved,

  /// It was declined, ran out or was ended: what is sent next is a new request.
  gone,

  /// It is recorded; what became of it could not be read.
  unread,
}

/// Says in [context] that a request is recorded and what became of it, [waits] being the words for one that waits. One
/// that no longer stands is not said here: its sentence is answered, for the form to stay open with. What was said of an
/// earlier press goes: it is no longer so.
String? sayRequestFate(BuildContext context, RequestFate fate, {required String waits}) {
  final l10n = context.l10n;
  switch (fate) {
    case RequestFate.waits:
      AppSnack.success(context, waits, replace: true);
    case RequestFate.approved:
      AppSnack.success(context, l10n.requestApprovedMeanwhile, replace: true);
    case RequestFate.unread:
      AppSnack.info(context, l10n.requestStandsUnread, replace: true);
    case RequestFate.gone:
      return l10n.requestNoLongerStands;
  }
  return null;
}
