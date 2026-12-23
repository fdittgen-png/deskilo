// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A time typed as people write it is read as minutes: days of eight hours, hours, minutes, or hours and minutes, in the
// words of the five languages. What is no time is not guessed.
import 'package:deskilo/features/projects/domain/project_time.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('a day is eight hours', () => expect(projectDayHours, 8));

  const read = {
    '2 d': 960,
    '2d': 960,
    '0,5 d': 240,
    '1 day': 480,
    '2 Tage': 960,
    '2 T': 960,
    '3 jours': 1440,
    '2 j': 960,
    '1 día': 480,
    '2 g': 960,
    '2 giorni': 960,
    '7.5 h': 450,
    '7,5 h': 450,
    '7,5 Std.': 450,
    '2 heures': 120,
    '3 horas': 180,
    '1 ora': 60,
    '8': 480,
    '1:30': 90,
    '0:05': 5,
    '1h30': 90,
    '1 h 30 min': 90,
    '90 min': 90,
    '90 Minuten': 90,
    '0.33 h': 20,
  };
  for (final MapEntry(key: text, value: minutes) in read.entries) {
    test('"$text" is $minutes minutes', () => expect(readProjectMinutes(text), minutes));
  }

  for (final text in ['', 'soon', '0', '0 min', '-2 h', '1:75', '2 x', '1.234,5 h', '9999 d']) {
    test('"$text" is no time', () => expect(readProjectMinutes(text), isNull));
  }

  test('a time held is written so that it reads back the same', () {
    for (final (minutes, text) in [(960, '16 h'), (90, '1:30'), (45, '45 min'), (65, '1:05')]) {
      expect(projectTimeInput(minutes), text);
      expect(readProjectMinutes(text), minutes);
    }
  });
}
