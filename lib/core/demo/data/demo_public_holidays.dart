// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The public holidays of a year as the Demo's server reckons them: the days and keys of `public_holidays`.
import 'package:deskilo/core/codes/pg_code.dart';
import 'package:deskilo/features/workspace/domain/public_holidays.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

/// Easter Sunday of [year], by the calendar's own reckoning (the Gregorian computus).
DateTime easterSunday(int year) {
  final a = year % 19, b = year ~/ 100, c = year % 100;
  final h = (19 * a + b - b ~/ 4 - (b - (b + 8) ~/ 25 + 1) ~/ 3 + 15) % 30;
  final l = (32 + 2 * (b % 4) + 2 * (c ~/ 4) - h - c % 4) % 7;
  final m = (a + 11 * h + 22 * l) ~/ 451;
  final n = h + l - 7 * m + 114;
  return DateTime(year, n ~/ 31, n % 31 + 1);
}

/// The public holidays of [country] in [year], none of them locked or there yet; a country without rules is refused, as
/// the server refuses it.
List<HolidayDay> demoPublicHolidays(String country, int year) {
  final easter = easterSunday(year);
  DateTime fromEaster(int days) => DateTime(year, easter.month, easter.day + days);
  final days = switch (country.toUpperCase()) {
    'FR' => {
      'newYear': DateTime(year),
      'easterMonday': fromEaster(1),
      'labourDay': DateTime(year, 5),
      'victory1945': DateTime(year, 5, 8),
      'ascension': fromEaster(39),
      'whitMonday': fromEaster(50),
      'nationalDay': DateTime(year, 7, 14),
      'assumption': DateTime(year, 8, 15),
      'allSaints': DateTime(year, 11),
      'armistice': DateTime(year, 11, 11),
      'christmas': DateTime(year, 12, 25),
    },
    'DE' => {
      'newYear': DateTime(year),
      'goodFriday': fromEaster(-2),
      'easterMonday': fromEaster(1),
      'labourDay': DateTime(year, 5),
      'ascension': fromEaster(39),
      'whitMonday': fromEaster(50),
      'germanUnity': DateTime(year, 10, 3),
      'christmas': DateTime(year, 12, 25),
      'boxingDay': DateTime(year, 12, 26),
    },
    _ => throw PostgrestException(
      message: 'no public-holiday rules for country $country',
      code: PgCode.invalidParameterValue,
    ),
  };
  return [
    for (final MapEntry(:key, value: day) in days.entries) (day: day, key: key, locked: false, present: false),
  ]..sort((a, b) => a.day.compareTo(b.day));
}
