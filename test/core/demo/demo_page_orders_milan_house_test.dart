// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The house in Milan and the house abroad show the same figures whatever page is opened first, to everybody
// who belongs to them: looking changes nothing (demo_page_orders.dart).
import 'package:deskilo/core/demo/demo_spaces.dart';

import '../../helpers/demo_page_orders.dart';

void main() => demoPagesInThreeOrders(const [DemoSpaceKey.milan, DemoSpaceKey.house]);
