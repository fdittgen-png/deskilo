// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4831 -- the page itself: whether the browser says it is online, and reloading it to fetch one build whole. Only a
// web build has a page; every other build gets the stub (online, and nothing to reload).
export 'page_reload_stub.dart'
    if (dart.library.js_interop) 'page_reload_web.dart';
