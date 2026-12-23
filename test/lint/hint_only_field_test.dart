// SPDX-License-Identifier: AGPL-3.0-or-later
//
// An input with a hint has a label or a name.
//
// A hint names an empty field only. With the first letter it goes away, and a
// screen reader then announces an edit field without saying which one. So an
// input that has a hint also has a label, or stands in a widget that names it
// once it holds text (NamedByHint, or Semantics with a label).
//
// Baseline zero: every such field was named when the rule was written.
import 'package:flutter_test/flutter_test.dart';

import 'lint_sources.dart';

/// The start of a call's name in front of an opening bracket.
final _callName = RegExp(r'([A-Za-z_][\w.]*)(?:<[^()]*>)?$');

/// A label that says something: an empty one names nothing.
final _label = RegExp(r'''\b(label|labelText):(?!\s*(?:null\b|''\s*(?:,|$)))''');

/// The own arguments of the call whose bracket opens at [open]: what nested
/// calls hold is left out, so a button's label never passes for the field's.
String _ownArguments(String source, int open) {
  final own = StringBuffer();
  var depth = 1;
  for (var i = open + 1; i < source.length; i++) {
    final c = source[i];
    if (c == ')' || c == ']' || c == '}') depth--;
    if (depth == 0) break;
    if (depth == 1) own.write(c);
    if (c == '(' || c == '[' || c == '{') depth++;
  }
  return own.toString();
}

/// The lines of [source] with a hint on an input that nothing names.
List<int> hintOnlyFields(String source) {
  final lines = <int>[];
  // The form kit's field takes its hint and an empty label as its own
  // arguments; a read-only one never holds typed text.
  final hints = [
    ...RegExp(r'\bhintText:').allMatches(source).map((m) => m.start),
    for (final m in RegExp(r'\bAppTextField\(').allMatches(source))
      if (_ownArguments(source, m.end - 1) case final own
          when own.contains(RegExp(r'\bhint:')) &&
              own.contains(RegExp(r"\blabel:\s*''")) &&
              !own.contains('readOnly: true'))
        m.end,
  ];
  for (final hint in hints) {
    var named = false;
    var innermost = true;
    var depth = 0;
    // Outwards through the calls around the hint, to the end of the statement
    // that builds them.
    for (var i = hint - 1; i >= 0 && !named; i--) {
      final c = source[i];
      if (c == ')' || c == ']' || c == '}') depth++;
      if (c == ';' && depth == 0) break;
      if (c != '(' && c != '[' && c != '{') continue;
      if (depth > 0) {
        depth--;
        continue;
      }
      if (c != '(') continue;
      final start = i < 80 ? 0 : i - 80;
      final call = _callName.firstMatch(source.substring(start, i))?.group(1);
      if (call == null) continue;
      named =
          call == 'NamedByHint' ||
          ((innermost || call == 'Semantics') &&
              _label.hasMatch(_ownArguments(source, i)));
      innermost = false;
    }
    if (!named) {
      lines.add('\n'.allMatches(source.substring(0, hint)).length + 1);
    }
  }
  return lines;
}

void main() {
  test('the rule finds a field that only a hint names', () {
    const red = '''
Widget a() => TextField(
  decoration: InputDecoration(
    hintText: 'Filter',
    suffixIcon: Tag(label: 'x'),
  ),
);
''';
    expect(hintOnlyFields(red), [3]);
    for (final empty in const [
      "f() => InputDecoration(labelText: '', hintText: 'x');",
      "f() => AppTextField(label: '', hint: 'x');",
    ]) {
      expect(hintOnlyFields(empty), [1], reason: empty);
    }
  });

  test('a label, a named wrapper and a named node pass', () {
    for (final green in const [
      "f() => InputDecoration(labelText: 'Name', hintText: 'x');",
      "f() => NamedByHint(name: 'x', child: T(decoration: I(hintText: 'x')));",
      "f() => Semantics(label: 'x', child: T(decoration: I(hintText: 'x')));",
    ]) {
      expect(hintOnlyFields(green), isEmpty, reason: green);
    }
  });

  test('every input with a hint has a label or a name', () {
    final found = [
      for (final file in handWrittenDartFiles('lib'))
        for (final line in hintOnlyFields(file.readAsStringSync()))
          '${file.path}:$line',
    ];
    expect(
      found,
      isEmpty,
      reason:
          'Once text is typed, a screen reader hears these fields without a '
          'name:\n${found.join('\n')}\n\nGive the input a label, or put it '
          'in NamedByHint. A search or a filter is an AppSearchField, which '
          'does it by itself.',
    );
  });
}
