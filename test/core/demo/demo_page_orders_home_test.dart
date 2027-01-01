// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The business the Demo starts in, and its development twin, show the same figures whatever page is opened first, to
// everybody who belongs to them: looking changes nothing (demo_page_orders.dart). Together with the walks of the
// cities and of the other businesses, every business of the Demo is covered.
import 'package:deskilo/core/demo/demo_spaces.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/demo_page_orders.dart';

const _here = [DemoSpaceKey.home, DemoSpaceKey.twin];

void main() {
  demoPagesInThreeOrders(_here);

  test('every business of the Demo has its walk', () {
    expect({
      ..._here,
      ...demoCityWalks,
      ...demoOtherWalks,
    }, DemoSpaceKey.values.toSet());
  });
}
