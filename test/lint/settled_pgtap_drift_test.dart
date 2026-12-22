// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The pgTAP file that asks the server the cases of test/fixtures/settled_cases.json is generated from them; the committed
// file must be what the tool prints, so the server, the app and the demo answer the same cases.
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import '../../tool/build_settled_pgtap.dart';

void main() {
  test('the committed pgTAP file of the settled cases is the one the fixture generates', () {
    final fixture = jsonDecode(File(fixturePath).readAsStringSync()) as Map<String, Object?>;
    expect(File(outputPath).readAsStringSync(), buildSettledPgtap(fixture), reason: 'run: dart run tool/build_settled_pgtap.dart');
  });
}
