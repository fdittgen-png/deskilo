// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The refusals of putting a business to rest and of waking it, in words: each reason the server gives under its code.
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
    _ => null,
  };
}
