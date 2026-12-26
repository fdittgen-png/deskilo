// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What the pages of the projects say of the booking an event was made of, and of a booking that became none.
import '../../../core/backend/write_may_be_saved.dart';
import '../../../l10n/app_localizations.dart';
import '../application/project_refusal.dart';
import '../domain/project_booking.dart';
import 'project_words.dart';

/// How far [booking] is. Who may not see it reads only that a place is reserved, or that it was cancelled.
String projectBookingText(AppLocalizations l10n, ProjectBooking booking) {
  final state = switch (booking.state) {
    ProjectBookingState.cancelled || ProjectBookingState.released => l10n.projectsBookingCancelled,
    ProjectBookingState.checkedIn when booking.id != null => l10n.projectsBookingCheckedIn,
    ProjectBookingState.completed when booking.id != null => l10n.projectsBookingCompleted,
    _ => l10n.projectsBookingReserved,
  };
  return booking.moved && booking.id != null && !booking.gone ? '$state. ${l10n.projectsBookingMoved}' : state;
}

/// Why a booking was not filed on its project, by what the server named in [error].
String projectBookingFailureText(AppLocalizations l10n, Object error) =>
    writeMayBeSaved(error)
    ? projectFailureText(l10n, error)
    : switch (ProjectBookingRefusal.of(error)) {
        ProjectBookingRefusal.undecided => l10n.projectsBookingUndecided,
        ProjectBookingRefusal.cancelled || ProjectBookingRefusal.unknown => l10n.projectsBookingGone,
        ProjectBookingRefusal.notTheirs => l10n.projectsBookingNotYours,
        ProjectBookingRefusal.mayNotBook => l10n.projectsBookingNotAllowed,
        ProjectBookingRefusal.notOnTeam => l10n.projectsBookingNotOnTeam,
        ProjectBookingRefusal.outsideProject => l10n.projectsBookingOutside,
        ProjectBookingRefusal.closed || null => projectFailureText(l10n, error),
      };
