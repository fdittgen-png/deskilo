// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #2356 (item 2) — the VAT regime has three wire values, and two places
// spell them: the database constraint and the Dart enum. A value one side
// does not know is read as "not subject" (#2331). This pins both together.
import 'dart:io';

import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('the database and the app spell the regime alike', () {
    final contract = File('assets/instance/contract.txt').readAsLinesSync();
    final check = contract.singleWhere(
      (l) => l.startsWith('constraint workspaces.workspaces_vat_regime_check '),
    );
    final sql = RegExp(r"'(\w+)'::text")
        .allMatches(check)
        .map((m) => m.group(1)!)
        .toSet();

    final dart = {for (final r in VatRegime.values) vatRegimeWire(r)};
    expect(dart, sql);
    for (final wire in sql) {
      expect(vatRegimeWire(vatRegimeFromWire(wire)), wire, reason: wire);
    }
  });
}
