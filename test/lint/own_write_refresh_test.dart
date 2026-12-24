// SPDX-License-Identifier: AGPL-3.0-or-later
//
// One way to refresh after an own write: `savedTo`
// (lib/core/realtime/saved_to.dart), or the tables given to `guardSave`. The
// registry says which reads show a table; a page that lists its reads by hand
// forgets one, and then shows what was there before. Counted per area; a
// ceiling only falls. "Try again" and pulling to refresh repeat a read because
// a person asked, not after a write, and are not counted.

import 'package:deskilo/app/realtime_invalidations.dart';
import 'package:flutter_test/flutter_test.dart';

import 'lint_sources.dart';
import 'literal_ratchet.dart';

/// The ceiling per area, measured on 24 Dec 2026 with the branches in flight, which add four in money and one in
/// workspace (it only falls).
const _ceilings = <String, int>{
  'lib/features/auth': 4,
  'lib/features/calendar': 0,
  'lib/features/directory': 52,
  'lib/features/editor': 10,
  'lib/features/events': 3,
  'lib/features/help': 0,
  'lib/features/kiosk': 0,
  'lib/features/mcp': 30,
  'lib/features/me': 30,
  'lib/features/members': 19,
  'lib/features/money': 333,
  'lib/features/plan': 2,
  'lib/features/profile': 18,
  'lib/features/projects': 1,
  'lib/features/reservations': 14,
  'lib/features/search': 0,
  'lib/features/sessions': 87,
  'lib/features/stock': 29,
  'lib/features/task_recorder': 11,
  'lib/features/visits': 1,
  'lib/features/workspace': 159,
};

final _call = RegExp(r'\binvalidate\(');

/// A read repeated because a person asked for it.
final _asked = RegExp(r'\bon(Retry|Refresh):\s*\(\)\s*(async\s*)?=>\s*ref\b');

/// Tables named for a refresh: `savedTo(ref, const ['a'])`, `SavedTables(ref, const ['a'])`.
final _named = RegExp(r'\b(?:savedTo|SavedTables)\(\s*\w+(?:\.\w+)*,\s*(?:const\s*)?\[([^\]]*)\]');

/// The end of the call whose opening bracket is at [open] in [text].
int _endOf(String text, int open) {
  var depth = 0;
  for (var i = open; i < text.length; i++) {
    if (text[i] == '(') depth++;
    if (text[i] == ')' && --depth == 0) return i + 1;
  }
  return text.length;
}

/// The hand-written refreshes in [text].
int _refreshes(String text) {
  var n = _call.allMatches(text).length;
  final next = RegExp(r'\s*\.{1,2}invalidate\(');
  for (final asked in _asked.allMatches(text)) {
    var at = asked.end;
    for (var m = next.matchAsPrefix(text, at); m != null; m = next.matchAsPrefix(text, at)) {
      n--;
      at = _endOf(text, m.end - 1);
    }
  }
  return n;
}

/// The code of [area] a page is made of, one text for each file.
Iterable<String> _pages(String area) => [
  for (final f in filesUnder(['$area/presentation']))
    if (!f.path.endsWith('.g.dart')) codeLines(f).join('\n'),
];

/// Every feature.
Set<String> _areas() => {for (final name in directoryNames('lib/features')) 'lib/features/$name'};

void main() {
  test('every feature has a ceiling', () {
    expect(_areas().difference(_ceilings.keys.toSet()), isEmpty, reason: 'a new feature starts at zero');
  });

  for (final MapEntry(key: area, value: ceiling) in _ceilings.entries) {
    test('$area: refreshes written by hand only fall', () {
      final actual = _pages(area).fold(0, (n, text) => n + _refreshes(text));
      expect(
        actual,
        lessThanOrEqualTo(ceiling),
        reason:
            '$area: $actual invalidate( calls in presentation/ (ceiling $ceiling). After a write name its tables: '
            'guardSave(saves: SavedTables(ref, const [...])) or savedTo(ref, const [...]). A read missing there joins '
            "its feature's realtime_invalidations.dart. A fall lowers the ceiling in this file.",
      );
    });
  }

  test('every table named after a write has its reads in the registry', () {
    final unknown = [
      for (final f in filesUnder(['lib']))
        for (final m in _named.allMatches(codeLines(f).join('\n')))
          for (final table in RegExp("'([^']+)'").allMatches(m.group(1)!).map((m) => m.group(1)!))
            if (invalidationFor(table).providers.isEmpty) '${f.path}: $table',
    ];
    expect(unknown, isEmpty, reason: 'No feature says which reads show it: nothing would be refreshed.');
  });

  test('the count can fail: a refresh after a write is counted, a read asked again is not', () {
    expect(_refreshes('if (saved) ref.invalidate(aProvider(x));'), 1);
    expect(_refreshes('ref\n..invalidate(aProvider((id: x)))\n..invalidate(bProvider);'), 2);
    expect(_refreshes('onRetry: () => ref.invalidate(aProvider((id: f(x)))),'), 0);
    expect(_refreshes('onRetry: () => ref\n..invalidate(aProvider(x))\n..invalidate(bProvider),\nif (y) ref.invalidate(c);'), 1);
  });
}
