// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3680 -- a failed read is never shown as an empty answer. `.value ?? const
// []` on an async read turns "the server did not answer" into "nothing
// there": paid invoices read as overdue, a blocked list as empty. Zero is only
// ever a successful answer; a source that failed is said, with a way to try
// again (AsyncReadBody / ReadFailureBanner).
//
// Counted per area, so a partial win is visible: the ceiling only falls, each
// use is replaced by a read that carries "failed" and "still reading" to the
// screen, or stays with a reason why an empty answer is right there (a
// `// empty-ok: <reason>` comment on the line).
import 'package:flutter_test/flutter_test.dart';

import '../../tool/lib_roots.dart';
import 'lint_sources.dart' show catchErrorHandlers;
import 'literal_ratchet.dart';

/// The shapes that read an async value and invent an empty answer when it has
/// none. `.valueOrNull` is Riverpod 2; `.value` is the current spelling, and
/// `.settled` (core/state/settled_value.dart) is null on a failure all the same.
final _shapes = [
  LiteralKind(
    'value ?? empty literal',
    RegExp(r'\.(?:value|settled)\s*\?\?\s*(const\s*)?[\[{<]'),
  ),
  LiteralKind('valueOrNull ??', RegExp(r'\.valueOrNull\s*\?\?')),
  LiteralKind(
    'maybeWhen orElse empty',
    RegExp(r'\.maybeWhen\([^;]*?orElse:\s*\(\)\s*=>\s*(const\s*)?[\[{<]'),
  ),
  // #3742 — a default object in place of an unread policy is the same lie:
  // `.value ?? Rules.defaults`, `.value ?? const Rules()`, `.asData?.value ??`.
  LiteralKind(
    'value ?? default object',
    RegExp(
      r'\.(?:value|settled)\s*\?\?\s*(const\s+)?[A-Z]\w*'
      r'(\.(defaults|empty|none|initial)\b|\(\s*\))',
    ),
  ),
  LiteralKind('asData?.value ??', RegExp(r'\.asData\?\.value\s*\?\?')),
  // #4017 — a count read from a provider and shown as 0 when the read
  // failed: "nothing to decide" when the server did not answer.
  LiteralKind('read value ?? 0', RegExp(r'\)\.value\s*\?\?\s*0\b')),
  // #4489 — a guarded read whose fallback is an empty collection is the same
  // lie one layer down: "the units could not be read" becomes "there are no
  // units". The fallback says the failure, or the line gives its reason.
  LiteralKind(
    'guarded read fallback empty',
    RegExp(r'\bfallback:\s*\(\w*\)\s*=>\s*(const\s*)?(<[^>]*>\s*)?[\[{]'),
  ),
];

/// #5150 — a read whose `.catchError(` answers an empty collection: "the
/// places could not be read" becomes "there are no places". Read over the
/// whole handler, which is often several lines; `empty-ok:` inside it gives
/// the reason an empty answer is right there.
final _emptyAnswer = RegExp(r'(=>|\breturn)\s*(const\s*)?(<[^>]*>\s*)?(\[\s*\]|\{\s*\})');

int _emptyCatchErrors(String content) => [
      for (final (_, handler) in catchErrorHandlers(content))
        if (_emptyAnswer.hasMatch(handler) && !handler.contains('empty-ok:')) handler,
    ].length;

/// The ceiling per area, as measured on 11 Nov 2026 (it only falls).
/// #4017 — every area has one, measured on 15 Nov 2026 with `?? 0` counted.
const _ceilings = <String, int>{
  'packages': 0, // #5858: all of them together
  'lib/app': 5,
  'lib/core': 3,
  'lib/features/auth': 2,
  'lib/features/calendar': 3,
  'lib/features/directory': 19,
  'lib/features/editor': 0,
  'lib/features/events': 19,
  'lib/features/help': 1,
  'lib/features/kiosk': 5,
  'lib/features/mcp': 3,
  // #4489 counts a guarded read that falls back to an empty collection: the
  // till layout's services and tills.
  'lib/features/money': 2,
  // #3742 widened the shapes (a default object in place of an unread
  // value); #3749 removed the five places they found in Me.
  // #4017 counts `?? 0` on a read too: the unread notes' count is the 15th.
  'lib/features/me': 13,
  'lib/features/members': 18,
  'lib/features/plan': 0,
  'lib/features/profile': 6,
  'lib/features/projects': 0,
  'lib/features/reservations': 25,
  'lib/features/search': 0,
  // #4489: the places and items of the groups screen, an item's tags, the
  // reorder sheet's suppliers and the units of a line.
  'lib/features/sessions': 0,
  'lib/features/stock': 3,
  'lib/features/take_on': 0,
  'lib/features/task_recorder': 0,
  'lib/features/visits': 1,
  'lib/features/workspace': 43, // #5271 the members' list in the kit's table; #5153 the search page without a caller left, with its four
};

