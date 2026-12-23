// SPDX-License-Identifier: AGPL-3.0-or-later
//
// All workflows use an action in one version. GitHub takes away the program that an old version runs on (Node 20 in
// September 2026), and a line that was left behind or pasted from an old example would break on its own, later.
// test-inventory: structure is the invariant — GitHub reads these files, the app never does.
import 'package:flutter_test/flutter_test.dart';

import 'lint_sources.dart';

/// `uses: owner/name/folder@version # v7`: the action, its version, and the version a commit id stands for.
final _use = RegExp(r'uses:\s*([\w.-]+/[\w.-]+)(?:/[\w./-]+)?@(\S+)(?:[ \t]*#[ \t]*(v\d+))?');

/// The Windows installer cannot be built at the moment, so its workflow cannot prove new versions: they come with its
/// repair, and this line goes with it.
const _waiting = '.github/workflows/windows-msi.yml';

/// Each action of [sources], by file, that is used in more than one version, with the files of each version. A commit
/// id counts as the version its comment names, and as a version of its own when it names none.
List<String> mixedVersions(Map<String, String> sources) {
  final files = <String, Map<String, Set<String>>>{};
  for (final MapEntry(key: file, value: source) in sources.entries) {
    for (final use in _use.allMatches(source)) {
      final version = RegExp(r'^v\d+').stringMatch(use[2]!) ?? use[3] ?? use[2]!;
      files.putIfAbsent(use[1]!, () => {}).putIfAbsent(version, () => {}).add(file);
    }
  }
  return [
    for (final MapEntry(key: action, value: versions) in files.entries)
      if (versions.length > 1)
        '$action: ${[for (final MapEntry(:key, :value) in versions.entries) '$key in ${value.join(', ')}'].join('; ')}',
  ];
}

void main() {
  test('every action is used in one version', () {
    final sources = {
      for (final file in filesWithExtension('.github', '.yml', recursive: true))
        if (file.path != _waiting) file.path: file.readAsStringSync(),
    };
    expect(sources.values.where((source) => source.contains('actions/checkout@')), isNotEmpty);
    final mixed = mixedVersions(sources);
    expect(mixed, isEmpty, reason: 'take the version the other workflows use:\n${mixed.join('\n')}');
  });

  test('an old copy and a commit id without its version are found', () {
    expect(
      mixedVersions({
        'a.yml': '- uses: actions/checkout@v7\n- uses: one/tool@0a1b2c # v2\n- uses: actions/cache/restore@v6',
        'b.yml': '- uses: actions/checkout@9f8e7d # v7.0.1\n  uses: one/tool@0a1b2c\n- uses: actions/cache@v6',
        'c.yml': '- uses: actions/checkout@v4',
      }),
      ['actions/checkout: v7 in a.yml, b.yml; v4 in c.yml', 'one/tool: v2 in a.yml; 0a1b2c in b.yml'],
    );
  });
}
