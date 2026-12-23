// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What the browser itself answers about notifications of this page, and the one question it puts to the person. Only a
// web build has a page; every other build gets the stub, which has no answer.
export 'browser_notices_stub.dart' if (dart.library.js_interop) 'browser_notices_web.dart';

/// The answer a browser keeps for a page. After [refused] it does not ask again; only its own setting changes that.
enum BrowserNoticeAnswer { notAsked, allowed, refused }
