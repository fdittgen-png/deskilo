// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4921 -- Me speaks its own design language (docs/design/ME_DESIGN_LANGUAGE.md §6, §9): what a person reads there builds on
// the Me kit, not on the workspace kit's tables, cards and bars. A new import of one of these parts fails here.
import 'package:flutter_test/flutter_test.dart';

import 'lint_sources.dart';
import 'me_files.dart';

/// The parts of the workspace kit that make a page look like a business's, and how many files of Me import each: none.
const Map<String, int> _ceilings = {
  'records_table': 0,
  'kit_card': 0,
  'page_bar': 0,
  'filter_chips': 0,
  'list_detail_scaffold': 0,
  'master_list_page': 0,
  'tile_row': 0,
};

/// Every written file of the app, by its path with forward slashes.
final Map<String, String> _sources = {
  for (final f in handWrittenDartFiles('lib')) f.path.replaceAll(r'\', '/'): f.readAsStringSync(),
};

final _readsMeKit = RegExp("(?:import|export) '[^']*me_kit/");

void main() {
  test('what is shown in Me imports no table, card or bar of the workspace kit (only falls)', () {
    final shown = {
      for (final MapEntry(key: path, value: source) in _sources.entries)
        if (path.startsWith(meOwn) || isOf(meHanded, path)) path: source,
    };
    expect(shown.length, greaterThan(100), reason: 'the scan lost its sources');
    for (final MapEntry(key: part, value: ceiling) in _ceilings.entries) {
      final using = [
        for (final MapEntry(key: path, value: source) in shown.entries)
          if (RegExp("import '[^']*/$part[a-z_]*\\.dart'").hasMatch(source)) path,
      ];
      expect(using.length, lessThanOrEqualTo(ceiling),
          reason: 'Me builds on its own kit (#4921), not on $part:\n${using.join('\n')}');
      expect(using.length, ceiling, reason: 'record the win: lower the ceiling of $part to ${using.length}');
    }
  });

  // #5540 -- one language for all of Me needs one kit, and a kit read by a page of a business makes that page a second Me:
  // it is read by Me, by what other features hand to it, and by the shared parts that ask which theme they stand in.
  test('only the pages of Me and the shared parts read the Me kit', () {
    final elsewhere = [
      for (final MapEntry(key: path, value: source) in _sources.entries)
        if (!path.startsWith(meKit) &&
            !path.startsWith(meOwn) &&
            !isOf(meHanded, path) &&
            !isOf(meShared, path) &&
            _readsMeKit.hasMatch(source))
          path,
    ];
    expect(elsewhere, isEmpty, reason: 'a page of a business is drawn with lib/core/ui/kit (DESIGN_SYSTEM.md); a page of '
        'Me stands in test/lint/me_files.dart');
  });

  test('what is listed as Me exists and reads the Me kit', () {
    for (final entry in [...meHanded, ...meShared]) {
      expect(
        _sources.entries.any((file) => isOf([entry], file.key) && _readsMeKit.hasMatch(file.value)),
        isTrue,
        reason: '$entry no longer reads the Me kit: drop it from test/lint/me_files.dart',
      );
    }
  });

  test('the Me kit itself never imports the workspace page bar', () {
    final kit = _sources.entries.where((file) => file.key.startsWith(meKit));
    expect(kit, isNotEmpty);
    for (final file in kit) {
      expect(file.value, isNot(contains('kit/page_bar.dart')), reason: file.key);
    }
  });
}
