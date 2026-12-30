// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The refusals of putting a business to rest, of waking it and of confirming who somebody was on its old server, in words: each reason
// the server gives under its code.
import 'package:intl/intl.dart';

import '../../l10n/app_localizations.dart';
import '../codes/dk_code.dart';
import '../data/server_error.dart';

/// The sentence of a refusal about a business at rest, by the reason in its details; null for any other error.
String? businessRestRefusalText(AppLocalizations l10n, Object error) {
  final details = serverErrorDetails(error) ?? '';
  return switch (serverErrorCode(error)) {
    DkCode.dkr25 when details.contains('"busy"') => l10n.refusalRestBusy,
    DkCode.dkr26 when details.contains('"unknown_business"') => l10n.refusalRestUnknown,
    DkCode.dkr26 when details.contains('"half_done"') => l10n.refusalRestHalfDone,
    DkCode.dkr26 when details.contains('"not_at_rest"') => l10n.refusalRestNotAtRest,
    DkCode.dkr26 when details.contains('"arrived"') => l10n.businessRestArrivedWhy,
    DkCode.dkr26 when details.contains('"moved_away"') => l10n.businessRestMovedWhy,
    DkCode.dkr26 when details.contains('"note_too_long"') => l10n.refusalRestNote,
    DkCode.dkr26 when details.contains('"reason_missing"') => l10n.refusalRestReason,
    DkCode.dkr27 when details.contains('"not_owner"') => l10n.refusalMoveNotOwner,
    DkCode.dkr27 when details.contains('"second_factor"') => l10n.refusalMoveSecondFactor,
    DkCode.dkr27 when details.contains('"place_text"') => l10n.refusalMovePlaceText,
    DkCode.dkr27 when details.contains('"other_business"') => l10n.refusalMoveOtherBusiness,
    DkCode.dkr27 when details.contains('"same_server"') => l10n.refusalMoveSameServer,
    DkCode.dkr27 when details.contains('"place_taken"') => l10n.refusalMovePlaceTaken,
    DkCode.dkr27 when details.contains('"released"') => l10n.refusalMoveReleased,
    DkCode.dkr27 when details.contains('"not_moved"') => l10n.refusalOldNotMoved,
    DkCode.dkr27 when details.contains('"records_go"') => l10n.refusalOldRecordsGo,
    DkCode.dkr27 when details.contains('"not_asked"') => l10n.refusalOldNotAsked,
    DkCode.dkr27 when details.contains('"name"') => l10n.refusalOldName,
    DkCode.dkr27 when details.contains('"file_first"') => l10n.oldRecordsFileFirst,
    final code => moveCodeRefusalText(l10n, code, details),
  };
}

/// The sentence of a refused code of a move, on the old server that shows it and on the new one that asks for it.
String? moveCodeRefusalText(AppLocalizations l10n, String? code, String details) => switch (code) {
    DkCode.dkr28 => l10n.refusalMoveCodeUnknown,
    DkCode.dkr29 when details.contains('"taken"') => l10n.refusalMoveCodeTaken(_dayOf(l10n, details)),
    DkCode.dkr29 => l10n.refusalMoveCodeUsed(_dayOf(l10n, details)),
    DkCode.dkr30 => l10n.refusalMoveCodeMember,
    DkCode.dkr31 => l10n.refusalMoveCodeRests,
    DkCode.dkr32 => l10n.refusalMoveCodeTries,
    DkCode.dkr33 => l10n.refusalMoveNoCode,
    DkCode.dkr34 => l10n.refusalMovePaused,
    DkCode.dkr35 when details.contains('"ended"') => l10n.refusalMoveEnded,
    DkCode.dkr35 => l10n.refusalMoveGone,
    DkCode.dkr36 when details.contains('"replaced"') => l10n.refusalMoveCodeReplaced,
    DkCode.dkr36 when details.contains('"expired"') => l10n.refusalMoveCodeExpired(_dayOf(l10n, details)),
    DkCode.dkr36 when details.contains('"unknown"') => l10n.refusalMoveOwnerUnknown,
    DkCode.dkr36 when details.contains('"taken"') => l10n.refusalMoveOwnerTaken,
    DkCode.dkr36 when details.contains('"reason_missing"') => l10n.refusalMoveEndReason,
    DkCode.dkr36 when details.contains('"self"') => l10n.refusalMoveEndSelf,
    DkCode.dkr36 when details.contains('"not_here"') => l10n.refusalMoveEndNotHere,
    DkCode.dkr36 when details.contains('"too_late"') => l10n.refusalMoveEndLate,
    _ => null,
  };

/// The day in the [details] of a refusal, as the reader writes a day; the server gives it in the time zone of the business.
String _dayOf(AppLocalizations l10n, String details) {
  final day = DateTime.tryParse(RegExp(r'"day": *"(\d{4}-\d{2}-\d{2})"').firstMatch(details)?.group(1) ?? '');
  return day == null ? '?' : DateFormat.yMMMd(l10n.localeName).format(day);
}
