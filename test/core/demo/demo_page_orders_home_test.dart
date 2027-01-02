// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The business the Demo starts in, and its development twin, show the same figures whatever page is opened first, to
// everybody who belongs to them: looking changes nothing (demo_page_orders.dart). Together with the walks of the
// cities and of the other businesses, every business of the Demo is covered.
import 'package:deskilo/core/demo/demo_spaces.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/demo_page_orders.dart';

void main() {
  demoPagesInThreeOrders(const [DemoSpaceKey.home, DemoSpaceKey.twin]);

  test('every business of the Demo has its walk', () {
    final walks = demoWalksByFile();
    // one file each: a business in two files would cost its minutes twice
    expect([for (final names in walks.values) ...names]..sort(), [
      for (final key in DemoSpaceKey.values) key.name,
    ]..sort(), reason: 'the files and what they walk: $walks');
  });
}
