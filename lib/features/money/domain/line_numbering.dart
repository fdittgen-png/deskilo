// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4996 -- the line numbers of a quotation and a sales order, every rule in one
// place. A line number is the digit string as it was typed or given (`0010`,
// `007`: leading zeros kept), one to four digits, worth 1 to 9999; sorting, the
// room between two lines and uniqueness read its numeric value, so `007` and
// `0007` are the same number. A number this unit gives is written with four
// digits. A new document numbers its lines step, 2 x step, ... (the business's
// `quotes.line_number_step`, 10 by default); a line added at the end takes the
// last number plus the step; a line inserted or moved between two takes the
// midpoint of its neighbours, rounded down (half the first number at the top),
// and no other line changes. Only when no number is free at that place do the
// following lines move up by one, as far as the next gap (the lines before move
// down instead when the following ones would pass 9999), and the result names
// every line that changed. Renumber sets every line back to the series.
// `public.document_lines_numbered` (1161) holds the same rules on the server.
import 'package:meta/meta.dart';

import '../../../core/settings/setting_defaults.g.dart';
import '../../../core/settings/settings.dart';

/// The highest line number: four digits.
@visibleForTesting
const lineNumberMax = 9999;

/// How many digits a number this unit gives is written with.
const lineNumberWidth = 4;

final _digits = RegExp(r'^[0-9]+$');

/// The setting that holds the step between two numbers.
@visibleForTesting
const lineNumberStepKey = 'quotes.line_number_step';

/// The step the business set ([lineNumberStepKey]); the registry's default until it sets one.
int lineNumberStep(SettingsSet? settings) =>
    settings != null && settings.definitions.containsKey(lineNumberStepKey)
    ? settings.read<int>(lineNumberStepKey)
    : SettingDefaults.quotesLineNumberStep;

/// The numeric value of [text] when it is a line number (digits only, one to four of them, 1 to 9999); null otherwise.
int? lineNumberValue(String? text) {
  final t = text?.trim() ?? '';
  if (t.length > lineNumberWidth || !_digits.hasMatch(t)) return null;
  final v = int.parse(t);
  return v < 1 ? null : v;
}

/// [value] as a number this unit gives: four digits, zero-padded.
String lineNumberText(int value) =>
    value.toString().padLeft(lineNumberWidth, '0');

/// Why a typed number is refused.
enum LineNumberProblem {
  /// Empty, or something other than digits.
  notDigits,

  /// Digits, but more than four of them, or worth 0.
  outOfRange,

  /// Another line of the document has the same value.
  taken,
}

/// What is wrong with [typed] beside the numbers of the document's [others] lines; null when it may stand.
LineNumberProblem? lineNumberProblem(String typed, Iterable<String> others) {
  final t = typed.trim();
  if (!_digits.hasMatch(t)) return LineNumberProblem.notDigits;
  final v = lineNumberValue(t);
  if (v == null) return LineNumberProblem.outOfRange;
  return others.any((o) => lineNumberValue(o) == v)
      ? LineNumberProblem.taken
      : null;
}

/// The numbers of a document of [count] lines: step, 2 x step, ...; a smaller step when [count] lines would pass 9999.
List<String> defaultLineNumbers(int count, int step) {
  final s = count * step > lineNumberMax
      ? (lineNumberMax ~/ (count < 1 ? 1 : count)).clamp(1, lineNumberMax)
      : step;
  return [for (var i = 1; i <= count; i++) lineNumberText(i * s)];
}

/// The numbers of a document after a change, in the order its lines are shown, and the lines that changed besides the one
/// placed: each one's number before and after, in that order.
@immutable
class LineNumbering {
  const LineNumbering(this.numbers, {this.renumbered = const []});

  final List<String> numbers;
  final List<({String from, String to})> renumbered;
}

/// The indices of [numbers] in numeric order (a number that is none last, in the order given).
List<int> lineNumberOrder(List<String> numbers) {
  final idx = [for (var i = 0; i < numbers.length; i++) i];
  int key(int i) => lineNumberValue(numbers[i]) ?? lineNumberMax + 1;
  idx.sort((a, b) {
    final c = key(a).compareTo(key(b));
    return c != 0 ? c : a.compareTo(b);
  });
  return idx;
}

/// A new line placed at position [at] of [numbers] (in the order shown, 0 the top, its length the end): the numbers with
/// the new one at [at]. Null when no number is left in the document.
LineNumbering? insertLineNumber(
  List<String> numbers,
  int at, {
  required int step,
}) {
  final values = [for (final n in numbers) lineNumberValue(n) ?? 0];
  final placed = _place(values, at, step);
  if (placed == null) return null;
  final out = <String>[];
  final changed = <({String from, String to})>[];
  for (var i = 0; i < numbers.length; i++) {
    if (i == at) out.add(lineNumberText(placed.value));
    if (placed.others[i] == values[i]) {
      out.add(numbers[i]);
    } else {
      final to = lineNumberText(placed.others[i]);
      out.add(to);
      changed.add((from: numbers[i], to: to));
    }
  }
  if (at >= numbers.length) out.add(lineNumberText(placed.value));
  return LineNumbering(out, renumbered: changed);
}

/// The line at [from] moved to position [to] of the order shown (both 0-based, [to] counted in the list after the move):
/// it takes a number between its new neighbours. Null when no number is left; unchanged when it stays where it is.
LineNumbering? moveLineNumber(
  List<String> numbers,
  int from,
  int to, {
  required int step,
}) {
  if (from == to || from < 0 || from >= numbers.length) {
    return LineNumbering(numbers);
  }
  final rest = [...numbers]..removeAt(from);
  return insertLineNumber(rest, to.clamp(0, rest.length), step: step);
}

/// Renumber: every line back to step, 2 x step, ... in the order shown.
List<String> renumberLines(int count, int step) =>
    defaultLineNumbers(count, step);

/// Where a new value goes at [at] among [values] (ascending): the value, and the others as they then are.
({int value, List<int> others})? _place(List<int> values, int at, int step) {
  final lo = at > 0 ? values[at - 1] : 0;
  final atEnd = at >= values.length;
  if (atEnd && lo + step <= lineNumberMax) {
    return (value: lo + step, others: values);
  }
  final hi = atEnd ? lineNumberMax + 1 : values[at];
  final mid = (lo + hi) ~/ 2;
  if (mid > lo && mid < hi) return (value: mid, others: values);
  return _shiftAfter(values, at, lo + 1) ?? _shiftBefore(values, at, hi - 1);
}

/// The new line takes [value]; the lines that follow move up by one each while they would meet it, up to the next gap.
({int value, List<int> others})? _shiftAfter(
  List<int> values,
  int at,
  int value,
) {
  if (value > lineNumberMax) return null;
  final others = [...values];
  var prev = value;
  for (var i = at; i < others.length && others[i] <= prev; i++) {
    others[i] = prev + 1;
    prev = others[i];
  }
  return prev > lineNumberMax ? null : (value: value, others: others);
}

/// The new line takes [value]; the lines before it move down by one each while they would meet it, down to the previous gap.
({int value, List<int> others})? _shiftBefore(
  List<int> values,
  int at,
  int value,
) {
  if (value < 1) return null;
  final others = [...values];
  var prev = value;
  for (var i = at - 1; i >= 0 && others[i] >= prev; i--) {
    others[i] = prev - 1;
    prev = others[i];
  }
  return prev < 1 ? null : (value: value, others: others);
}
