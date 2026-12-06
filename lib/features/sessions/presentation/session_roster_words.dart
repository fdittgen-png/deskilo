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
