// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3604 — the route table is the only place a page's measure is declared
// (route_classes.dart, `measure:`); the frame applies it. A screen under
// lib/features that wraps itself in a WorkArea or a ReadingColumn would give
// itself a measure its route does not say, and draw differently on the desk
// and off it. A FormColumn inside a page (a form section in a work page)
// stays free.
import 'package:flutter_test/flutter_test.dart';

import '../../tool/code_health_budgets.dart';
import 'lint_sources.dart';

final _selfMeasure = RegExp(r'\b(WorkArea|ReadingColumn)\(');

/// #4795 slice 10 -- the pages under lib/features (Me's shell aside, which composes its own measure: #4795 slice 9a)
/// that still cap their own width: a `maxWidth:` of a page measure constant, or of a number of at least 480 (written
/// there or a constant of the same file), not marked `// content-fit: <why>` on its line or the one above. Measured
/// on 13 Dec 2026; only falls, to 0 (the route's measure caps a page, `FormColumn` a form section).
const int _selfCappedCeiling = 38;

const _pageMeasures = {
  'kReadingColumnWidth',
  'kFormColumnWidth',
  'kMessageColumnWidth',
  'kWorkAreaMaxWidth',
};
final _maxWidth = RegExp(r'maxWidth:\s*([\w.]+)');
final _localConst = RegExp(
  r'const\s+(?:double\s+|int\s+)?(_?\w+)\s*=\s*(\d+(?:\.\d+)?)\s*;',
);
final _number = RegExp(r'^\d+(?:\.\d+)?$');

/// Whether [code] caps a page's width by itself.
bool capsItsOwnWidth(String code) {
  final lines = code.split('\n');
  final local = {
    for (final m in _localConst.allMatches(code))
      m.group(1)!: double.parse(m.group(2)!),
  };
  for (final m in _maxWidth.allMatches(code)) {
    final line = '\n'.allMatches(code.substring(0, m.start)).length;
    if (lines[line].trimLeft().startsWith('//') ||
        lines[line].contains('content-fit:') ||
        (line > 0 && lines[line - 1].contains('content-fit:'))) {
      continue;
    }
    final raw = m.group(1)!;
    final name = _number.hasMatch(raw) ? raw : raw.split('.').last;
    final width = _number.hasMatch(name) ? double.parse(name) : local[name];
    if (_pageMeasures.contains(name) || (width != null && width >= 480)) {
      return true;
    }
  }
  return false;
}

/// The files of [sources] (path -> code) that cap their own width.
List<String> selfCapped(Map<String, String> sources) => [
  for (final e in sources.entries)
    if (!e.key.startsWith('lib/features/me/') && capsItsOwnWidth(e.value))
      e.key,
];

/// The files of [sources] that give themselves a page measure.
List<String> selfMeasured(Map<String, String> sources) => [
  for (final e in sources.entries)
    if (_selfMeasure.hasMatch(e.value)) e.key,
];

void main() {
  test('a planted screen that wraps itself in a WorkArea is found', () {
    expect(
      selfMeasured({
        'lib/features/a.dart': 'Widget build(c) => WorkArea(child: body);',
        'lib/features/b.dart': 'Widget build(c) => FormColumn(child: form);',
      }),
      ['lib/features/a.dart'],
    );
  });

  test('a planted page that caps its own width is found', () {
    expect(
      selfCapped({
        'lib/features/a.dart': 'BoxConstraints(maxWidth: kFormColumnWidth)',
        'lib/features/b.dart': 'BoxConstraints(maxWidth: 960)',
        'lib/features/c.dart': 'const _w = 720.0;\nBoxConstraints(maxWidth: _w)',
        'lib/features/d.dart': 'BoxConstraints(maxWidth: 320)',
        'lib/features/e.dart':
            '// content-fit: a paragraph\nBoxConstraints(maxWidth: 600)',
        'lib/features/me/f.dart': 'BoxConstraints(maxWidth: 960)',
      }),
      ['lib/features/a.dart', 'lib/features/b.dart', 'lib/features/c.dart'],
    );
  });

  test('the pages that cap their own width only fall', () {
    final found = selfCapped(_sources());
    expect(
      found.length,
      lessThanOrEqualTo(_selfCappedCeiling),
      reason:
          'A page caps its own width (${found.length}, ceiling '
          '$_selfCappedCeiling): declare `measure:` on its route; a form '
          'section is a FormColumn.\n${found.join('\n')}',
    );
    expect(
      found.length,
      _selfCappedCeiling,
      reason:
          'The count fell to ${found.length} -- lower the ceiling to '
          '${found.length} in this commit.\n${found.join('\n')}',
    );
  });

  test('no screen gives itself a page measure', () {
    final sources = _sources();
    expect(
      selfMeasured(sources),
      isEmpty,
      reason: 'declare `measure:` on the route in lib/app/route_classes.dart',
    );
  });

  // #4421 — a raw `maxWidth: <number>` is a measure the route does not
  // declare either; the ones that remain are budgeted per file
  // (`rawMaxWidth` in the code-health baseline) and only fall.
  test('no screen grows a raw maxWidth', () {
    final problems = budgetFailures(
      Budgets.load(),
      measureBudgetActuals(),
      only: 'rawMaxWidth',
    );
    expect(
      problems,
      isEmpty,
      reason:
          '${problems.join('\n')}\n\n'
          'Declare the page measure on the route, or use a named width '
          '(kReadingColumnWidth and its siblings in page_measures.dart).',
    );
  });
}

Map<String, String> _sources() => {
  for (final f in handWrittenDartFiles('lib/features'))
    f.path.replaceAll(r'\', '/'): f.readAsStringSync(),
};
