// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The refusals of recording that a refused status message was settled with the operator of another server, in words.
import '../../l10n/app_localizations.dart';
import '../codes/dk_code.dart';
import '../data/server_error.dart';

/// The sentence of a refusal about the note of settled messages, by the reason in its details; null for any other error.
String? settledStatusRefusalText(AppLocalizations l10n, Object error) {
  if (serverErrorCode(error) != DkCode.dkn02) return null;
  final details = serverErrorDetails(error) ?? '';
  if (details.contains('"settle_note_missing"')) return l10n.settledStatusesNoteMissing;
  return details.contains('"settle_note_too_long"') ? l10n.refusalRestNote : null;
}
