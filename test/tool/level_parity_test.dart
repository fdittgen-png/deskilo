// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3707 (C6 §3) -- the level parity pgTAP is what the app's planner renders today: a change to the levels, the
// additions or the planner changes it, and `dart run tool/level_parity.dart` writes it again.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import '../../tool/level_parity.dart';
import '../../tool/level_parity/render.dart';

void main() {
  test(
    'the committed level parity pgTAP is the one the app\'s planner renders',
    () {
      expect(
        File(levelParityFile).readAsStringSync(),
        renderLevelParityPgtap(levelParityFile),
        reason: 'run: dart run tool/level_parity.dart',
      );
    },
  );

  test('every country class, both starting states and every level of every process are asked', () {
    final text = File(levelParityFile).readAsStringSync();
    expect(
      RegExp(r"^select is\(", multiLine: true).allMatches(text).length,
      greaterThan(200),
    );
    for (final country in levelParityCountries) {
      expect(text, contains("'$country, defaults: "));
      expect(text, contains("'$country, all: "));
    }
  });
}
