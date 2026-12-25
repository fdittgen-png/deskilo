// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What the server refuses about one field of the timetable's sheet, by the detail it names. Pure: a detail that names none
// of these is none.

/// The field of the sheet a refusal is said beside, by the key the form knows it under.
enum TimetableFieldRefusal {
  classMalformed('class_malformed', 'service'),
  serviceNotOffered('service_not_offered', 'service'),
  weekdays('weekdays_malformed', 'weekdays'),
  teacherUnknown('practitioner_unknown', 'practitioner'),
  ownNameMissing('practitioner_name_missing', 'practitioner'),
  teacherService('practitioner_service', 'practitioner'),
  teacherActivity('practitioner_activity', 'practitioner'),
  teacherTaken('practitioner_taken', 'practitioner'),
  teacherAway('practitioner_away', 'practitioner'),
  travelShort('travel_short', 'practitioner'),
  roomRequired('room_required', 'room'),
  roomTaken('room_taken', 'room'),
  roomActivity('room_activity', 'room'),
  roomEngagement('room_engagement', 'room'),
  roomTooSmall('room_too_small', 'entryCapacity');

  const TimetableFieldRefusal(this.wire, this.fieldKey);

  final String wire;
  final String fieldKey;

  /// What [details] names, null for anything else.
  static TimetableFieldRefusal? of(String? details) => values.where((known) => known.wire == details).firstOrNull;
}
