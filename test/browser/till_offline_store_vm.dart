// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:deskilo/core/browser/cross_tab_lock.dart';
import 'package:flutter_test/flutter_test.dart';

/// Without a browser there is no storage of a page to prove; only its lock has a part here, which runs the step as it is.
void runTillStoreTests() {
  test('outside a browser the lock between tabs runs the step as it is', () async {
    expect(await underCrossTabLock('till', () async => 1), 1);
  });
}
