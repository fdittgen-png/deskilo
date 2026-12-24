// SPDX-License-Identifier: AGPL-3.0-or-later
//
// How a person leads a class, as the calendars of the server say it (calendar_items, me_calendar_page).

/// The part a person has in a class they lead: they teach it or they organise it.
enum ClassRole {
  teacher('teacher'),
  organiser('organiser');

  const ClassRole(this.wire);

  /// The word the server writes.
  final String wire;

  /// The role [wire] names; null when the person does not lead the class, or for a role this app does not know.
  static ClassRole? of(String? wire) => values.where((r) => r.wire == wire).firstOrNull;
}
