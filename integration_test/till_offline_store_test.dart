// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4967 -- the till's offline sales on the real key store of a phone or a computer. Started by hand with the device attached:
// flutter test integration_test/till_offline_store_test.dart -d <device>. It keeps its data under names of its own and takes
// it out again, so the sales of an app installed there are not touched.
import 'package:integration_test/integration_test.dart';

import '../test/helpers/offline_store_cases.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  runOfflineStoreCases();
}
