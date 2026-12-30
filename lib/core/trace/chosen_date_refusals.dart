// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The refusals about the chosen date of a test business, in words: each reason the server gives under its code.
import '../../l10n/app_localizations.dart';
import '../codes/dk_code.dart';
import '../data/server_error.dart';

/// Whether a chosen time was refused because the clocks go back over it, so that it exists twice.
bool chosenTimeComesTwice(Object error) =>
    serverErrorCode(error) == DkCode.dkt04 && (serverErrorDetails(error) ?? '').contains('"twice"');

/// The sentence of a refusal about the chosen date of a test business, by the reason in its details; null for any other error.
String? chosenDateRefusalText(AppLocalizations l10n, Object error) {
  final details = serverErrorDetails(error) ?? '';
  return switch (serverErrorCode(error)) {
    DkCode.dkt02 when details.contains('"was_real"') => l10n.refusalClockWasReal,
    DkCode.dkt02 when details.contains('"stays_test"') => l10n.refusalClockStaysTest,
    DkCode.dkt02 when details.contains('"switched_off"') => l10n.refusalClockOff,
    DkCode.dkt02 when details.contains('"live_tse"') => l10n.refusalClockLiveTse,
    DkCode.dkt02 when details.contains('_stays"') => l10n.refusalClockKept,
    DkCode.dkt02 => l10n.refusalClockReal,
    DkCode.dkt03 => l10n.refusalClockChanged,
    DkCode.dkt04 when details.contains('"missing"') => l10n.refusalClockMissing,
    DkCode.dkt04 when details.contains('"twice"') => l10n.refusalClockTwice,
    DkCode.dkt04 => l10n.refusalClockNoDate,
    DkCode.dkt05 => l10n.refusalClockOutside,
    DkCode.dkt06 => l10n.refusalClockStopped,
    _ => null,
  };
}
