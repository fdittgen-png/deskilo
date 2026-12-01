// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4420 -- the widths in TextLimits that no server function holds are pinned here, so moving a form to
// its name never changes what a person can type. The widths the server holds are compared with it by
// test/lint/mirrored_bounds_test.dart.
import 'package:deskilo/core/text/text_limits.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('a width kept on the device or not capped by the server keeps its number', () {
    expect(TextLimits.meGroupName, 40);
    expect(TextLimits.accountingJournalCode, 20);
    expect(TextLimits.accountingJournalLabel, 100);
    expect(TextLimits.closureReason, 120);
    expect(TextLimits.conversationRename, 60);
  });

  test('the supplier lookup field leaves room for the separators the lookup strips', () {
    expect(TextLimits.supplierLookupIdentifier, 40);
  });

  test('two forms wider than the server keep their width until #4570 lowers it', () {
    expect(TextLimits.vatRateLabel, 60);
    expect(TextLimits.houseName, 200);
  });
}
