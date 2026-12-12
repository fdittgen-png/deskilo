// SPDX-License-Identifier: AGPL-3.0-or-later
DateTime projectEnd(DateTime day, int count, String unit) {
  if (unit == 'Months') {
    final last = DateTime(day.year, day.month + count + 1, 0);
    return day.day > last.day
        ? last
        : DateTime(last.year, last.month, day.day - 1);
  }
  return DateTime(
    day.year,
    day.month,
    day.day + count * (unit == 'Weeks' ? 7 : 1) - 1,
  );
}
