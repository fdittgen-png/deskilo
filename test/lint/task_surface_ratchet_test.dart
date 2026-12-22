// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3608 (desk K3) — a form opens as a task (`showTask`, or `showAppFormSheet`
// which is one), so that at the desk it is a side panel or a dialog and not a
// phone sheet at the bottom of a wide window. The forms still opened by a
// direct `showAppSheet` call only ever fall.
//
// What is counted: a `showAppSheet(` call outside lib/core/ui whose
// arguments carry a text field — written in the call itself, or in the file
// that declares a widget the call builds. A text field is the kit's
// (`AppTextField`, `AmountField`, `DateField`) or a raw `TextField` /
// `TextFormField`. Counted per call, so moving a call to `showTask` lowers
// the number by one.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'lint_sources.dart';

/// Measured 2026-11-11 on the branch that introduced `showTask` (21); re-measured by #5000 once private widgets and
/// widget functions are followed too (the 23 more are the forms whose body is a private class of the calling file);
/// 43 once the resource agenda's sheet is a public panel of the app (#3542); 28 once the money feature's fifteen form
/// sheets open as tasks (#4795 slice 5); 6 once the sign-in, workspace, messenger, assistant, template and space sheets
/// open as tasks (#4795 slice 10); 1 once the questions, validation policy, stock variants and mappings and seat
/// properties editors take the kit's choices and open as tasks (#4795 slice 10).
const int _formSheetCeiling = 0;

final _call = RegExp(r'\bshowAppSheet\s*(<[^(]*>)?\s*\(');
final _field = RegExp(
  r'\b(AppTextField|AmountField|DateField|TextField|TextFormField)\s*\(',
);
// #5000 -- what a call builds: a widget class, public or private (`_Body(`: a task's body is often a private class of
// the calling file), or a top-level function that returns a widget (`classDirectoryBody(`).
final _built = RegExp(r'(?<![\w.$])(_?[A-Za-z]\w*)\s*(?:<[^(]*>)?\s*\(');
final _declared = RegExp(
  r'^(?:(?:abstract\s+|final\s+)?class\s+(\w+)|Widget\s+(\w+)\s*\()',
  multiLine: true,
);

/// Where the widget classes and functions are declared: a public one by its name anywhere in lib, a private one only
/// in [from] (its name means nothing outside its file).
typedef _Declarations = String? Function(String name, String from);

_Declarations _declarations(Map<String, String> code) {
  final public = <String, String>{};
  final private = <String, Set<String>>{};
  for (final e in code.entries) {
    for (final m in _declared.allMatches(e.value)) {
      final name = m.group(1) ?? m.group(2)!;
      if (name.startsWith('_')) {
        (private[e.key] ??= {}).add(name);
      } else {
        public[name] = e.key;
      }
    }
  }
  return (name, from) =>
      name.startsWith('_') ? ((private[from]?.contains(name) ?? false) ? from : null) : public[name];
}

/// The text of the call's arguments: from its `(` to the matching `)`.
String _arguments(String code, int open) {
  var depth = 0;
  for (var i = open; i < code.length; i++) {
    final c = code[i];
    if (c == '(') depth++;
    if (c == ')' && --depth == 0) return code.substring(open, i + 1);
  }
  return code.substring(open);
}

String _code(File file) => file
    .readAsLinesSync()
    .where((line) => !line.trimLeft().startsWith('//'))
    .join('\n');

/// The direct `showAppSheet` calls that carry a form, as `path: n`.
List<String> formSheetCalls() {
  final files = handWrittenDartFiles('lib').toList();
  final code = {for (final f in files) f.path: _code(f)};
  final withField = <String, bool>{
    for (final e in code.entries) e.key: _field.hasMatch(e.value),
  };
  final declaredIn = _declarations(code);
  final found = <String>[];
  for (final e in code.entries) {
    if (e.key.startsWith('lib/core/ui/')) continue;
    for (final m in _call.allMatches(e.value)) {
      final args = _arguments(e.value, m.end - 1);
      final carries =
          _field.hasMatch(args) ||
          _built
              .allMatches(args)
              .map((b) => declaredIn(b.group(1)!, e.key))
              .any((path) => path != null && withField[path]!);
      if (carries) found.add('${e.key}:${m.start}');
    }
  }
  return found;
}

