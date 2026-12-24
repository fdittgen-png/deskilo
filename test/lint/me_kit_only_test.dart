// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4921 -- Me speaks its own design language (docs/design/ME_DESIGN_LANGUAGE.md §6, §9): its presentation builds on the
// Me kit, not on the workspace kit's records tables and cards. A new import of one of these parts fails here.
import 'package:flutter_test/flutter_test.dart';

import 'lint_sources.dart';

/// The workspace kit parts Me does not use, and how many Me files import each: none. Me's cards are
/// `kit/me_card.dart`.
const Map<String, int> _ceilings = {
  'records_table': 0,
  'kit_card': 0,
};

const _meKit = 'lib/core/ui/me_kit';

/// Who reads the Me kit.
const _readers = [
  'lib/features/me/presentation/',
  'lib/features/directory/presentation/messenger/',
  'lib/app/shell/layer_chrome.dart',
];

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

  // #5540 -- one language for all of Me needs one kit, and a kit read by a page of a business makes that page a second
  // Me: it is read by Me, by the messenger, which is a page of Me kept beside the directory, and by the frame that puts
  // Me's theme on.
  test('only the pages of Me and the messenger read the Me kit', () {
    final reader = RegExp("(?:import|export) '[^']*me_kit/");
    final elsewhere = [
      for (final f in handWrittenDartFiles('lib'))
        if (f.path.replaceAll(r'\', '/') case final path)
          if (!_readers.any(path.startsWith) && !path.startsWith(_meKit) && reader.hasMatch(f.readAsStringSync())) path,
    ];
    expect(elsewhere, isEmpty, reason: 'a page of a business is drawn with lib/core/ui/kit (DESIGN_SYSTEM.md)');
  });

  test('the Me kit itself never imports the workspace page bar', () {
    final kit = handWrittenDartFiles(_meKit);
    expect(kit, isNotEmpty);
    for (final f in kit) {
      expect(f.readAsStringSync(), isNot(contains('kit/page_bar.dart')), reason: f.path);
    }
  });
}
