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
//
// #4943 -- the same holds for the page's `context`, counted apart in the same
// pass: each use of the name `context` in a closure (the builder, `validate`,
// `onSubmit`, the function given to `showScopedFormSheet`) of those calls --
// what runs after the sheet opened. Not counted: an argument read while the
// sheet is made (its labels), the `context` a sheet is opened from, a closure
// that names its own `context` (the builder's), `context.mounted` alone, a
// named argument's label, and a value read into a local before the sheet
// opened. In a scoped sheet `ref.context` is the sheet's own, live context.
import 'package:flutter_test/flutter_test.dart';

import 'lint_sources.dart';

/// Measured 2026-12-11 on fix/4910-sheet-scope: 42 before #4910 moved 33 sheets
/// to their own scope (26 `showScopedFormSheet`, 7 the app's container), 0 after.
const int _pageRefCeiling = 0;

/// Measured 2026-12-11 on fix/4943-sheet-context: 43 before, 1 after. The Me
/// meeting form saves through its own scope since 2026-12-12; the one left is
/// lib/app/space_rental/business_rental.dart (#4994), whose repair takes this to 0.
const int _pageContextCeiling = 0;

final _scoped = RegExp(r'\bshowScopedFormSheet\s*\(');
final _anyCall = RegExp(
  r'\b(showAppFormSheet|AppFormSheet|showScopedFormSheet)\s*(<[^(]*>)?\s*\(',
);
final _build = RegExp(r'\bWidget\s+build\s*\([^)]*\)\s*\{');
final _ref = RegExp(r'(?<![\w.$])ref\b');

/// A closure that declares its own `ref`: `(context, ref, _) =>` or `{`.
final _ownRef = RegExp(r'\(([^().]*\bref\b[^().]*)\)\s*(=>|\{)');

/// A page `context` used for more than asking whether it is still mounted; a
/// named argument's label (`context: ctx`) is no use of it.
final _context = RegExp(
  r'(?<![\w.$])(?<![(,]\s*)context\b(?!\s*\.\s*mounted\b)|'
  r'(?<=[(,]\s*)context\b(?!\s*(\.\s*mounted\b|:))',
);

/// A closure that declares its own `context`: `(context, refresh) =>` or `{`.
final _ownContext = RegExp(r'\(([^().]*\bcontext\b[^().]*)\)\s*(=>|\{)');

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

/// [region] with the closures that declare their own name ([own]) blanked out.
String _withoutOwn(String region, RegExp own) {
  var out = region;
  for (final m in own.allMatches(region)) {
    final end = m.group(2) == '{'
        ? _close(region, m.end - 1)
        : _expressionEnd(region, m.end);
    out = out.replaceRange(m.start, end, ' ' * (end - m.start));
  }
  return out;
}

/// A closure's start: its parameters, then `=>` or a block (`async` or not).
/// What a keyword opens (`if (…) {`, `switch (…) {`) is not one.
final _closure = RegExp(
  r'(?<!\b(?:if|for|while|switch|catch)\s*)\([^()]*\)\s*(?:async\*?\s*|sync\*\s*)?(=>|\{)',
);

/// The uses of [name] in the closures of [region]: what runs after the sheet
/// opened. An argument read while the sheet is made (its labels) is not one.
int _inClosures(String region, RegExp name) {
  final body = List.filled(region.length, false);
  for (final m in _closure.allMatches(region)) {
    final end = m.group(1) == '{'
        ? _close(region, m.end - 1)
        : _expressionEnd(region, m.end);
    body.fillRange(m.end, end, true);
  }
  return name.allMatches(region).where((u) => body[u.start]).length;
}

/// [region] (a call's brackets) with its first argument blanked out: the
/// `context` a sheet is opened from is the page's by design.
String _withoutOpener(String region) {
  final end = _expressionEnd(region, 1);
  return region.replaceRange(1, end, ' ' * (end - 1));
}

