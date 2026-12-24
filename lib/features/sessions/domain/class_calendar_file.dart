// SPDX-License-Identifier: AGPL-3.0-or-later
import '../../../core/calendar/calendar_uid.dart';

/// What the class [booking] of [workspace] is called in every calendar file: by the booking of whoever holds a place in it,
/// else by the class.
String classUid(String workspace, String booking) => calendarUid('deskilo-class␟$workspace␟$booking');
