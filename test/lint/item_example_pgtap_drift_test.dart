// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The pgTAP file that asks the server for the example of an item is generated from test/fixtures/item_example_cases.json; the
// committed file must be what the tool prints, so that the server and the Demo answer the same cases.
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import '../../tool/build_item_example_pgtap.dart';

void main() {
  test('the committed pgTAP file of the example is the one the table generates', () {
    final fixture = jsonDecode(File(itemExampleFixturePath).readAsStringSync()) as Map<String, Object?>;
    expect(File(itemExampleOutputPath).readAsStringSync(), buildItemExamplePgtap(fixture), reason: 'run: dart run tool/build_item_example_pgtap.dart');
  });
}
