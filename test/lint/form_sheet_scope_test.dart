// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4910 -- a form sheet reads and saves through its own scope, never through
// the page that opened it.
//
// The page under an open task may be built again while the task is open (a
// window that changes size). A sheet whose builder, `validate` or `onSubmit`
// closed over that page's `ref` then fails at its next read: "Looking up a
// deactivated widget's ancestor is unsafe", the panel a broken part, the save
// lost with what was typed. `showScopedFormSheet` hands the sheet a ref of its
// own (lib/core/ui/scoped_form_sheet.dart).
//
// What is counted: each use of the name `ref` (strings and comments left out)
// in the arguments of a `showAppFormSheet(` call, or of an `AppFormSheet(`
// that is not the body of a widget's own `build` (there the ref is the
// widget's, which lives in the task). The arguments of a `showScopedFormSheet(`
// call are not counted: their `ref` is the sheet's; nor is a closure that names
// its own `ref` (a `Consumer` inside the sheet). The number only falls.
import 'package:flutter_test/flutter_test.dart';

import 'lint_sources.dart';

/// Measured 2026-12-11 on fix/4910-sheet-scope: 42 before #4910 moved 33 sheets
/// to their own scope (26 `showScopedFormSheet`, 7 the app's container), 0 after.
const int _pageRefCeiling = 0;

final _call = RegExp(r'\b(showAppFormSheet|AppFormSheet)\s*(<[^(]*>)?\s*\(');
final _scoped = RegExp(r'\bshowScopedFormSheet\s*\(');
final _build = RegExp(r'\bWidget\s+build\s*\([^)]*\)\s*\{');
final _ref = RegExp(r'(?<![\w.$])ref\b');

/// A closure that declares its own `ref`: `(context, ref, _) =>` or `{`.
final _ownRef = RegExp(r'\(([^().]*\bref\b[^().]*)\)\s*(=>|\{)');

/// Strings and comments blanked out, so the offsets stay those of the code.
final _noise = RegExp(
  r"'''[\s\S]*?'''|" r'"""[\s\S]*?"""|' r"'(?:\\.|[^'\\\n])*'|"
  r'"(?:\\.|[^"\\\n])*"|//[^\n]*',
);

String _code(String source) =>
    source.replaceAllMapped(_noise, (m) => ' ' * m.group(0)!.length);

/// The end of the bracketed region opened at [open] (its closing bracket + 1).
int _close(String code, int open) {
  final opening = code[open];
  final closing = opening == '(' ? ')' : '}';
  var depth = 0;
  for (var i = open; i < code.length; i++) {
    if (code[i] == opening) depth++;
    if (code[i] == closing && --depth == 0) return i + 1;
  }
  return code.length;
}

/// The end of the expression body that starts at [from]: the first `,`, `)`,
/// `]`, `}` or `;` outside the brackets it opens.
int _expressionEnd(String code, int from) {
  var depth = 0;
  for (var i = from; i < code.length; i++) {
    final c = code[i];
    if ('([{'.contains(c)) depth++;
    if (')]}'.contains(c) && --depth < 0) return i;
    if ((c == ',' || c == ';') && depth == 0) return i;
  }
  return code.length;
}

/// [region] with the closures that declare their own `ref` blanked out.
String _withoutOwnRefs(String region) {
  var out = region;
  for (final m in _ownRef.allMatches(region)) {
    final end = m.group(2) == '{'
        ? _close(region, m.end - 1)
        : _expressionEnd(region, m.end);
    out = out.replaceRange(m.start, end, ' ' * (end - m.start));
  }
  return out;
}

/// The uses of a page's `ref` in the form sheets of [source].
int pageRefsInSheets(String source) {
  final code = _code(source);
  final skipped = [
    for (final m in _scoped.allMatches(code)) (m.end - 1, _close(code, m.end - 1)),
  ];
  final builds = [
    for (final m in _build.allMatches(code)) (m.end - 1, _close(code, m.end - 1)),
  ];
  bool inside(List<(int, int)> regions, int at) =>
      regions.any((r) => r.$1 <= at && at < r.$2);
  var n = 0;
  for (final m in _call.allMatches(code)) {
    if (inside(skipped, m.start)) continue;
    if (m.group(1) == 'AppFormSheet' && inside(builds, m.start)) continue;
    final open = m.end - 1;
    final end = _close(code, open);
    n += _ref.allMatches(_withoutOwnRefs(code.substring(open, end))).length;
    skipped.add((open, end));
  }
  return n;
}

void main() {
  test('#4910 form sheets never read through the page that opened them', () {
    final found = <String, int>{
      for (final f in handWrittenDartFiles('lib'))
        if (!f.path.startsWith('lib/core/ui/'))
          if (pageRefsInSheets(f.readAsStringSync()) case final n when n > 0)
            f.path: n,
    };
    final count = found.values.fold(0, (a, b) => a + b);
    expect(
      count,
      lessThanOrEqualTo(_pageRefCeiling),
      reason:
          'A page ref in a form sheet grew to $count (ceiling '
          '$_pageRefCeiling): $found. Open the sheet with showScopedFormSheet '
          'and read through the ref it hands the sheet.',
    );
    expect(
      count,
      _pageRefCeiling,
      reason:
          'Page refs in form sheets fell to $count -- lower the ceiling to '
          '$count in this commit.',
    );
  });

  test('#4910 the count sees a page ref and not the sheet\'s own', () {
    const page = '''
      void open(BuildContext context, WidgetRef ref) => showAppFormSheet(
        context,
        AppFormSheet(onSubmit: () => ref.read(p).save(), builder: (c, r) => []),
      );
    ''';
    const scoped = '''
      void open(BuildContext context, WidgetRef ref) => showScopedFormSheet(
        context,
        (ref) => AppFormSheet(onSubmit: () => ref.read(p).save(), builder: (c, r) => []),
      );
    ''';
    const ownBuild = '''
      class S extends ConsumerWidget {
        @override
        Widget build(BuildContext context, WidgetRef ref) {
          return AppFormSheet(onSubmit: () => ref.read(p).save(), title: 'ref.');
        }
      }
    ''';
    const inner = '''
      void open(BuildContext context, WidgetRef ref) => showAppFormSheet(
        context,
        AppFormSheet(
          onSubmit: () => ref.read(p).save(),
          builder: (c, r) => [Consumer(builder: (context, ref, _) => Text(ref.watch(q)))],
        ),
      );
    ''';
    expect(pageRefsInSheets(page), 1);
    expect(pageRefsInSheets(scoped), 0);
    expect(pageRefsInSheets(ownBuild), 0);
    expect(pageRefsInSheets(inner), 1);
  });
}