/// #3608 B1 — a raw choice control (a switch, a checkbox, a radio, a
/// dropdown, a segmented button, a choice chip) in a task's body changes a
/// value without text and without the form kit, so the task cannot know
/// it was changed. Counted in the arguments of each `showTask`,
/// `showTaskSurface`, `showAppFormSheet` and `showScopedFormSheet` (#4910) call outside lib/core/ui, and in
/// the files that declare a widget such a call builds; each region once.
/// #5000 -- 14 while only public classes were followed; re-measured once private widgets and widget functions are
/// followed too (39, less the class directory's three moved to the kit's committing controls); 16 once the money
/// feature's twenty are the kit's (#4795 slice 5); 0 once the members' tasks, the desk's booking and filters, the print
/// layout, the invitation, a setting's value and the privacy records take the kit's chips, switch rows and dropdowns
/// (#4795 slice 10).
const int _rawChoiceCeiling = 0;

final _taskCall = RegExp(
  r'\b(showTask|showTaskSurface|showAppFormSheet|showScopedFormSheet)\s*(<[^(]*>)?\s*\(',
);
final _rawChoice = RegExp(
  r'\b(Switch|SwitchListTile|Checkbox|CheckboxListTile|Radio|RadioListTile|'
  r'DropdownButton|DropdownButtonFormField|DropdownMenu|SegmentedButton|'
  r'ChoiceChip|FilterChip)\s*(<[^(]*>)?\s*\(',
);

/// The raw choice controls in task bodies, as `region: n`.
Map<String, int> rawChoicesInTasks() {
  final files = handWrittenDartFiles('lib').toList();
  final code = {for (final f in files) f.path: _code(f)};
  final declaredIn = _declarations(code);
  final regions = <String, String>{};
  for (final e in code.entries) {
    if (e.key.startsWith('lib/core/ui/')) continue;
    for (final m in _taskCall.allMatches(e.value)) {
      final args = _arguments(e.value, m.end - 1);
      regions['${e.key}:${m.start}'] = args;
      for (final b in _built.allMatches(args)) {
        final path = declaredIn(b.group(1)!, e.key);
        if (path != null && !path.startsWith('lib/core/ui/')) {
          regions[path] = code[path]!;
        }
      }
    }
  }
  // each region once: a call's arguments are already inside its file when the whole file is a region
  regions.removeWhere((key, _) => key.contains(':') && regions.containsKey(key.substring(0, key.lastIndexOf(':'))));
  return {
    for (final r in regions.entries)
      if (_rawChoice.allMatches(r.value).length case final n when n > 0)
        r.key: n,
  };
}

/// #4795 slice 10 -- every direct `showAppSheet` call outside lib/core/ui, with or without a field: at the desk a
/// detail or a confirmation is a task (`showTask`), a short choice a menu at its control. Measured on 13 Dec 2026;
/// only falls (the phone-first flows that keep their sheet on a phone open it through `showTask` too); 104 once
/// twenty-two form sheets open as tasks (#4795 slice 10); 99 once five more do (#4795 slice 10); 97 once the deployment's preview is a short task;
/// 96 once an agreed document is invoiced in a task.
const int _sheetCallCeiling = 96;

/// #4795 slice 10 -- a `showAppDialog` whose body holds two fields or more is a form: it opens as a task
/// (`showTask`), which is a dialog at the desk and a sheet on a phone, with the form kit's change tracking. Measured
/// on 13 Dec 2026; only falls; 17 once the export accounts, the level booking, the saved view, the allocation rule,
/// the server connection, the till price, the valuation, the equipment and the bank match forms open as tasks (#4795
/// slice 10); 0 once the VAT treatment, the directory link, the recorder's note and step text, the till's weight and
/// printer, the supplier's bank and contacts, the leases, the rented room, the SAF-T contact, the e-invoice
/// resolution, the accounting mapping and token, the Xero settings and the retention clocks do (#4795 slice 10).
const int _formDialogCeiling = 0;