int _count(String area) {
  final files = filesUnder(area == 'packages' ? packageLibRoots() : [area]).where(
    (f) => !f.path.endsWith('.g.dart') && !f.path.endsWith('.freezed.dart'),
  );
  var n = 0;
  for (final f in files) {
    n += _emptyCatchErrors(f.readAsStringSync());
    for (final line in codeLines(f)) {
      if (line.contains('empty-ok:')) continue;
      for (final k in _shapes) {
        if (k.pattern.hasMatch(line)) n++;
      }
    }
  }
  return n;
}

void main() {
  test('every area of lib/ has a ceiling (#4017)', () {
    final areas = {
      'packages',
      'lib/app',
      'lib/core',
      for (final f in filesUnder(['lib/features']))
        f.path.split(RegExp(r'[/\\]')).take(3).join('/'),
    };
    expect(areas.difference(_ceilings.keys.toSet()), isEmpty,
        reason: 'a new area gets its ceiling here, at its measured count');
  });

  for (final entry in _ceilings.entries) {
    test('${entry.key}: invented empty answers only fall (#3680)', () {
      final actual = _count(entry.key);
      expect(
        actual,
        entry.value,
        reason:
            '${entry.key}: $actual uses of `.value ?? <empty>` on an async '
            'read (ceiling ${entry.value}). A failed read must reach the '
            'screen as a failure with Try again, never as an empty list: use '
            'AsyncReadBody / ReadFailureBanner, or mark the line '
            '`// empty-ok: <why an empty answer is right here>`. '
            'A fall must lower the ceiling in this file.',
      );
    });
  }

  test('the shapes can fail: the planted lines are found', () {
    const planted = [
      'final x = ref.watch(p).value ?? const [];',
      'final y = ref.watch(p).value ?? <String>[];',
      'final z = ref.watch(p).valueOrNull ?? 0;',
      'a.maybeWhen(data: (d) => d, orElse: () => const []);',
      'final r = ref.watch(p).value ?? DunningRules.defaults;',
      'final r = ref.watch(p).value ?? const DunningRules();',
      'final r = ref.watch(p).asData?.value ?? x;',
      'int count(WidgetRef ref) => ref.watch(p).value ?? 0;',
      'fallback: (_) => const <WorkspaceUnit>[],',
      'fallback: (e) => [],',
      'fallback: (_) => const {},',
    ];
    for (final line in planted) {
      expect(_shapes.any((k) => k.pattern.hasMatch(line)), isTrue, reason: line);
    }
    // #5150 — the room form's read of its places, on one line and on several.
    expect(_emptyCatchErrors('ref.read(p.future).catchError((Object _) => const <TillBoardPlace>[]);'), 1);
    expect(_emptyCatchErrors('ref.read(p.future).catchError(\n  (_) => const [],\n);'), 1);
    expect(_emptyCatchErrors('f.catchError((Object e, StackTrace st) {\n  log(e);\n  return <String, int>{};\n});'), 1);
    expect(_emptyCatchErrors('f.catchError((Object e, StackTrace st) {\n  return const []; // empty-ok: a warm-up\n});'), 0,
        reason: 'the marker inside the handler gives the reason');
    expect(_emptyCatchErrors('f.catchError((Object e, StackTrace st) => failureOf(e));'), 0);
    expect(
      _shapes.any((k) => k.pattern.hasMatch('final a = v.value ?? 0;')),
      isFalse,
      reason: 'a scalar default is a different question',
    );
    expect(
      _shapes.any((k) => k.pattern.hasMatch('fallback: (e) => failureOf(e),')),
      isFalse,
      reason: 'a fallback that says the failure is the right one',
    );
    expect(
      _shapes.any((k) => k.pattern.hasMatch('final a = v.value ?? fallback;')),
      isFalse,
      reason: 'a named variable is the reader\'s own choice',
    );
  });
}
