// SPDX-License-Identifier: AGPL-3.0-or-later
//
// How a record is named in every calendar file the app hands out. The file itself is written by schedule_board_core
// (writeICalendar). Pure Dart.
import 'dart:convert';

import 'package:crypto/crypto.dart';

/// Which program wrote a file.
const calendarProductId = '-//DesKilo//Calendar//EN';

/// The name of the record that [what] names here: the same in every file, so a second import changes the event instead of
/// adding one, and a stranger with the file learns neither the record nor the server.
String calendarUid(String what) => '${sha256.convert(utf8.encode(what))}@deskilo.app';

/// `deskilo-20260329-1a2b3c4d.ics`, for one event at [start] named [uid]: the day and a piece of the name, and nothing of
/// whose it is or where, for a file's name travels further than the file.
String calendarFileName(DateTime start, String uid) =>
    'deskilo-${start.toUtc().toIso8601String().substring(0, 10).replaceAll('-', '')}-${uid.substring(0, 8)}.ics';