final _dialogCall = RegExp(r'\bshowAppDialog\s*(<[^(]*>)?\s*\(');

/// The direct `showAppSheet` calls outside lib/core/ui, as `path:offset`.
List<String> sheetCalls() => [
  for (final f in handWrittenDartFiles('lib'))
    if (!f.path.replaceAll(r'\', '/').startsWith('lib/core/ui/'))
      for (final m in _call.allMatches(_code(f))) '${f.path}:${m.start}',
];

/// The `showAppDialog` calls outside lib/core/ui whose body holds two text fields or more: in the call itself, or in
/// the files outside the kit that declare a widget the call builds (each file once; a kit part's own insides are not
/// the body), as `path:offset`.
List<String> formDialogCalls() {
  final files = handWrittenDartFiles('lib').toList();
  final code = {for (final f in files) f.path: _code(f)};
  final declaredIn = _declarations(code);
  final found = <String>[];
  for (final e in code.entries) {
    if (e.key.startsWith('lib/core/ui/')) continue;
    for (final m in _dialogCall.allMatches(e.value)) {
      final args = _arguments(e.value, m.end - 1);
      final from = {
        for (final b in _built.allMatches(args))
          if (declaredIn(b.group(1)!, e.key) case final path?
              when !path.startsWith('lib/core/ui/'))
            path,
      };
      final fields =
          _field.allMatches(args).length +
          from.fold(0, (n, path) => n + _field.allMatches(code[path]!).length);
      if (fields >= 2) found.add('${e.key}:${m.start}');
    }
  }
  return found;
}

void main() {
  test('raw choice controls in task bodies only ever fall', () {
    final found = rawChoicesInTasks();
    final count = found.values.fold(0, (a, b) => a + b);
    expect(
      count,
      lessThanOrEqualTo(_rawChoiceCeiling),
      reason:
          'Raw choice controls in task bodies grew to $count (ceiling '
          '$_rawChoiceCeiling): use the form kit\'s toggle row or mark the '
          'task (TaskSession.markChanged) in the change.\n$found',
    );
    expect(
      count,
      _rawChoiceCeiling,
      reason: 'The count fell to $count — lower the ceiling in this commit.',
    );
  });

  test('direct showAppSheet calls that carry a form only ever fall', () {
    final calls = formSheetCalls();
    expect(
      calls.length,
      lessThanOrEqualTo(_formSheetCeiling),
      reason:
          'A form opened by showAppSheet grew the count to ${calls.length} '
          '(ceiling $_formSheetCeiling). Open it with showTask '
          '(lib/core/ui/adaptive/task_surface.dart) or showAppFormSheet.\n$calls',
    );
    expect(
      calls.length,
      _formSheetCeiling,
      reason:
          'The count fell to ${calls.length} — lower the ceiling to '
          '${calls.length} in this commit.',
    );
  });

  test('direct showAppSheet calls only ever fall', () {
    final calls = sheetCalls();
    expect(
      calls.length,
      lessThanOrEqualTo(_sheetCallCeiling),
      reason:
          'A direct showAppSheet call grew the count to ${calls.length} '
          '(ceiling $_sheetCallCeiling): open it with showTask, or a menu '
          'anchored to its control for a short choice.\n${calls.join('\n')}',
    );
    if (calls.length < _sheetCallCeiling) {
      stdout.writeln(
        'Direct showAppSheet calls fell to ${calls.length} -- lower the '
        'ceiling to ${calls.length}.',
      );
    }
  });

  test('showAppDialog bodies with two fields or more only ever fall', () {
    final calls = formDialogCalls();
    expect(
      calls.length,
      lessThanOrEqualTo(_formDialogCeiling),
      reason:
          'A dialog with a form grew the count to ${calls.length} (ceiling '
          '$_formDialogCeiling): open the form with showTask.\n'
          '${calls.join('\n')}',
    );
    if (calls.length < _formDialogCeiling) {
      stdout.writeln(
        'showAppDialog forms fell to ${calls.length} -- lower the ceiling '
        'to ${calls.length}.',
      );
    }
  });
}
