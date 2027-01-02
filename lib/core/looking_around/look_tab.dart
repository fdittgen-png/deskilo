// SPDX-License-Identifier: AGPL-3.0-or-later
// A visit outlives a reload of the page, in this browser tab only. Elsewhere there is no tab, and a visit ends with the app.
export 'look_tab_native.dart' if (dart.library.js_interop) 'look_tab_web.dart';
