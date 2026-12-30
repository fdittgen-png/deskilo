// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Several lines pasted into the field of one line, as a column of a spreadsheet is: the field hands them on, instead of
// writing them all into itself as one long word.
import 'dart:async';

import 'package:flutter/services.dart';

/// Takes a pasted text of several lines or columns out of a field and gives it to [onLines]; the field stays as it was. It
/// needs a field that may have more than one line (`maxLines: null`): one of a single line has lost the line ends before.
class LinesPasted extends TextInputFormatter {
  const LinesPasted(this.onLines);

  final ValueChanged<String> onLines;

  static final _breaks = RegExp(r'[\n\r\t]');

  @override
  TextEditingValue formatEditUpdate(TextEditingValue oldValue, TextEditingValue newValue) {
    if (!_breaks.hasMatch(newValue.text)) return newValue;
    final added = _added(oldValue, newValue);
    // the copy of a single cell ends with a line end, and so does the Enter key: these are no second line
    if (!_breaks.hasMatch(added.replaceFirst(RegExp(r'[\n\r]+$'), ''))) {
      return FilteringTextInputFormatter.deny(_breaks).formatEditUpdate(oldValue, newValue);
    }
    // the fields are written once this one has its old text back
    scheduleMicrotask(() => onLines(added));
    return oldValue;
  }

  /// What was put in the place of the selection of [before] to make [after]; all of [after] when that cannot be told.
  static String _added(TextEditingValue before, TextEditingValue after) {
    final at = before.selection;
    if (!at.isValid) return after.text;
    final head = at.textBefore(before.text), tail = at.textAfter(before.text);
    final fits = after.text.length >= head.length + tail.length && after.text.startsWith(head) && after.text.endsWith(tail);
    return fits ? after.text.substring(head.length, after.text.length - tail.length) : after.text;
  }
}
