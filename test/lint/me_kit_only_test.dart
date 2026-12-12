// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4921 -- Me speaks its own design language (docs/design/ME_DESIGN_LANGUAGE.md §6, §9): its presentation builds on the
// Me kit, not on the workspace kit's records tables and cards. Counted at today's number, which only falls to 0 as the
// slices of #4921 rebuild each surface; a new import of one of these parts fails here.
import 'package:flutter_test/flutter_test.dart';

import 'lint_sources.dart';

/// The workspace kit parts Me does not use, and how many Me files import each today (the first-visit and the
/// attention cards still use the kit card; S2 rebuilds both).
const Map<String, int> _ceilings = {
  'records_table': 0,
  'kit_card': 2,
};

void main() {
  test('Me presentation imports no workspace records table or kit card (only falls)', () {
    final files = handWrittenDartFiles('lib/features/me/presentation');
    for (final MapEntry(key: part, value: ceiling) in _ceilings.entries) {
      final using = [
        for (final f in files)
          if (RegExp("import '[^']*/$part[a-z_]*\\.dart'").hasMatch(f.readAsStringSync())) f.path,
      ];
      expect(using.length, lessThanOrEqualTo(ceiling),
          reason: 'Me builds on its own kit (#4921), not on $part:\n${using.join('\n')}');
      expect(using.length, ceiling, reason: 'record the win: lower the ceiling of $part to ${using.length}');
    }
  });

  test('the Me kit itself never imports the workspace page bar', () {
    final kit = handWrittenDartFiles('lib/features/me/presentation/kit');
    expect(kit, isNotEmpty);
    for (final f in kit) {
      expect(f.readAsStringSync(), isNot(contains('kit/page_bar.dart')), reason: f.path);
    }
  });
}
