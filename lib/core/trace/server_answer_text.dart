// SPDX-License-Identifier: AGPL-3.0-or-later
import '../../l10n/app_localizations.dart';
import '../backend/write_may_be_saved.dart';
import '../data/app_failure_from.dart';
import '../failure/app_failure.dart';
import 'trace_logger.dart';

/// What to say when the server took a request and did not finish it: that
/// nothing was saved, when it undid everything, or that it is not known, when
/// its database went away. Null for every other failure, a lost connection of
/// the device included, which keeps the words it has.
String? serverAnswerText(AppLocalizations l10n, Object error) => switch (appFailureFrom(error)) {
  TransportFailure(nothingDone: true) => l10n.failureServerTooSlow,
  TransportFailure(code: _?) => l10n.failureServerNoAnswer,
  _ => null,
};

/// What to say when the connection was lost with [error]: that nothing was sent where the server was never reached, else
/// that who was saving something looks for it first, because the request may have arrived. Null for every other failure.
String? connectionLostText(AppLocalizations l10n, Object error) => switch (error) {
  _ when !isTransientNetworkFailure(error) => null,
  _ when serverNeverReached(error) => l10n.errorOffline,
  _ => l10n.errorConnectionLost,
};

/// What to say of a write that failed with [error] without a definite answer:
/// [serverAnswerText], or that it is not known whether it was saved when the
/// connection was lost or the answer could not be read. Null when the server
/// refused it: nothing was saved.
String? unansweredWriteText(AppLocalizations l10n, Object error) =>
    serverAnswerText(l10n, error) ?? (writeMayBeSaved(error) ? l10n.failureServerNoAnswer : null);
