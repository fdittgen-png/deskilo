// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #5830 -- how much of a later part of the web app has arrived. The page counts it (web/boot_status.js) and says it with
// the event `deskilo-part`. Only a web build fetches parts; every other build gets the stub, which never knows a share.
export 'part_progress_stub.dart'
    if (dart.library.js_interop) 'part_progress_web.dart';
