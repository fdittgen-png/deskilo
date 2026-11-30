// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4545 -- the pgTAP file that asks the server the units rule's cases is GENERATED from test/fixtures/unit_rule_cases.json; the committed file
// must be what the tool prints, so the server and the app answer the same cases.
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import '../../tool/build_unit_rule_pgtap.dart';

void main() {
  test('the committed units-rule pgTAP file is the one the fixture generates', () {
    final fixture = jsonDecode(File(fixturePath).readAsStringSync()) as Map<String, Object?>;
    expect(File(outputPath).readAsStringSync(), buildUnitRulePgtap(fixture), reason: 'run: dart run tool/build_unit_rule_pgtap.dart');
  });
}
