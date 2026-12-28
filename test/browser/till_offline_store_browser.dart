// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4967 -- a browser test starts without the app's plugins, and the storage would then never answer: the app registers this one
// when it starts, the test does it here. Both packages come with flutter_secure_storage, which the app names itself.
import 'package:flutter_secure_storage_web/flutter_secure_storage_web.dart'; // ignore: depend_on_referenced_packages
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_web_plugins/flutter_web_plugins.dart'; // ignore: depend_on_referenced_packages

import '../helpers/offline_store_cases.dart';

void runTillStoreTests() {
  TestWidgetsFlutterBinding.ensureInitialized();
  FlutterSecureStorageWeb.registerWith(webPluginRegistrar);
  runOfflineStoreCases();
}