/// The form sheets of [source]: a page's `ref` and a page's `context` used in
/// them (#4910, #4943).
({int refs, int contexts}) pageScopeInSheets(String source) {
  final code = _code(source);
  final scoped = [
    for (final m in _scoped.allMatches(code)) (m.end - 1, _close(code, m.end - 1)),
  ];
  final builds = [
    for (final m in _build.allMatches(code)) (m.end - 1, _close(code, m.end - 1)),
  ];
  final seen = <(int, int)>[];
  bool inside(List<(int, int)> regions, int at) =>
      regions.any((r) => r.$1 <= at && at < r.$2);
  var refs = 0;
  var contexts = 0;
  for (final m in _anyCall.allMatches(code)) {
    if (inside(seen, m.start)) continue;
    if (m.group(1) == 'AppFormSheet' && inside(builds, m.start)) continue;
    final open = m.end - 1;
    final end = _close(code, open);
    final region = code.substring(open, end);
    seen.add((open, end));
    if (m.group(1) != 'showScopedFormSheet' && !inside(scoped, m.start)) {
      refs += _ref.allMatches(_withoutOwn(region, _ownRef)).length;
    }
    final body = m.group(1) == 'AppFormSheet' ? region : _withoutOpener(region);
    contexts += _inClosures(_withoutOwn(body, _ownContext), _context);
  }
  return (refs: refs, contexts: contexts);
}

/// The uses of a page's `ref` in the form sheets of [source].
int pageRefsInSheets(String source) => pageScopeInSheets(source).refs;

/// The uses of a page's `context` in the form sheets of [source].
int pageContextsInSheets(String source) => pageScopeInSheets(source).contexts;

/// Every hand-written file outside the kit, counted once: path -> both counts.
Map<String, ({int refs, int contexts})> _scan() => {
  for (final f in handWrittenDartFiles('lib'))
    if (!f.path.startsWith('lib/core/ui/'))
      if (pageScopeInSheets(f.readAsStringSync()) case final n
          when n.refs + n.contexts > 0)
        f.path: n,
};

void main() {
  final found = _scan();

  void holds(String what, int ceiling, int Function(({int refs, int contexts})) of, String fix) {
    final sites = {for (final e in found.entries) if (of(e.value) > 0) e.key: of(e.value)};
    final count = sites.values.fold(0, (a, b) => a + b);
    expect(count, lessThanOrEqualTo(ceiling),
        reason: '$what grew to $count (ceiling $ceiling): $sites. $fix');
    expect(count, ceiling,
        reason: '$what fell to $count -- lower the ceiling to $count in this commit.');
  }

  test('#4910 form sheets never read through the page that opened them', () {
    holds('A page ref in a form sheet', _pageRefCeiling, (n) => n.refs,
        'Open the sheet with showScopedFormSheet and read through the ref it '
        'hands the sheet.');
  });

  test('#4943 form sheets never act through the page context that opened them', () {
    holds('A page context in a form sheet', _pageContextCeiling, (n) => n.contexts,
        'Read formats and strings into a local before the sheet opens; show, '
        'navigate and guard through the sheet\'s own context.');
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

  test('#4943 the count sees a page context and not the sheet\'s own', () {
    const page = '''
      void open(BuildContext context) => showAppFormSheet(
        context,
        AppFormSheet(
          submitLabel: MaterialLocalizations.of(context).saveButtonLabel,
          validate: () => {if (appFormatOf(context).parseMinor(t) == null) 'a': 'b'},
          onSubmit: () => runGuarded(context, action: save),
          builder: (c, r) => [],
        ),
      );
    ''';
    const scoped = '''
      void open(BuildContext context, WidgetRef ref) => showScopedFormSheet(
        context,
        (ref) => AppFormSheet(
          submitLabel: MaterialLocalizations.of(context).saveButtonLabel,
          onSubmit: () => runGuarded(ref.context, action: save),
          builder: (context, refresh) => [Text(appFormatOf(context).locale)],
        ),
      );
    ''';
    const captured = '''
      Future<void> open(BuildContext context) async {
        final format = appFormatOf(context);
        await showAppFormSheet(
          context,
          AppFormSheet(
            onSubmit: () async => context.mounted ? null : format.locale,
            builder: (c, r) => [DatePicker(context: c)],
          ),
        );
      }
    ''';
    expect(pageContextsInSheets(page), 2, reason: 'validate and onSubmit; the label is read at opening');
    expect(pageContextsInSheets(scoped), 1, reason: 'the label read in the sheet function');
    expect(pageContextsInSheets(captured), 0);
    expect(pageRefsInSheets(scoped), 0, reason: 'ref.context is the sheet\'s');
  });
}
