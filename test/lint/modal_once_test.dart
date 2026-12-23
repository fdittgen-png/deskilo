// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4722 -- every dialog, sheet and picker opens once: Flutter's modal openers
// are called only by the gate (lib/core/ui/open_modal.dart) and the two
// wrappers that own their kind (app_sheet.dart, app_date_picker.dart), and
// there only through openModal, so a repeated tap, a double click or a held
// Enter finds the modal already open instead of pushing another. A dialog is opened with showAppDialog, a sheet with
// showAppSheet (or showAppFormSheet, showTask), a picker with showAppDatePicker,
// showAppDateRangePicker or showAppTimePicker, a row's menu with RowMenu. The
// count stays at zero. A popup route of the app's own, or one of Flutter's
// built by hand, is a modal too: only the files of [_popupRoutes] have one.
// What a dialog shows is built from AppDialog, so that its texts reach a screen reader.
import 'package:flutter_test/flutter_test.dart';

import 'lint_sources.dart';
import 'literal_ratchet.dart' show codeLines;

/// The files that may call a modal opener of Flutter, each only inside [openModal].
const _gates = {
  'lib/core/ui/open_modal.dart',
  'lib/core/ui/app_sheet.dart',
  'lib/core/ui/app_date_picker.dart',
  'lib/core/ui/kit/row_menu.dart',
};

/// The files that may declare or build a popup route, each with its reason;
/// each must go through [openModal].
const _popupRoutes = {
  'lib/core/ui/adaptive/task_surface.dart':
      'a task keeps one route while its container changes with the window; without a session key it opens through '
      'the gate, with one the open task is returned',
};

/// The raw openers of a gate file not opened through openModal (on the line or the two above).
List<String> ungated(List<String> lines) => [
  for (final (i, line) in lines.indexed)
    if (_raw.hasMatch(line) && !lines.sublist((i - 2).clamp(0, i), i + 1).any((l) => l.contains('openModal')))
      '${i + 1}: ${_raw.firstMatch(line)!.group(1)}',
];

final _raw = RegExp(
  r'(?<![\w.])(showDialog|showModalBottomSheet|showGeneralDialog|showAdaptiveDialog|showCupertinoDialog|'
  r'showCupertinoModalPopup|showDatePicker|showDateRangePicker|showTimePicker|showMenu)'
  // the bracket alone: a type argument may itself hold brackets or a record
  r'\s*[<(]',
);

/// Flutter's popup routes, by name.
const _popup =
    'PopupRoute|RawDialogRoute|DialogRoute|ModalBottomSheetRoute|CupertinoDialogRoute|CupertinoModalPopupRoute';

/// A class that is a popup route, or a call that builds one of Flutter's. A
/// type test (`route is PopupRoute`) is neither.
final _popupRoute = RegExp('\\bextends\\s+($_popup)\\b|(?<![\\w.])($_popup)(?:<.*>)?\\(');

/// The popup routes declared or built in [lines], as `line: name`.
List<String> popupRoutes(Iterable<String> lines) => [
  for (final (i, line) in lines.indexed)
    for (final m in _popupRoute.allMatches(line)) '${i + 1}: ${m.group(1) ?? m.group(2)}',
];

/// Flutter's own dialog built in [lines], as `line: name`: its loose texts are drawn in a browser and never heard.
List<String> plainDialogs(Iterable<String> lines) => [
  for (final (i, line) in lines.indexed)
    for (final m in _plainDialog.allMatches(line)) '${i + 1}: ${m.group(0)}',
];

final _plainDialog = RegExp(r'(?<!\w)Dialog(\.fullscreen)?(?=\()');

/// The one file that builds Flutter's dialog, for every other.
const _dialog = 'lib/core/ui/app_dialog.dart';

/// The raw modal openers called in [lines], as `line: name`.
List<String> rawOpeners(Iterable<String> lines) => [
  for (final (i, line) in lines.indexed)
    for (final m in _raw.allMatches(line)) '${i + 1}: ${m.group(1)}',
];

void main() {
  test('a dialog is built from AppDialog, whose texts a screen reader hears', () {
    expect(plainDialogs(['return Dialog(child: c);', 'Dialog.fullscreen(']), ['1: Dialog', '2: Dialog.fullscreen']);
    expect(plainDialogs(['AppDialog(child: c)', 'AlertDialog(title: t)', 'showDialog(context: c)', 'is Dialog)']), isEmpty);
    final found = [
      for (final f in handWrittenDartFiles('lib'))
        if (f.path.replaceAll(r'\', '/') != _dialog)
          for (final hit in plainDialogs(codeLines(f))) '${f.path}:$hit',
    ];
    expect(found, isEmpty, reason: 'build it with AppDialog (lib/core/ui/app_dialog.dart)');
  });

  test('a planted raw opener is found; a gated one and a mention in a comment are not', () {
    expect(rawOpeners(['await showDialog<bool>(context: c, builder: b);']), ['1: showDialog']);
    expect(rawOpeners(['showTimePicker(context: c, initialTime: t);']), ['1: showTimePicker']);
    expect(rawOpeners(['await showAppDialog<bool>(context: c, builder: b);']), isEmpty);
    expect(rawOpeners(['x.showDialog(c);']), isEmpty);
    expect(rawOpeners(['showDialog<Map<String, int>>(context: c, builder: b);']), ['1: showDialog']);
    expect(rawOpeners(['showDialog<({List<String> cards, bool standard})>(']), ['1: showDialog']);
    expect(rawOpeners(['await showMenu<int>(context: c, items: i);']), ['1: showMenu']);
  });

  test('a planted popup route is found, declared or built; a type test is not', () {
    expect(popupRoutes(['class _Mine<T> extends PopupRoute<T> {']), ['1: PopupRoute']);
    expect(popupRoutes(['navigator.push(DialogRoute<Map<String, int>>(context: c, builder: b));']), ['1: DialogRoute']);
    expect(popupRoutes(['return ModalBottomSheetRoute(builder: b);']), ['1: ModalBottomSheetRoute']);
    expect(popupRoutes(['if (route is PopupRoute) return;', 'route is! RawDialogRoute);']), isEmpty);
    expect(popupRoutes(['final List<PopupRoute<Object?>> _open = [];']), isEmpty);
  });

  test('no file but the listed ones has a popup route, and those go through openModal', () {
    final code = {for (final f in handWrittenDartFiles('lib')) f.path.replaceAll(r'\', '/'): codeLines(f)};
    expect(
      [
        for (final MapEntry(key: path, value: lines) in code.entries)
          if (!_popupRoutes.containsKey(path))
            for (final hit in popupRoutes(lines)) '$path:$hit',
      ],
      isEmpty,
      reason: 'open a modal with showTask, showAppDialog or showAppSheet: a popup route pushed by hand opens twice',
    );
    for (final path in _popupRoutes.keys) {
      expect(popupRoutes(code[path] ?? const []), isNotEmpty, reason: '$path has no popup route: remove its entry');
      expect(code[path]!.any((l) => l.contains('openModal<')), isTrue, reason: '$path does not use the gate');
    }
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
