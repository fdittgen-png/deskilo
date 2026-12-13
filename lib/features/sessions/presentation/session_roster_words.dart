// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3635 (studio S6) -- the words of a place's state on the roster.
import '../../../l10n/app_localizations.dart';
import '../domain/session_roster.dart';

/// The sentence of a place's [state]; empty for a state this app does not know.
String rosterStateWords(AppLocalizations l10n, RosterPlaceState state) =>
    switch (state) {
      RosterPlaceState.booked => l10n.sessionRosterStateBooked,
      RosterPlaceState.held => l10n.sessionRosterStateHeld,
      RosterPlaceState.attended => l10n.sessionRosterStateAttended,
      RosterPlaceState.noShow => l10n.sessionRosterStateNoShow,
      RosterPlaceState.unknown => '',
    };

/// How a person who came was checked in, when it was not by staff from the roster: from the app or at the door; null
/// otherwise.
String? rosterViaWords(AppLocalizations l10n, RosterCheckInPath path) => switch (path) {
  RosterCheckInPath.me => l10n.sessionRosterViaMe,
  RosterCheckInPath.door => l10n.sessionRosterViaDoor,
  RosterCheckInPath.roster || RosterCheckInPath.unknown => null,
};
