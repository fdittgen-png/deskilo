// SPDX-License-Identifier: AGPL-3.0-or-later
import '../../l10n/app_localizations.dart';
import '../data/app_failure_from.dart';
import '../failure/app_failure.dart';

/// What to say when the server took a request and did not finish it: that
/// nothing was saved, when it undid everything, or that it is not known, when
/// its database went away. Null for every other failure, a lost connection of
/// the device included, which keeps the words it has.
String? serverAnswerText(AppLocalizations l10n, Object error) => switch (appFailureFrom(error)) {
  TransportFailure(nothingDone: true) => l10n.failureServerTooSlow,
  TransportFailure(code: _?) => l10n.failureServerNoAnswer,
  _ => null,
};
