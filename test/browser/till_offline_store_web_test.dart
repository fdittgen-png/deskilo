// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4967 -- the till's offline sales on the browser's own storage and under its lock between tabs. The checks run it in
// Chrome, beside the browser startup test.
import 'till_offline_store_vm.dart'
    if (dart.library.js_interop) 'till_offline_store_browser.dart' as platform;

void main() => platform.runTillStoreTests();
