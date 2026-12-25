// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3545 step 0 -- a screen of Me is walked by the experience guards or it does
// not exist: every file of Me (test/lint/me_files.dart) that builds a page,
// a Scaffold or a MePage, is a source of a row in test/ux/me_screens.dart (or
// one of the files it names with the test that walks them).
import 'package:flutter_test/flutter_test.dart';

import '../ux/me_screens.dart';
import 'lint_sources.dart';
import 'me_files.dart';

final _page = RegExp(r'\b(?:Scaffold|MePage)\(');

void main() {
  test('every page of Me is in the experience guards table', () {
    final listed = {
      for (final s in meScreens) ...s.sources,
      ...meShellScaffolds,
    };
    final pages = {
      for (final f in handWrittenDartFiles('lib'))
        if (f.path.replaceAll(r'\', '/') case final path
            when path.startsWith(meOwn) || isOf(meHanded, path) || isOf(meShared, path) && !path.startsWith('lib/core/'))
          if (_page.hasMatch(f.readAsStringSync())) f.uri.pathSegments.last: path,
    };
    expect(
      [
        for (final MapEntry(key: name, value: path) in pages.entries)
          if (!listed.contains(name)) path,
      ],
      isEmpty,
      reason: 'add the screen to test/ux/me_screens.dart (#3545)',
    );
    expect(
      listed.difference(pages.keys.toSet()),
      isEmpty,
      reason: 'in the table, but no page of Me is built there',
    );
  });
}
