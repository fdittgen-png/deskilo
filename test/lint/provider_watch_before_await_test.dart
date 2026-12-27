// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #1218 — a provider registers its dependencies BEFORE its first await.
//
// Seen on a device: "Cannot use the Ref of eventTrailProvider after it
// has been disposed." A trail is opened from a sheet and disposed the
// moment the sheet closes, so the `ref.watch` that sat on the far side
// of an await threw and the load ended in error instead of in data.
//
// `await ref.watch(x.future)` is the SAFE idiom and is not what this
// catches: the watch runs synchronously and registers the dependency
// before the await suspends. What is unsafe is a bare watch reached
// after an earlier await already gave the framework a chance to
// dispose — and the fix is always the same one line, because a watch
// is a registration and belongs where there is not yet anything to be
// disposed during.
//
// A closure given to `overrideWith` is a provider too, and is read more strictly: there a second `await ref.watch(x)`
// counts as well, because it registers only after the first await came back. A line of a form reads such a provider once
// with nobody listening, so it is disposed as soon as it waits.
import 'package:flutter_test/flutter_test.dart';

import 'early_leaving_scan.dart' show codeOnly, withoutHeld;
import 'lint_sources.dart';

/// [source] without its line comments: prose about this rule holds both words the scanner looks for. What readToEnd holds
/// goes too: there a watch after an await still has its provider.
String _withoutComments(String source) => source.contains('readToEnd(')
    ? withoutHeld(codeOnly(source))
    : source
    .split('\n')
    .map((line) {
      final at = line.indexOf('//');
      return at < 0 ? line : line.substring(0, at);
    })
    .join('\n');

/// The closures given to `overrideWith` in [source] that register a dependency after an await, each by the provider it
/// overrides.
List<String> overridesWatchingLate(String source) {
  final src = _withoutComments(source);
  final late = <String>[];
  for (final m in RegExp(r'(\w+)(?:\([^()]*\))?\.overrideWith\(\s*\((\w+)[^()]*\)\s*async\b').allMatches(src)) {
    // the whole argument, an arrow or a block, up to the parenthesis that closes the call
    final open = src.indexOf('(', src.indexOf('.overrideWith', m.start));
    var depth = 1;
    var end = open + 1;
    while (end < src.length && depth > 0) {
      if (src[end] == '(') depth++;
      if (src[end] == ')') depth--;
      end++;
    }
    final body = src.substring(m.end, end);
    final firstAwait = RegExp(r'\bawait\s+').firstMatch(body);
    if (firstAwait == null) continue;
    final watches = RegExp('\\b${RegExp.escape(m.group(2)!)}\\.(?:watch|listen)\\(').allMatches(body);
    // the operand of the first await runs before it suspends
    if (watches.any((w) => w.start > firstAwait.end)) late.add(m.group(1)!);
  }
  return late;
}

/// Closures that read one record per row of the first read, so they cannot watch everything first. The set only shrinks.
const _perRow = {
  // the places a till's board may stand on: one plan per level, listened to by the open settings page
  'lib/app/till_wiring.dart: tillBoardPlacesProvider',
};

void main() {
  test('no overriding closure watches after its first await', () {
    final offenders = [
      for (final file in handWrittenDartFiles('lib'))
        for (final name in overridesWatchingLate(file.readAsStringSync())) '${file.path}: $name',
    ];
    expect(offenders, unorderedEquals(_perRow), reason: 'watch everything before the first await and await the futures afterwards.');
  });

  test('a planted closure is found, and one that watches first is not', () {
    expect(
      overridesWatchingLate('''
final a = [
  blockProvider.overrideWith((ref, key) async {
    final one = await ref.watch(first.future);
    return one + await ref.watch(second.future);
  }),
  arrowProvider.overrideWith((ref) async => [await ref.watch(first.future), ref.watch(second)]),
  hoistedProvider.overrideWith((ref) async {
    final second = ref.watch(secondProvider.future); // await ref.watch(x)
    return await ref.watch(first.future) + await second;
  }),
  readProvider.overrideWith((ref, key) async => (await ref.watch(first.future)).length),
  plainProvider.overrideWith((ref) => ref.watch(first)),
  heldProvider.overrideWith((ref) async => await readToEnd(ref, () async => [await ref.watch(first.future), ref.watch(second)])),
];
'''),
      ['blockProvider', 'arrowProvider'],
    );
  });

  test('no provider watches after an await', () {
    final offenders = <String>[];
    for (final file in handWrittenDartFiles('lib')) {
      // Comments out first: a line explaining this very rule contains
      // both words, and a scanner that reads prose reports the
      // explanation as the defect.
      final src = _withoutComments(file.readAsStringSync());
      final signature = RegExp(
        r'^(?:Future|Stream)<[^\n]*> (\w+)\(\s*Ref ref',
        multiLine: true,
      );
      for (final m in signature.allMatches(src)) {
        final open = src.indexOf('{', m.end);
        if (open < 0) continue;
        var depth = 1;
        var i = open + 1;
        while (i < src.length && depth > 0) {
          if (src[i] == '{') depth++;
          if (src[i] == '}') depth--;
          i++;
        }
        final body = src.substring(open, i);
        for (final w in RegExp(r'\bref\.(watch|listen)\(').allMatches(body)) {
          const kAwait = 'await ';
          if (w.start >= kAwait.length &&
              body.startsWith(kAwait, w.start - kAwait.length)) {
            continue;
          }
          if (body.lastIndexOf(kAwait, w.start) >= 0) {
            offenders.add('${file.path}: ${m.group(1)}');
            break;
          }
        }
      }
    }
    expect(
      offenders,
      isEmpty,
      reason: 'these register a dependency on the far side of an async gap, '
          'where a disposed Ref throws instead of loading. Hoist the '
          '`ref.watch` above the first await and read it from the local.',
    );
  });
}
