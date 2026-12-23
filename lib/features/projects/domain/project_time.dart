// SPDX-License-Identifier: AGPL-3.0-or-later
//
// How long a piece of work took, as people write it: "2 d", "7.5 h", "1:30" or "90 min".
import '../../../core/format/decimal_input.dart';

/// The hours of one day of work.
const projectDayHours = 8;

const _hourMinutes = 60;

/// The longest time one entry holds, a year of minutes: the server's own bound.
const _longest = 525600;

/// The words for a day, an hour and a minute in the languages of the app.
const _days = {
  'd', 'day', 'days', 't', 'tag', 'tage', 'tagen', 'j', 'jour', 'jours', 'día', 'días', 'dia', 'dias', //
  'g', 'giorno', 'giorni',
};
const _hours = {'h', 'hour', 'hours', 'std', 'stunde', 'stunden', 'heure', 'heures', 'hora', 'horas', 'ora', 'ore'};
const _minutes = {'min', 'minute', 'minutes', 'minuten', 'minuto', 'minutos', 'minuti'};

final _clock = RegExp(r'^(\d+)(?::|\s*h\s*)([0-5]\d)(?:\s*min)?$');
final _measure = RegExp(r'^([\d.,]+)\s*(\p{L}*)[.]?$', unicode: true);

/// The whole minutes [raw] means; null when it is no time. A number alone is hours.
int? readProjectMinutes(String raw) {
  final text = raw.trim().toLowerCase();
  if (_clock.firstMatch(text) case final m?) {
    return _within(int.parse(m[1]!) * _hourMinutes + int.parse(m[2]!));
  }
  final m = _measure.firstMatch(text);
  final count = m == null ? null : num.tryParse(decimalTextFromInput(m[1]!, grouping: false) ?? '');
  if (m == null || count == null) return null;
  final unit = switch (m[2]!) {
    final u when _days.contains(u) => projectDayHours * _hourMinutes,
    final u when u.isEmpty || _hours.contains(u) => _hourMinutes,
    final u when _minutes.contains(u) => 1,
    _ => null,
  };
  return unit == null ? null : _within((count * unit).round());
}

int? _within(int minutes) => minutes > 0 && minutes <= _longest ? minutes : null;

/// Whether [raw] is written in days, so that its hours are worth saying.
bool writtenInDays(String raw) => _days.contains(_measure.firstMatch(raw.trim().toLowerCase())?[2]);

/// [minutes] as the field holds them when it opens on a time already known.
String projectTimeInput(int minutes) => switch ((minutes ~/ _hourMinutes, minutes % _hourMinutes)) {
  (0, final rest) => '$rest min',
  (final hours, 0) => '$hours h',
  (final hours, final rest) => '$hours:${rest.toString().padLeft(2, '0')}',
};
