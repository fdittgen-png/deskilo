// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A date is typed or picked, and an amount accepts only an amount: the
// form kit's `AppDateField` (lib/core/ui/date_field.dart) and
// `AppAmountField` (lib/core/ui/amount_field.dart). What has not moved to
// them yet is counted here, and each count may only FALL:
//
//   * a picker-only date: a `showAppDatePicker(` call outside the date field,
//     where a desktop keyboard cannot type the date;
//   * a numeric keyboard (`TextInputType.number…`) whose field names no
//     input formatter, so every character a desktop keyboard sends is
//     accepted; the amount field brings its own and is not counted.
//
// A change that lowers a count lowers its ceiling in the same commit (the
// failure prints the number), so the ground taken is kept.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'lint_sources.dart';

/// Measured after the money module's dates and amounts moved (#3612).
const int _pickerOnlyDateCeiling = 9; // #5858 the days of a board: its package opened Flutter's own picker and was not counted (8 -> 9)
const int _numericWithoutFormatterCeiling = 54; // the lease's months, deposit and amount take digits only (55 -> 54); the amount of a validation rule is the kit's amount field (56 -> 55); the recorder's capture, which only asks whether a field is numeric, is in its package (57 -> 56); a carnet and a service are chosen, their month is stepped, and the prices of a member are rows of one field (61 -> 57); the arrived quantity of a delivery takes digits only (62 -> 61); #5419 the service's price is the kit's amount field (63 -> 62); #5227 the tax reference threshold and its stamp-duty charge are the kit's amount fields (65 -> 63); #4795 slice 6 the accessory's supplement is the kit's amount field (66 -> 65); #4689 the pricing page's amounts and numbers are the kit's fields with their formatters, in tasks (74 -> 66); #4659 the change by law's new rate is the kit's field with its formatter (75 -> 74); #4501 the Italian declarant role is picked (76 -> 75)

const _dateField = 'lib/core/ui/date_field.dart';
const _amountField = 'lib/core/ui/amount_field.dart';

/// How far around a keyboard type the field's formatter may stand.
const _fieldWindow = 10;

final _picker = RegExp(r'\bshowAppDatePicker\(');

/// The entry point itself defines the call it is counted by.
const _pickerEntryPoint = 'lib/core/ui/app_date_picker.dart';
// a keyboard that is only compared with, as the recorder does, is no field
final _numericKeyboard = RegExp(
  r'(?<!== )TextInputType\.(number\b|numberWithOptions\()',
);

List<File> _lib(String except) =>
    appAndPackageFiles().where((f) => f.path != except).toList();

/// The lines of [file] that are code, comment lines blanked so the line
/// numbers stay.
List<String> _code(File file) => [
  for (final line in file.readAsLinesSync())
    if (line.trimLeft().startsWith('//')) '' else line,
];

int _pickerOnlyDates() {
  var n = 0;
  for (final f in _lib(_dateField)) {
    if (f.path == _pickerEntryPoint) continue;
    for (final line in _code(f)) {
      n += _picker.allMatches(line).length;
    }
  }
  return n;
}

int _numericWithoutFormatter() {
  var n = 0;
  for (final f in _lib(_amountField)) {
    final lines = _code(f);
    for (var i = 0; i < lines.length; i++) {
      if (!_numericKeyboard.hasMatch(lines[i])) continue;
      final from = (i - _fieldWindow).clamp(0, lines.length);
      final to = (i + _fieldWindow).clamp(0, lines.length);
      if (!lines.sublist(from, to).join('\n').contains('inputFormatters')) {
        n++;
      }
    }
  }
  return n;
}

void _ratchet(String what, int count, int ceiling, String use) {
  expect(
    count,
    lessThanOrEqualTo(ceiling),
    reason: '$what grew to $count (ceiling $ceiling). Use $use instead.',
  );
  expect(
    count,
    ceiling,
    reason:
        '$what fell to $count — lower the ceiling to $count in this '
        'commit, so the next change cannot win the ground back.',
  );
}

void main() {
  test('picker-only date fields only ever decrease', () {
    _ratchet(
      'showAppDatePicker outside AppDateField',
      _pickerOnlyDates(),
      _pickerOnlyDateCeiling,
      'AppDateField (lib/core/ui/date_field.dart)',
    );
  });

  test('numeric fields without a formatter only ever decrease', () {
    _ratchet(
      'A numeric keyboard without an input formatter',
      _numericWithoutFormatter(),
      _numericWithoutFormatterCeiling,
      'AppAmountField (lib/core/ui/amount_field.dart) for an amount, or '
          'an input formatter',
    );
  });

  test('the two fields themselves are what the counts point to', () {
    expect(File(_dateField).readAsStringSync(), contains('showAppDatePicker('));
    expect(File(_amountField).readAsStringSync(), contains('inputFormatters'));
  });
}
