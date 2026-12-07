// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4690 -- the server's answer to a saved timetable entry names the days whose class it did not make because a booking
// holds the room's place then; the planner says so (a skip is never silent).
import 'package:deskilo/features/sessions/domain/session_timetable.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('the skipped days are read from the answer', () {
    final saved = TimetableSaved.fromJson(const {
      'entry_id': 'e-1',
      'revision': 1,
      'sessions': {
        'made': 3,
        'changed': 0,
        'cancelled': 0,
        'affected': <Object?>[],
        'skipped': [
          {'date': '2030-03-05', 'reason': 'room_place_booked'},
          {'date': '2030-03-12', 'reason': 'room_place_booked'},
        ],
      },
    });
    expect(saved.made, 3);
    expect(saved.skipped, [DateTime(2030, 3, 5), DateTime(2030, 3, 12)]);
  });

  test('an answer from before the guard skips nothing', () {
    final saved = TimetableSaved.fromJson(const {
      'entry_id': 'e-1',
      'revision': 1,
      'sessions': {
        'made': 1,
        'changed': 0,
        'cancelled': 0,
        'affected': <Object?>[],
      },
    });
    expect(saved.skipped, isEmpty);
  });
}
