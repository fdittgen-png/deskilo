// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4722 -- every dialog, sheet and picker opens once: Flutter's modal openers
// are called only by the gate (lib/core/ui/open_modal.dart) and the two
// wrappers that own their kind (app_sheet.dart, app_date_picker.dart), and
// there only through openModal, so a repeated tap, a double click or a held
// Enter answers the modal already open instead of pushing another. A dialog is opened with showAppDialog, a sheet with
// showAppSheet (or showAppFormSheet, showTask), a picker with showAppDatePicker,
// showAppDateRangePicker or showAppTimePicker. The count stays at zero.
import 'package:flutter_test/flutter_test.dart';

import 'lint_sources.dart';
import 'literal_ratchet.dart' show codeLines;

/// The files that may call a modal opener of Flutter, each only inside [openModal].
const _gates = {'lib/core/ui/open_modal.dart', 'lib/core/ui/app_sheet.dart', 'lib/core/ui/app_date_picker.dart'};

/// The raw openers of a gate file not opened through openModal (on the line or the two above).
List<String> ungated(List<String> lines) => [
  for (final (i, line) in lines.indexed)
    if (_raw.hasMatch(line) && !lines.sublist((i - 2).clamp(0, i), i + 1).any((l) => l.contains('openModal')))
      '${i + 1}: ${_raw.firstMatch(line)!.group(1)}',
];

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

  test('a gate file opens through openModal; a raw call outside it is found', () {
    expect(ungated(['  () => openModal(context, () => showDialog(context: c, builder: b));']), isEmpty);
    expect(ungated(['}) => openModal<T>(', '  context,', '  () => showDialog<T>(context: c, builder: b),']), isEmpty);
    expect(ungated(['  return showDialog(context: c, builder: b);']), ['1: showDialog']);
  });

  test('no file but the gates calls a modal opener of Flutter, and they only through openModal', () {
    final found = [
      for (final f in handWrittenDartFiles('lib'))
        if (_gates.contains(f.path.replaceAll(r'\', '/')))
          for (final hit in ungated(codeLines(f))) '${f.path}:$hit'
        else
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
