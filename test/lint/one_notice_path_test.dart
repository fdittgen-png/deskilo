// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4018 — one way to raise a notice: `AppSnack` (lib/core/ui/app_snack.dart).
// A notice raised through it keeps the shared rules (reading time, the
// announcement, the clearing when the context changes); a direct
// `ScaffoldMessenger` or `SnackBar(` skips them. A messenger of one's own
// is a `ScopedMessenger`, which the context change clears too. Counted per
// area; a ceiling only falls; every feature is at zero. `showSnackBar` itself
// is called in one file only: AppSnack's.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'lint_sources.dart' show appAndPackageFiles;
import 'literal_ratchet.dart';

final _direct = RegExp(r'\bScaffoldMessenger(\.|\()|\bSnackBar\(');

/// A notice raised past AppSnack, whatever the messenger is called.
final _shown = RegExp(r'\bshowSnackBar\b');

/// Where `showSnackBar` may be called, each with its reason. A messenger that
/// is not the page's on purpose may join, with what makes it so.
const _mayShow = <String, String>{
  'lib/core/ui/app_snack.dart': 'the one path every notice takes',
};

/// The ceiling per area, measured on 23 Dec 2026 (it only falls).
const _ceilings = <String, int>{
  // AppSnack itself (3, with the one that takes notices away) and the
  // messenger ScopedMessenger builds.
  'lib/core': 4,
  // The shell's own clearing of the app's messenger (snack_scope, the
  // entry into a business).
  'lib/app': 2,
  'lib/features/auth': 0,
  'lib/features/calendar': 0,
  'lib/features/directory': 0,
  'lib/features/editor': 0,
  'lib/features/events': 0,
  'lib/features/help': 0,
  'lib/features/kiosk': 0,
  'lib/features/mcp': 0,
  'lib/features/me': 0,
  'lib/features/members': 0,
  'lib/features/money': 0,
  'lib/features/plan': 0,
  'lib/features/projects': 0,
  'lib/features/profile': 0,
  'lib/features/reservations': 0,
  'lib/features/search': 0,
  'lib/features/sessions': 0,
  'lib/features/stock': 0,
  'lib/features/take_on': 0,
  'lib/features/task_recorder': 0,
  'lib/features/visits': 0,
  'lib/features/workspace': 0,
};

/// The path of [f] as the exceptions write it.
String _pathOf(File f) => f.path.replaceAll(r'\', '/');

/// The direct uses in [area].
int _count(String area) {
  var n = 0;
  for (final f in filesUnder([area])) {
    if (f.path.endsWith('.g.dart') || f.path.endsWith('.freezed.dart')) {
      continue;
    }
    for (final line in codeLines(f)) {
      if (line.trimLeft().startsWith('import ')) continue;
      if (_direct.hasMatch(line)) n++;
    }
  }
  return n;
}

void main() {
  test('every area of lib/features has a ceiling', () {
    final areas = {
      for (final f in filesUnder(['lib/features']))
        f.path.split(RegExp(r'[/\\]')).take(3).join('/'),
    };
    expect(
      areas.difference(_ceilings.keys.toSet()),
      isEmpty,
      reason: 'a new area starts at zero direct notices',
    );
  });

  for (final MapEntry(key: area, value: ceiling) in _ceilings.entries) {
    test('$area: direct notices only fall (#4018)', () {
      final actual = _count(area);
      expect(
        actual,
        ceiling,
        reason:
            '$area: $actual direct ScaffoldMessenger/SnackBar uses (ceiling '
            '$ceiling). Raise a notice with AppSnack; a messenger of its own '
            'is a ScopedMessenger. A fall lowers the ceiling in this file.',
      );
    });
  }

  test('no notice is shown past AppSnack', () {
    final past = [
      for (final f in appAndPackageFiles())
        for (final (i, line) in f.readAsLinesSync().indexed)
          if (!line.trimLeft().startsWith('//') && _shown.hasMatch(line) && !_mayShow.containsKey(_pathOf(f))) '${_pathOf(f)}:${i + 1}',
    ];
    expect(
      past,
      isEmpty,
      reason:
          'Raise it with AppSnack: success or info for what is done, error for '
          'a refusal, with its wayOut where a page puts it right. After a wait '
          'the page is AppSnack.pageOf(context), taken before.',
    );
  });

  test('every place that may show a notice itself still does', () {
    for (final path in _mayShow.keys) {
      expect(
        filesUnder(['lib']).where((f) => _pathOf(f) == path).expand(codeLines).any(_shown.hasMatch),
        isTrue,
        reason: '$path shows no notice any more: remove its exception',
      );
    }
  });

  test('the count can fail: a planted direct use is found', () {
    for (final line in [
      'ScaffoldMessenger.of(context).showSnackBar(x);',
      'messenger.showSnackBar(SnackBar(content: Text(t)));',
      'child: ScaffoldMessenger(child: page),',
    ]) {
      expect(_direct.hasMatch(line), isTrue, reason: line);
    }
    expect(_direct.hasMatch('child: ScopedMessenger(child: page),'), isFalse);
    expect(_direct.hasMatch('AppSnack.info(context, text);'), isFalse);
  });
}
