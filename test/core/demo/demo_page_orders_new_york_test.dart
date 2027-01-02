// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The house in New York shows the same figures whatever page is opened first, to everybody
// who belongs to it: looking changes nothing (demo_page_orders.dart). It keeps years
// of bookings and invoices, so its walk takes minutes and has a file to itself.
//
// The annotation gives the file a process of its own as well: tool/test_bundles/scan.dart never puts a file with one into a
// bundle. Its time is about twice what the walk takes on a slow runner.
@Timeout(Duration(minutes: 7))
library;

import 'package:deskilo/core/demo/demo_spaces.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/demo_page_orders.dart';

void main() => demoPagesInThreeOrders(const [DemoSpaceKey.newYork]);
