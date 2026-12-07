// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4722 -- every dialog, sheet and picker opens once: lib/core/ui/open_modal.dart
// is the only file that calls Flutter's modal openers, so a repeated tap, a
// double click or a held Enter answers the modal already open instead of
// pushing another. A dialog is opened with showAppDialog, a sheet with
// showAppSheet (or showAppFormSheet, showTask), a picker with showAppDatePicker,
// showAppDateRangePicker or showAppTimePicker. The count stays at zero.
import 'package:flutter_test/flutter_test.dart';

import 'lint_sources.dart';
import 'literal_ratchet.dart' show codeLines;

const _gate = 'lib/core/ui/open_modal.dart';

final _raw = RegExp(
  r'(?<![\w.])(showDialog|showModalBottomSheet|showGeneralDialog|showAdaptiveDialog|showCupertinoDialog|'
  r'showCupertinoModalPopup|showDatePicker|showDateRangePicker|showTimePicker)(<[^>]*>)?\(',
);

/// The raw modal openers called in [lines], as `line: name`.
List<String> rawOpeners(Iterable<String> lines) => [
  for (final (i, line) in lines.indexed)
    for (final m in _raw.allMatches(line)) '${i + 1}: ${m.group(1)}',
];

void main() {
  test('a planted raw opener is found; a gated one and a mention in a comment are not', () {
    expect(rawOpeners(['await showDialog<bool>(context: c, builder: b);']), ['1: showDialog']);
    expect(rawOpeners(['showTimePicker(context: c, initialTime: t);']), ['1: showTimePicker']);
    expect(rawOpeners(['await showAppDialog<bool>(context: c, builder: b);']), isEmpty);
    expect(rawOpeners(['x.showDialog(c);']), isEmpty);
  });

  test('no file but the gate calls a modal opener of Flutter', () {
    final found = [
      for (final f in handWrittenDartFiles('lib'))
        if (f.path.replaceAll(r'\', '/') != _gate)
          for (final hit in rawOpeners(codeLines(f))) '${f.path}:$hit',
    ];
    expect(
      found,
      isEmpty,
      reason:
          'open a dialog with showAppDialog, a sheet with showAppSheet, a picker with showAppDatePicker / '
          'showAppDateRangePicker / showAppTimePicker (lib/core/ui/open_modal.dart, #4722): the gate opens it once',
    );
  });
}
